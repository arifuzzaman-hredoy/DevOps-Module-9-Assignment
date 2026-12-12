# Module: `security`

Creates the four security groups for the stack and enforces least privilege:
each tier accepts traffic only from the tier directly in front of it.

## Traffic matrix (ingress)

| Security group | Port | Source |
|----------------|------|--------|
| ALB | 80, 443 | `0.0.0.0/0` (the only public ports in the stack) |
| Bastion | 22 | `ssh_ingress_cidr` — your own public IP |
| Application | `app_port` (80) | ALB security group |
| Application | 22 | Bastion security group |
| Database | 5432 | Application security group |

## Egress

- ALB → application SG on `app_port` only
- Bastion → application SG on 22, plus 80/443 for patching and SSM, DNS to the VPC CIDR
- Application → database SG on 5432, plus 80/443 via NAT for SSM/S3/packages, DNS to the VPC CIDR
- Database → no egress (a placeholder rule to `127.0.0.1/32` satisfies the provider's
  requirement for an explicit egress definition)

No security group allows `0.0.0.0/0` on any port other than 80/443 on the ALB.

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `name` | Prefix for group names | `string` | — | yes |
| `vpc_id` | VPC ID | `string` | — | yes |
| `vpc_cidr_block` | VPC CIDR for DNS egress | `string` | — | yes |
| `ssh_ingress_cidr` | Operator public IP (never `0.0.0.0/0`) | `string` | — | yes |
| `app_port` | Application port | `number` | `80` | no |
| `db_port` | PostgreSQL port | `number` | `5432` | no |
| `tags` | Extra tags | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `alb_security_group_id` | ALB security group |
| `bastion_security_group_id` | Bastion security group |
| `app_security_group_id` | Application security group |
| `db_security_group_id` | Database security group |
