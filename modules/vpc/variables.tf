variable "name" {
  description = "Prefix used in the Name tag of every network resource."
  type        = string
}

variable "cidr_block" {
  description = "IPv4 CIDR block for the VPC (for example 10.20.0.0/16)."
  type        = string

  validation {
    condition     = can(cidrhost(var.cidr_block, 0))
    error_message = "cidr_block must be a valid IPv4 CIDR, for example 10.20.0.0/16."
  }

  validation {
    condition     = tonumber(split("/", var.cidr_block)[1]) <= 20
    error_message = "cidr_block must be /20 or larger so that six /24 subnets fit."
  }
}

variable "availability_zones" {
  description = "Availability Zones to spread the subnets across. Must contain at least two zones."
  type        = list(string)

  validation {
    condition     = length(var.availability_zones) >= 2 && length(var.availability_zones) <= 3
    error_message = "availability_zones must contain two or three AZ names."
  }

  validation {
    condition     = length(distinct(var.availability_zones)) == length(var.availability_zones)
    error_message = "availability_zones must not contain duplicates."
  }
}

variable "public_subnet_cidrs" {
  description = "CIDR for each public subnet, one per AZ, in the same order as availability_zones."
  type        = list(string)
}

variable "app_subnet_cidrs" {
  description = "CIDR for each private application subnet, one per AZ, in the same order as availability_zones."
  type        = list(string)
}

variable "db_subnet_cidrs" {
  description = "CIDR for each private database subnet, one per AZ, in the same order as availability_zones."
  type        = list(string)
}

variable "nat_gateway_per_az" {
  description = "Create one NAT gateway per AZ (true, highly available) or a single shared NAT gateway (false, cheaper)."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Additional tags merged into every resource."
  type        = map(string)
  default     = {}
}
