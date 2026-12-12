output "vpc_id" {
  description = "ID of the VPC."
  value       = aws_vpc.this.id
}

output "vpc_cidr_block" {
  description = "CIDR block of the VPC."
  value       = aws_vpc.this.cidr_block
}

output "availability_zones" {
  description = "Availability Zones the subnets are spread across."
  value       = local.azs
}

output "public_subnet_ids" {
  description = "Public subnet IDs, ordered like availability_zones."
  value       = [for az in local.azs : aws_subnet.public[az].id]
}

output "app_subnet_ids" {
  description = "Private application subnet IDs, ordered like availability_zones."
  value       = [for az in local.azs : aws_subnet.app[az].id]
}

output "db_subnet_ids" {
  description = "Private database subnet IDs, ordered like availability_zones."
  value       = [for az in local.azs : aws_subnet.db[az].id]
}

output "public_subnet_ids_by_az" {
  description = "Map of AZ name to public subnet ID."
  value       = { for az, s in aws_subnet.public : az => s.id }
}

output "app_subnet_ids_by_az" {
  description = "Map of AZ name to private application subnet ID."
  value       = { for az, s in aws_subnet.app : az => s.id }
}

output "db_subnet_ids_by_az" {
  description = "Map of AZ name to private database subnet ID."
  value       = { for az, s in aws_subnet.db : az => s.id }
}

output "public_subnet_cidrs_by_az" {
  description = "Map of AZ name to public subnet CIDR."
  value       = { for az, s in aws_subnet.public : az => s.cidr_block }
}

output "app_subnet_cidrs_by_az" {
  description = "Map of AZ name to private application subnet CIDR."
  value       = { for az, s in aws_subnet.app : az => s.cidr_block }
}

output "db_subnet_cidrs_by_az" {
  description = "Map of AZ name to private database subnet CIDR."
  value       = { for az, s in aws_subnet.db : az => s.cidr_block }
}

output "public_route_table_id" {
  description = "ID of the route table shared by the public subnets."
  value       = aws_route_table.public.id
}

output "app_route_table_ids" {
  description = "IDs of the per-AZ private application route tables."
  value       = { for az, rt in aws_route_table.app : az => rt.id }
}

output "db_route_table_id" {
  description = "ID of the database route table (no internet route)."
  value       = aws_route_table.db.id
}

output "nat_gateway_ids" {
  description = "Map of AZ name to NAT gateway ID."
  value       = { for az, nat in aws_nat_gateway.this : az => nat.id }
}

output "nat_public_ips" {
  description = "Elastic IPs used by the NAT gateways."
  value       = [for eip in aws_eip.nat : eip.public_ip]
}
