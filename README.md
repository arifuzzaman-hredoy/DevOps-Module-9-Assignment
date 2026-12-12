# DevOps Module 9 Assignment — The Eid Sale Night

**BazarBD** (Dhaka startup scenario): saving a three-tier app with **Auto Scaling & CI/CD** on AWS, provisioned entirely with **Terraform**.

- **App base:** Module 4 three-tier app (Rust/Axum backend + React frontend, PostgreSQL) copied into `app/` and extended — new `GET /api/version`, `GET /api/instance`, `GET /api/stress` endpoints for the auto-scaling/CI-CD proofs. Terraform network/ALB/RDS modules are carried forward from Modules 7–8 (themselves built from the Module 4 architecture).
- **Region:** `ap-southeast-2` — the operator account's SCP denies `ap-southeast-1` (`ec2:DescribeAvailabilityZones` explicit deny), so Sydney is used.
- **Report:** [`Report.md`](Report.md) (with `Report.pdf`) — written answers (Parts A/B), reflection, and labelled evidence for Tasks 1–9 + cleanup.
- **Architecture diagram:** [`docs/architecture.png`](docs/architecture.png) / [`docs/architecture.mmd`](docs/architecture.mmd) (regenerate: `python scripts/make-architecture-diagram.py`).

## Architecture

```
Users ─HTTP─▶ IGW ─▶ ALB (public subnets, AZ-a + AZ-b) ─▶ Target Group :3000 (GET /health every 10s)
                                                                │
                                        Backend ASG (private app subnets, 2 AZs)
                                        Launch Template ← Golden AMI (Task 2)
                                        Rust API :3000 · systemd · CodeDeploy agent
                                        ELB health checks · CPU Target Tracking 50% · min2/desired2/max4
                                                                │ PostgreSQL :5432
                                        RDS PostgreSQL (private DB subnets) · password in SSM SecureString
Private egress via NAT Gateway per AZ (patches, SSM, S3). No SSH to ASG instances (SSM Session Manager instead).

GitHub ──CodeStar connection──▶ CodePipeline ──▶ CodeBuild (cargo build --release) ──▶ CodeDeploy (ASG group, OneAtATime)
```

| Piece | Terraform | Notes |
|---|---|---|
| VPC `10.90.0.0/16`, 6×/24 subnets (public/app/DB × 2 AZ), IGW, NAT per AZ | `modules/vpc` | Reused from Module 8 |
| Security groups (ALB / bastion / app / DB, least-privilege) | `modules/security` | Reused; builder gets its own SG in `builder.tf` |
| ALB + Target Group + listener | `modules/alb` | Health check tuned to 10s ×2/×2 for Module 9 |
| RDS PostgreSQL 16 `db.t3.micro`, private, SSM SecureString password | `modules/rds` | Reused |
| Golden-AMI builder EC2 (Task 2) | `builder.tf` + `userdata/builder.sh.tpl` | Only while `golden_ami_id = ""` |
| Launch Template + ASG + ELB attachment + CPU target-tracking (Task 3) | `asg.tf` + `userdata/asg-instance.sh.tpl` | Only once `golden_ami_id` is set |
| GitHub connection (Task 6 source) | `connection.tf` | Created PENDING; one manual console authorisation (below) |
| Artifact S3 bucket, IAM roles, CodeBuild, CodeDeploy, CodePipeline (Tasks 6–9) | `cicd.tf`, `buildspec.yml`, `appspec.yml`, `deploy/scripts/` | Only once the connection ARN is supplied |

**Golden AMI — kept vs excluded (Task 2).** Kept: AL2023 OS/patches, the `cargo build --release` backend binary, systemd unit, `bazarbd` user, CodeDeploy agent, AWS CLI. Excluded (removed by `scripts/prepare-golden-ami.sh`): `/etc/bazarbd/backend.env` (**all secrets** — recreated per instance from SSM by Launch Template `user_data`), source tree and Rust caches, logs/journal, shell history, SSH host keys, cloud-init state. The baked service is left *disabled* so it cannot start before its per-instance env file exists.

