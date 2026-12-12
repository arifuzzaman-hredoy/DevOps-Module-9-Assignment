# Module: `alb`

Creates the internet-facing Application Load Balancer, the application target
group with health checks, and a port 80 listener. HTTPS is optional and driven
by an ACM certificate ARN.

## What it creates

- Internet-facing ALB across the two public subnets
- Target group (`HTTP:80`, health check `/api/health`, 200 matcher)
- HTTP listener on port 80
- Optional HTTPS listener (443, TLS 1.2/1.3 policy) when `certificate_arn` is
  set; port 80 then returns an `HTTP_301` redirect to HTTPS instead of forwarding

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `name` | Name prefix (max 32 chars including suffixes) | `string` | — | yes |
| `vpc_id` | VPC ID | `string` | — | yes |
| `public_subnet_ids` | At least two public subnets | `list(string)` | — | yes |
| `security_group_ids` | ALB security groups | `list(string)` | — | yes |
| `app_port` | Target port | `number` | `80` | no |
| `health_check_path` | Health check path | `string` | `/health.html` | no |
| `certificate_arn` | ACM certificate for HTTPS | `string` | `""` | no |
| `tags` | Extra tags | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `alb_id` / `alb_arn` | ALB identity |
| `alb_dns_name` | Public DNS name |
| `alb_zone_id` | Canonical hosted zone ID |
| `target_group_arn` / `target_group_name` | Target group |
| `http_listener_arn` | Port 80 listener |
| `https_listener_arn` | HTTPS listener, or `null` |
