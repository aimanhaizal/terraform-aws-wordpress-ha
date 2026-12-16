variable "aws_region" {
  description = "Region approved for this assessment."
  type        = string
  default     = "ap-southeast-1"
  validation {
    condition     = var.aws_region == "ap-southeast-1"
    error_message = "Use Singapore for the approved network."
  }
}

variable "availability_zones" {
  nullable    = false
  description = "Two distinct Singapore AZs in subnet order."
  type        = tuple([string, string])
  default     = ["ap-southeast-1a", "ap-southeast-1b"]
}

variable "subnet_cidrs" {
  nullable    = false
  description = "Six distinct /24 networks in the site VPC, ordered by zone."
  type = object({
    public      = tuple([string, string])
    application = tuple([string, string])
    database    = tuple([string, string])
  })
  default = {
    public      = ["10.0.0.0/24", "10.0.1.0/24"]
    application = ["10.0.10.0/24", "10.0.11.0/24"]
    database    = ["10.0.20.0/24", "10.0.21.0/24"]
  }
}

variable "database" {
  nullable    = false
  description = "MySQL engine, class, gp3 capacity in GiB and schema name."
  type = object({
    engine_version    = string
    instance_class    = string
    allocated_storage = number
    name              = string
  })
  default = {
    engine_version    = "8.4"
    instance_class    = "db.t4g.micro"
    allocated_storage = 20
    name              = "wordpress"
  }
}

variable "origin_hostname" {
  description = "Owned origin DNS name covered by the regional certificate."
  type        = string
  nullable    = false
  validation {
    condition = (
      length(var.origin_hostname) <= 253 &&
      alltrue([for label in split(".", var.origin_hostname) : length(label) <= 63]) &&
      !can(regex("^[0-9.]+$", var.origin_hostname)) &&
      can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?([.][a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", var.origin_hostname)) &&
      !endswith(var.origin_hostname, ".amazonaws.com")
    )
    error_message = "Use an owned lowercase DNS hostname, without scheme or port."
  }
}

variable "certificate_arn" {
  description = "Existing validated regional ACM certificate ARN."
  type        = string
  nullable    = false
  validation {
    condition     = can(regex("^arn:aws:acm:ap-southeast-1:[0-9]{12}:certificate/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.certificate_arn))
    error_message = "Use an existing ACM certificate ARN from Singapore."
  }
}

variable "origin_token" {
  description = "Random origin verification token. Stored in state."
  type        = string
  nullable    = false
  sensitive   = true
  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{32,100}$", var.origin_token))
    error_message = "Supply a 32-100 character base64url token without padding."
  }
}

variable "instance_type" {
  description = "x86_64 EC2 instance class."
  type        = string
  nullable    = false
  default     = "t3.micro"
  validation {
    condition     = can(regex("^[a-z0-9-]+[.][a-z0-9-]+$", var.instance_type))
    error_message = "Supply an EC2 family and size compatible with x86_64."
  }
}

variable "application_enabled" {
  description = "Create the ASG and scaling resources after administrative setup."
  type        = bool
  nullable    = false
  default     = true
}