Backend API (Module 4 + Module 9 additions; port 3000): `/health`, `/ready`, `/api/version` (`v1`→`v2` in Task 7), `/api/instance` (instance id/AZ — proves which server answered), `/api/stress?seconds=N` (CPU load endpoint for Task 5), plus the original auth/tasks APIs.

## Bring-up (staged, reproducible)

Prerequisites: AWS CLI with credentials for the target account, Terraform ≥ 1.9, `gh` logged in as `arifuzzaman-hredoy` for the GitHub steps.

```bash
cp terraform.tfvars.example terraform.tfvars   # set ssh_ingress_cidr = "$(curl -s https://api.ipify.org)/32"
terraform init
terraform fmt -recursive
terraform validate
```

### Stage A — builder mode (Task 2): network + ALB + RDS + builder + GitHub connection

`golden_ami_id` stays empty in `terraform.tfvars`.

```bash
terraform plan
terraform apply            # ~65 resources; RDS takes several minutes
terraform output alb_url builder_public_ip builder_ssh_command
aws codestar-connections list-connections --region ap-southeast-2   # note the connection ARN + PENDING status
```

**One manual step (AWS requirement):** open the CodeStar connections console for the region, select the `bazarbd-module9-github` connection and click **Update pending connection** to authorise GitHub. Status must become **AVAILABLE** before Stage C. Console: <https://ap-southeast-2.console.aws.amazon.com/codestar-connections/home?region=ap-southeast-2#/connections>

Wait for the builder to finish building (Rust release build inside user_data, several minutes): SSH in with `keys/bazarbd-builder.pem` (git-ignored), confirm `curl -s localhost:3000/api/version` returns `v1` and `/ready` is healthy, then snapshot:

```bash
scp scripts/prepare-golden-ami.sh ec2-user@<builder-ip>:/tmp/
ssh -i keys/bazarbd-builder.pem ec2-user@<builder-ip> "sudo bash /tmp/prepare-golden-ami.sh"
aws ec2 create-image --region ap-southeast-2 --instance-id <builder-id> \
  --name bazarbd-golden-v1 --description "Module 9 Golden AMI: AL2023 + BazarBD Rust backend v1 + CodeDeploy agent (no secrets)"
aws ec2 describe-images --image-ids <ami-id> --query 'Images[0].State'   # wait until available
```

### Stage B — ASG mode (Task 3): Launch Template + ASG from the Golden AMI

```bash
# in terraform.tfvars add:  golden_ami_id = "ami-xxxxxxxxxxxxxxxxx"
terraform plan    # builder removed; Launch Template/ASG/ELB attachment/policy added
terraform apply
curl -s "$(terraform output -raw api_version_url)"     # {"version":"v1", ...} via ALB
```

### Stage C — CI/CD mode (Tasks 6–9): CodePipeline/CodeBuild/CodeDeploy

```bash
# in terraform.tfvars add (copied from Stage A output, status AVAILABLE):
# codestar_connection_arn = "arn:aws:codeconnections:ap-southeast-2:...:connection/..."
terraform plan
terraform apply
aws codepipeline get-pipeline --region ap-southeast-2 --name bazarbd-module9-pipeline
```

The pipeline (Source: GitHub `arifuzzaman-hredoy/DevOps-Module-9-Assignment` → Build: CodeBuild `cargo build --release` per `buildspec.yml` → Deploy: CodeDeploy `OneAtATime` to the ASG per `appspec.yml` + `deploy/scripts/*.sh`) runs on the first push after it exists. Task 7 bumps `APP_VERSION` `v1 → v2` in `app/backend/src/handlers.rs`.

### Proofs (see Report.md for labelled evidence)

```powershell
# Task 4 self-healing + Task 7 zero-downtime: continuous checks during the event
powershell -File scripts\curl-loop.ps1 -Url "<alb>/api/version" -OutFile evidence\task7-zero-downtime.log -MaxSeconds 900
# Task 5 load test (CPU pegs via /api/stress, then stops -> scale-in), then chart CloudWatch
python scripts\load-stress.py "<alb>" 120 20
python scripts\cloudwatch-chart.py ap-southeast-2 bazarbd-module9-backend-asg evidence\task5-cloudwatch.png 45
aws autoscaling describe-scaling-activities --auto-scaling-group-name bazarbd-module9-backend-asg --region ap-southeast-2
# Task 8: aws autoscaling set-desired-capacity --desired-capacity 3 ... then sample /api/instance + /api/version
```

