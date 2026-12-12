# Module: `rds`

Creates a private PostgreSQL instance in the database subnets, a DB subnet
group, and an SSM `SecureString` parameter holding the generated password.

## Security and secret handling

- `random_password` generates a 24-character password at apply time.
- The password is written to SSM Parameter Store as a **SecureString** and is
  never present in any committed file.
- The only consumers are the application instances, whose IAM policy is scoped
  to that single parameter ARN.
- `publicly_accessible = false`, storage encryption enabled, private DB subnet
  group, and no egress from the database security group.

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `name` | Resource name prefix | `string` | — | yes |
| `db_subnet_ids` | Private DB subnets (≥ 2) | `list(string)` | — | yes |
| `security_group_ids` | Database security groups | `list(string)` | — | yes |
| `instance_class` | RDS instance class | `string` | `db.t3.micro` | no |
| `engine_version` | PostgreSQL major version | `string` | `16` | no |
| `database_name` | Application database | `string` | `appdb` | no |
| `master_username` | Master username | `string` | `appuser` | no |
| `allocated_storage` | Storage in GiB | `number` | `20` | no |
| `max_allocated_storage` | Storage autoscaling ceiling | `number` | `100` | no |
| `multi_az` | Multi-AZ standby | `bool` | `false` | no |
| `backup_retention_period` | Backup retention days (0 disables) | `number` | `1` | no |
| `deletion_protection` | RDS deletion protection | `bool` | `false` | no |
| `ssm_parameter_name` | SecureString parameter name | `string` | — | yes |
| `tags` | Extra tags | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `db_instance_id` / `db_instance_arn` | RDS identity |
| `db_endpoint` | `host:port` |
| `db_address` | Hostname |
| `db_port` | Port |
| `db_name` / `db_username` | Database and user |
| `db_password` | Generated password (sensitive) |
| `db_secret_parameter_name` / `db_secret_parameter_arn` | SSM SecureString location |
| `db_subnet_group_name` | DB subnet group |
