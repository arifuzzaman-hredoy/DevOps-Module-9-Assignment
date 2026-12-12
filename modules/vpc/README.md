# Module: `vpc`

Builds a three-tier VPC: public, private application and private database
subnets across two (or three) Availability Zones, with separate route tables
per tier. Subnet CIDRs and AZs are **inputs**, never hard-coded.

## What it creates

- 1 VPC with DNS support and DNS hostnames enabled
- 1 internet gateway and a public route table (`0.0.0.0/0` → IGW)
- Public subnets (auto-assign public IPs) in every AZ
- Private application subnets with outbound-only NAT routing
- Private database subnets with a route table that has **no** default route
- One NAT gateway per AZ (or a single shared one when `nat_gateway_per_az = false`)

## Design notes

- **No hard-coded network values.** `availability_zones`, `public_subnet_cidrs`,
  `app_subnet_cidrs` and `db_subnet_cidrs` are all supplied by the caller.
- Each tier has its own route table; associations are keyed by AZ so routing
  never depends on list order.
- The database route table intentionally has no `0.0.0.0/0` route, so the DB
  tier has no internet path in either direction.
- NAT gateways are placed in public subnets, one per AZ for high availability.
  Set `nat_gateway_per_az = false` to save cost in ephemeral environments.

## Inputs

| Name | Description | Type | Default | Required |
|------|-------------|------|---------|:--------:|
| `name` | Prefix for Name tags | `string` | — | yes |
| `cidr_block` | VPC CIDR (`/20` or larger) | `string` | — | yes |
| `availability_zones` | 2–3 distinct AZ names | `list(string)` | — | yes |
| `public_subnet_cidrs` | One CIDR per AZ | `list(string)` | — | yes |
| `app_subnet_cidrs` | One CIDR per AZ | `list(string)` | — | yes |
| `db_subnet_cidrs` | One CIDR per AZ | `list(string)` | — | yes |
| `nat_gateway_per_az` | One NAT per AZ vs. a single NAT | `bool` | `true` | no |
| `tags` | Extra tags merged into every resource | `map(string)` | `{}` | no |

## Outputs

| Name | Description |
|------|-------------|
| `vpc_id` | VPC ID |
| `vpc_cidr_block` | VPC CIDR |
| `availability_zones` | AZs in use |
| `public_subnet_ids` / `app_subnet_ids` / `db_subnet_ids` | Subnet IDs ordered by AZ |
| `public_subnet_ids_by_az` / `app_subnet_ids_by_az` / `db_subnet_ids_by_az` | AZ → subnet ID maps |
| `public_subnet_cidrs_by_az` / `app_subnet_cidrs_by_az` / `db_subnet_cidrs_by_az` | AZ → CIDR maps |
| `public_route_table_id` | Public route table |
| `app_route_table_ids` | Per-AZ application route tables |
| `db_route_table_id` | Database route table (no internet route) |
| `nat_gateway_ids` | AZ → NAT gateway ID |
| `nat_public_ips` | Elastic IPs of the NAT gateways |
