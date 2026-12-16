variable "certificate_arn" {
  description = "Existing validated regional ACM certificate ARN."
  type        = string
  nullable    = false

}

variable "origin_token" {
  description = "Random origin verification token. Stored in state."
  type        = string
  nullable    = false
  sensitive   = true
}

variable "instance_type" {
  description = "x86_64 EC2 instance class."
  type        = string
  nullable    = false

}

variable "application_enabled" {
  description = "Create the ASG and scaling resources after administrative setup."
  type        = bool
  nullable    = false

}

variable "region" {
  description = "Region for runtime secret retrieval."
  type        = string
  nullable    = false

}

variable "site_domain" {
  description = "Canonical CloudFront viewer hostname."
  type        = string
  nullable    = false

}

variable "auth_secret_arn" {
  description = "Shared authentication seed ARN."
  type        = string
  nullable    = false

}

variable "vpc_id" {
  description = "Site vpc id."
  type        = string
  nullable    = false

}

variable "public_subnet_ids" {
  description = "Site public subnet ids."
  type        = tuple([string, string])
  nullable    = false

}

variable "application_subnet_ids" {
  description = "Site application subnet ids."
  type        = tuple([string, string])
  nullable    = false

}

variable "instance_profile_name" {
  description = "Site instance profile name."
  type        = string
  nullable    = false

}

variable "security_group_ids" {
  description = "Site security group ids."
  type        = object({ alb = string, ec2 = string })
  nullable    = false

}

variable "database_name" {
  description = "Site database name."
  type        = string
  nullable    = false

}

variable "database_endpoint" {
  description = "Private MySQL hostname and port."
  type        = string
  nullable    = false

}

variable "application_secret_arn" {
  description = "Site application secret arn."
  type        = string
  nullable    = false

}

variable "efs_id" {
  description = "Site efs id."
  type        = string
  nullable    = false

}

variable "access_point_id" {
  description = "Site access point id."
  type        = string
  nullable    = false

}
