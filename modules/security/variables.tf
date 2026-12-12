variable "name" {
  description = "Prefix used for security group names."
  type        = string
}

variable "vpc_id" {
  description = "VPC the security groups belong to."
  type        = string
}

variable "vpc_cidr_block" {
  description = "VPC CIDR, used to scope DNS egress to the VPC resolver."
  type        = string
}

variable "ssh_ingress_cidr" {
  description = "Your own public IP in CIDR form (for example 203.0.113.10/32). Only this range may SSH to the bastion."
  type        = string

  validation {
    condition     = can(cidrhost(var.ssh_ingress_cidr, 0))
    error_message = "ssh_ingress_cidr must be a valid CIDR such as 203.0.113.10/32."
  }

  validation {
    condition     = var.ssh_ingress_cidr != "0.0.0.0/0"
    error_message = "ssh_ingress_cidr must never be 0.0.0.0/0; supply your own public IP as a /32."
  }
}

variable "app_port" {
  description = "TCP port the application listens on (nginx front door on the app instances)."
  type        = number
  default     = 80
}

variable "db_port" {
  description = "TCP port of the PostgreSQL database."
  type        = number
  default     = 5432
}

variable "tags" {
  description = "Additional tags merged into every resource."
  type        = map(string)
  default     = {}
}
