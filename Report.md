# Module 9 Assignment — "The Eid Sale Night: Saving a Three-Tier App with Auto Scaling & CI/CD"

**Student:** MD Arifuzzaman Hredoy (`arifuzzaman-hredoy`)  
**Startup scenario:** BazarBD (Dhaka)  
**GitHub:** https://github.com/arifuzzaman-hredoy/DevOps-Module-9-Assignment  
**AWS region:** `ap-southeast-2` (the operator account's SCP denies `ap-southeast-1`; see README)  
**Base code:** Module 4 three-tier app (Nexora-style Rust/Axum backend + React frontend), extended for BazarBD; Terraform network/ALB/RDS modules carried forward from Modules 7–8, which were themselves built from the Module 4 architecture.

> **How to read the evidence:** every hands-on task in Parts C/D ends with a labelled capture (`Task 4 – Self-Healing`, etc.). Terminal captures are kept as plain-text logs in `evidence/` (auditable) and also rendered as PNG images embedded below, so the same proof works in GitHub, in this Markdown file, and in the PDF.

---

## Part A — Understand the Story (15 marks)

### Q1. Post-mortem of Eid night: why did BazarBD collapse? (Single Point of Failure)

BazarBD collapsed because one backend EC2 instance carried the whole sale: when 20,000 shoppers arrived at midnight, that single server's CPU and connections saturated, responses timed out, and there was no second server to share the load or take over. That is a **Single Point of Failure** — one component whose failure (or overload) makes the whole system fail, however good every other part is. With Auto Scaling the night would have gone differently: **12:07 AM** — sale traffic spikes, average CPU crosses the 50% target and the scaling policy launches extra backend instances in the second AZ; **12:08 AM** — new instances pass ELB health checks, join the target group, and the ALB starts spreading shoppers across healthy servers; **12:09–12:11 AM** — more instances join if CPU stays high, checkout latency stays acceptable, and after the rush passes CPU falls and the excess instances are gracefully removed. Nobody restarts anything by hand; the system absorbs the spike and settles back to its small, cheap size.

### Q2. "Why not just keep extra servers running all year?" — a note for the accountant

Imagine paying rent for ten shop floors every day of the year, even though we only need the extra floors on Eid day. Keeping extra servers idle all year is exactly that rent: we would pay for computing power in quiet months when almost nobody is shopping, and still guess wrongly — too few on Eid night, too many in Ramadan's slow weeks. Auto Scaling is like hiring helpers only for the busy hours: the shop runs with two servers on a normal day, automatically grows when the crowd arrives, and shrinks again when the crowd leaves, so we only pay for the capacity we actually use. It is also safer, not just cheaper: extra always-on servers that nobody watches can silently fail, while Auto Scaling constantly health-checks its servers and replaces dead ones whether the Eid crowd is there or not.

### Q3. AMI vs Launch Template: is the "recipe book vs kitchen order slip" analogy right?

The analogy is mostly right and is a good way to remember the split. An **AMI is the recipe book**: it contains the finished dish's blueprint — operating system, installed packages, our built backend binary, systemd unit and CodeDeploy agent — everything needed to recreate a working server, but it says nothing about *this* order. A **Launch Template is the order slip**: it points at the recipe (AMI id) and adds what the AMI does not know — instance type, security group, IAM profile, key pair, block-device size and the first-boot `user_data` script. The analogy's limit is that a real order slip is written once per order, while a Launch Template is a reusable, versioned template the Auto Scaling Group keeps re-reading: bump it to a new version (new AMI, bigger instance) and the ASG rolls the fleet onto it. So: AMI = *what is on the machine*, Launch Template = *how AWS should build and configure each machine from that image*.

### Q4. Two doctors, one patient — health checks

An **EC2 status check** is the hospital's basic life-support monitor: it asks AWS whether the virtual machine itself is reachable and running (host hardware, system status, instance status) — it knows nothing about our application. An **ELB (target-group) health check** is the specialist doctor: the load balancer actually sends HTTP requests to our app (`GET /health` on port 3000) and only calls the instance healthy if the *application* answers correctly. Realistic trap: 2 AM on Eid night the backend process crashes or deadlocks, but the EC2 instance keeps running happily — EC2 status checks stay green ("patient breathing") while every customer request gets a 502 because the app (`doctor` checks) is dead. EC2-based ASG health checks would leave that zombie instance in rotation forever. **ELB health checks save us**: the target group marks it unhealthy, the ALB stops sending it traffic, and the ASG terminates and replaces it automatically.

### Q5. What is self-healing? (step by step)

Self-healing means the system detects a sick backend and replaces it without a human touching anything, in four steps. **(1) Detection:** the ALB target group health-checks every instance every 10 seconds; a terminated or hung instance quickly fails and is marked unhealthy, so the load balancer stops routing new requests to it while the healthy instances carry on. **(2) Decision:** because the ASG uses ELB health checks, when an instance stays unhealthy past its grace period the ASG concludes the slot — not just the process — is bad and must be recycled. **(3) Replacement:** the ASG terminates the bad instance and launches a fresh one from the Launch Template/Golden AMI in a healthy AZ, whose first-boot script rebuilds its secrets file from SSM and starts the API. **(4) Rejoining:** once the new instance passes the same ELB health checks it registers in the target group and starts receiving traffic, restoring the desired capacity. From the customer's side the only hint is a few seconds of slightly higher latency; no engineer woke up, and no ticket was opened.

---

## Part B — Creative & Scenario-Based Questions (25 marks)

### B1 (Q6). Pick the right scaling policy

| Scenario | Choice | Justification |
|---|---|---|
| (a) Gradual daily traffic rise/fall | **Target Tracking** (e.g. 50% avg CPU) | Traffic moves slowly and predictably with the day; target tracking continuously adds/removes instances to hold CPU near target, needs no thresholds to tune, and scales in just as reliably as out. |
| (b) Flash sale — sudden 10× jump | **Step Scaling** on a fast alarm (plus a generous `max`) | Target Tracking reacts steadily but may lag a vertical spike; step scaling reacts in steps sized to the alarm breach (e.g. +2 instances per breach band) and can be paired with a low CPU/high-request alarm for aggressive first response. Warm-up and pre-sale scheduled headroom (see c) still matter — no policy creates capacity instantly. |
| (c) Live offer every Friday 9 PM | **Scheduled Scaling** | The spike's timing is known to the minute, so the cheapest reliable move is to raise desired capacity ahead of 9 PM (e.g. `min/desired` up at 8:45 PM, back down at 11 PM) and let instances warm up *before* the crowd arrives. Target Tracking stays on underneath as a safety net if the show overruns. |

In practice BazarBD should combine all three: scheduled headroom for known events, target tracking for everyday weather, step scaling as the spike alarm.

### B2 (Q7). The Min / Max / Desired puzzle

Setting `Max = 100` feels safe ("we can never run out") but each extra maximum is a cheque we may have to cash. **Cost:** a bug, a retry storm or a mis-set alarm could launch dozens of paid instances and nobody notices until the bill. **Database connections:** our backend pool allows 5 connections per instance, so 100 instances could demand 500 connections — far beyond a small RDS instance's `max_connections`, at which point new instances fail their readiness checks and the ASG thrashes. **Quotas and knock-on limits:** vCPU quotas per AZ, ALB target limits, and snapshot/EBS throughput all become the real ceiling, long before 100. **Start-up thundering herd:** 100 cold instances booting, migrating schema and hammering RDS at once can collapse the very database they need. Realistic BazarBD values for this stack: **min 2, desired 2, max 4** in normal operation (one instance per AZ minimum, headroom to double). For a future Eid-scale production run I would recommend **min 3, desired 4, max 8**, only after raising RDS `max_connections`/instance class and confirming AZ vCPU quota — i.e. max must always be sized *down* from the database's ability to serve, not guessed up.

### B3 (Q8). The cooldown story: what happens at cooldown = 0

With cooldown/warmup set to 0 the ASG becomes nervous and forgetful. Traffic ticks CPU up for one minute, so it launches an instance; the new instance is still booting and not yet counted as healthy capacity, so the *next* metric still looks hot and it launches another; a minute later the first new instance finishes warming, average CPU suddenly plunges below target, and because scale-in is also instant it terminates instances it just paid to start — next minute CPU per remaining instance jumps again, and the group oscillates: add, remove, add, remove. Instances are killed mid-warmup, the ALB target group flaps, database connections churn, and the bill grows while availability does not. The cause is a feedback loop reacting faster than instances can warm up. The fix is patience with math: a real cooldown (e.g. 60–300s) plus `estimated_instance_warmup` (~120s here, matching Rust startup + migrations), ELB grace periods, and target-tracking's built-in hysteresis. Scale out eagerly, scale in calmly.

### B4 (Q9). The CI/CD headache: a 4th instance appears mid-deployment

The alarming version: the pipeline is deploying v2 to instances 1–3 when a traffic spike makes the ASG launch instance 4 — from the Golden AMI, which contains **v1**. If instance 4 simply joins rotation, customers randomly land on v1 or v2: inconsistent baskets, "it worked a minute ago" bugs, and nobody sure which code is live. CodeDeploy's ASG integration exists precisely for this moment. When a deployment group targets an ASG, CodeDeploy registers lifecycle hooks on the group and suspends the processes that would act too early: a newly launched instance is held in the `Pending:Wait` lifecycle state, the CodeDeploy agent on it installs the *in-flight* revision (v2), its lifecycle hooks run, only then does CodeDeploy complete the lifecycle action, the instance passes ELB health checks and enters service — already on the new code. Existing instances are updated under the deployment config (here `OneAtATime`), so at every instant each serving instance runs a validated build and the fleet converges on v2 instead of straddling two versions (Task 8 proves this behaviour live).

### B5 (Q10). Blue/Green — a tale of two shops

Rahim owns a clothing shop, Blue Shop, open for the Eid rush. To launch his new winter stock without closing, he rents the identical empty shop next door — Green Shop — and stocks it in peace: new posters, new prices, a friend testing the till. Blue Shop keeps serving customers the whole time. When Green is ready, Rahim simply flips the sign: customers walking in are waved into Green, and Blue quietly empties. Midway through the first evening a pricing mistake is spotted in Green, so Rahim flips the sign back — Blue still stands exactly as it was, till working, ready for customers — and fixes Green behind closed doors. Only when Green has survived a full day does he dismiss Blue and stop paying its rent. That is Blue/Green deployment: two identical environments, build and verify the new one beside the old, switch traffic in one motion, and rollback is just flipping the sign back.

### B6 (Q11). You are the Architect: In-Place vs Rolling vs Blue/Green

| | In-Place | Rolling | Blue/Green |
|---|---|---|---|
| How | New code overwrites each running instance, restart, validate, next instance (`OneAtATime`) | Launch new-version instances, health-check, shift traffic, terminate old ones, repeat | Build a whole second environment, switch ALB traffic to it in one move |
| Advantages | Cheapest; no extra capacity; simple | Old instances serve until replacements are proven healthy; familiar ASG pattern | Near-instant traffic switch; old version untouched and instantly reversible |
| Disadvantages | Instance briefly out of service during its restart; mixed versions if a step fails halfway | Fleet straddles versions during rollout; needs headroom capacity | Needs duplicate capacity (cost/quota) and more moving parts (second target group, listener rules) |
| Cost | Lowest | Low–medium | Highest (2× during deployment) |
| Rollback speed | Slow-ish: redeploy previous revision to every instance | Medium: terminate new, keep/roll back old set | Fastest: flip traffic back to the untouched old environment |

**The night before BazarBD's Eid sale I would choose Rolling (`OneAtATime` in-place-style rolling across ASG instances, min ≥ 2).** Reasoning: the night before a known peak is not the night to debut new machinery — Blue/Green's instant rollback is attractive, but it demands double capacity and a traffic-switch setup that must already be battle-tested. Rolling with at least two healthy instances, ELB health checks and a validated `ValidateService` hook gives zero-downtime updates, keeps cost sane, and its rollback (redeploy the previous AMI/revision) is boring and known. If BazarBD later runs Blue/Green in production drills all year, it becomes the right Eid-night choice.

### B7 (Q12). Creative Challenge: the handwritten ledger

I argue **for** the statement, with one honest caveat. Managing Auto Scaling by console clicks truly is like a handwritten ledger: it works until the one Eid night when you must answer "what exactly did we change, six months ago, in which AZ, with which grace period?" — and the book is in someone's memory, or their laptop. A console-created ASG and a Terraform-created ASG may *run* identically, but they differ in everything around them. **Auditability:** Terraform's git history shows every change, who made it, and why; the console shows only the current click-result. **Reproducibility:** `terraform apply` rebuilds the identical fleet in a fresh account/region; console rebuilds depend on screenshots and memory. **Review:** a pull request can be reviewed and tested with `terraform plan` before touching production; console changes are live the instant someone clicks. **Drift and scale:** Terraform detects manual edits as drift and covers 40 resources (IAM, pipeline, lifecycle hooks) consistently, where the console operator must remember every dependency in order. **Recovery:** after an accidental deletion, Terraform restores the whole stack from code; the ledger starts again from a blank page. The caveat: IaC is not magic — a bad commit applies bad infrastructure just as confidently, which is why plans are reviewed and state is protected. But a reviewed, versioned, rebuildable ledger beats handwriting, especially at 12:07 AM.

---

## Part C — Auto Scaling (30 marks)

### Task 1 – Architecture Diagram (5 marks)

![Task 1 – Architecture Diagram](docs/architecture.png)

The diagram is generated by `scripts/make-architecture-diagram.py` (same topology in Mermaid in `docs/architecture.mmd`): VPC `10.90.0.0/16`, public + private app + private DB subnets in AZ-a/AZ-b, Internet Gateway and per-AZ NAT Gateways, ALB → Target Group (`:3000`, `/health`), Backend ASG (Launch Template from the Golden AMI, min 2 / desired 2 / max 4) in the private app subnets, RDS PostgreSQL in the private DB subnets, and the GitHub → CodePipeline → CodeBuild → CodeDeploy flow into the ASG. The Module 4 React frontend (`app/frontend`) is the static tier; the graded ASG/pipeline scope is the backend tier drawn here.

### Task 2 – Golden AMI (5 marks)

*(Evidence and kept-vs-excluded table inserted after the live builder run — see `evidence/task2-golden-ami.log`.)*

### Task 3 – Launch Template + Backend ASG (10 marks)

*(Evidence inserted after ASG creation — `evidence/task3-asg.log`.)*

### Task 4 – Self-Healing (5 marks)

*(Evidence inserted after the termination test — `evidence/task4-self-healing.log`.)*

### Task 5 – Load Test (5 marks)

*(CloudWatch chart inserted after the load test — `evidence/task5-cloudwatch.png`.)*

---

## Part D — CI/CD & Terraform (25 marks)

### Task 6 – CodePipeline (10 marks)

*(Pipeline evidence inserted after creation — `evidence/task6-pipeline.log`.)*

### Task 7 – Prove Zero Downtime (5 marks)

*(Zero-downtime curl evidence inserted after the v1→v2 deployment — `evidence/task7-zero-downtime.log`.)*

### Task 8 – Auto-Deploy to New Instances (5 marks)

*(Evidence inserted after the scale-out test — `evidence/task8-new-instance.log`.)*

### Task 9 – Everything in Terraform (5 marks)

All infrastructure — VPC/subnets/IGW/NAT, security groups, ALB + Target Group, RDS, IAM roles/profiles, Golden-AMI builder, Launch Template, ASG + ELB attachment + CPU target-tracking policy, GitHub CodeStar connection, S3 artifact bucket, CodeBuild project, CodeDeploy app/group and the CodePipeline itself — is declared in the root `*.tf` files and the reused `modules/{vpc,security,alb,rds}`. Bring-up and teardown are documented step-by-step in `README.md` (Builder → Golden AMI → ASG → optional pipeline), including `terraform plan` / `terraform apply` / `terraform destroy`.

---

## Cleanup – Resources Destroyed (mandatory)

*(Post-destroy proof inserted at the end — `evidence/cleanup-destroy.log`.)*

---

## Final Scene — Reflection (5 marks)

Dear Rakib Bhai,

Alhamdulillah, we survived the Eid sale — 20,000 shoppers, zero downtime. What changed is simple: before, BazarBD depended on one server, so one failure or one big crowd could stop everything. Now a team of identical servers works behind a smart counter. On a normal day only two run, so we pay for two. When the crowd grows, the system notices the pressure itself and quickly brings in more servers; when shoppers leave, the extras quietly go home and our cost falls again. If one server suddenly dies, the counter stops sending customers there, a replacement starts itself, and shoppers barely notice. New shop versions also arrive automatically now: tested code is delivered to one server at a time and checked before the next server receives it, so the shop never closes for updates. Next I propose three improvements: a stronger database that grows with sales, caching so popular products load instantly, and eventually a second location in another region, so we stay open even if one area has trouble. BazarBD no longer needs someone watching servers all night — the servers watch themselves, and our team can focus on customers, not crises.

---

*End of report. Repository: https://github.com/arifuzzaman-hredoy/DevOps-Module-9-Assignment*