## Cleanup (mandatory)

```bash
terraform destroy            # removes every Terraform-managed resource above
# Golden AMI was created outside Terraform - delete it and its snapshot explicitly:
aws ec2 describe-images --owners self --filters "Name=name,Values=bazarbd-golden-*" --query 'Images[].ImageId' --output text
aws ec2 deregister-image --image-id <ami-id>
aws ec2 delete-snapshot --snapshot-id <snapshot-id from describe-images BlockDeviceMappings>
aws ec2 describe-instances --region ap-southeast-2 --query "Reservations[].Instances[?Tags[?Key=='Name' && Value=='taskflow-production-server']].State.Name"  # unrelated pre-existing instance must remain untouched
```

State is **local** (`terraform.tfstate`, git-ignored) by design for this short-lived stack, so `destroy` is a single command with nothing left behind. `.terraform.lock.hcl` **is** committed for reproducible provider versions.

## Security notes

- `.gitignore` excludes `.env*` (except `*.example`), `*.pem`, `keys/`, `.terraform/`, `*.tfstate*`, `terraform.tfvars`, `target/`, `node_modules/`. Audit with `git status` before every commit/push.
- The DB password is generated by Terraform (`random_password`), stored only in local state and SSM SecureString (`/bazarbd-module9/db/password`), and written to instances at boot with mode `600`. It is never committed and never baked into the AMI.
- ASG instances are in private subnets with no SSH ingress (SSM Session Manager via instance role). Only the short-lived builder accepts SSH, and only from the operator's current `/32`.
- Pipeline/CodeBuild/CodeDeploy roles are scoped (artifact bucket, connection ARN, ASG lifecycle actions) rather than wildcard-admin.

## Execution notes (account limits encountered live)

Two AWS account limits shaped the live run; both are documented with evidence in `Report.md`/`evidence/`:

1. **CodeBuild concurrency quota = 0** in `ap-southeast-2` on this (Free Tier) account. The pipeline's Source stage succeeds (GitHub via the authorised CodeStar connection), but Build cannot start (`AccountLimitExceededException`). A quota increase was requested (`L-9D07B6EF`, Linux/Small → 5, request `e08ebed36ba9456aa48ffdfb080eb369wXCRgqDR`, still `CASE_OPENED` at execution time). Until it is approved, the Deploy leg was executed with the *identical bundle* `buildspec.yml` produces (same `cargo build --release` in a Rust container → same S3 layout → same CodeDeploy app/group). No code change is needed when the quota lands: `aws codepipeline start-pipeline-execution --name bazarbd-module9-pipeline`.
2. **EC2 vCPU limit = 8** for the instance bucket. With the pre-existing `taskflow-production-server` (t3.small) running, the ASG could scale 2 → 3 but the 4th instance repeatedly failed to launch (`requested more vCPU capacity than your current vCPU limit of 8`). The pre-existing instance was never touched; `terraform destroy` removes only this stack (`bazarbd-module9-*`).

Also note the operator ISP uses CGNAT with a rotating public-IP pool, so `ssh_ingress_cidr` is a temporary `/28` covering the observed pool rather than a single `/32` (builder SG only, destroyed with the builder).

## Repository layout

```
app/backend/            Module 4 Rust backend (extended)      app/frontend/   Module 4 React frontend (static tier)
modules/{vpc,security,alb,rds}/   Reused Terraform modules
main.tf builder.tf asg.tf cicd.tf connection.tf iam.tf       Root stack (Tasks 2, 3, 6, 9)
userdata/               builder + ASG first-boot scripts
buildspec.yml appspec.yml deploy/scripts/                     CodeBuild / CodeDeploy definitions (Task 6)
scripts/                prepare-golden-ami.sh, curl-loop.ps1, load-stress.py, cloudwatch-chart.py, render-log-png.py, make-architecture-diagram.py
docs/                   architecture.png/.mmd (Task 1)
evidence/               Labelled task logs + PNG captures (Tasks 2–9, cleanup)
Report.md / Report.pdf  Assignment report
```
