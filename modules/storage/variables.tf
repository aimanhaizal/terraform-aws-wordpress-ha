variable "subnet_ids" {
  description = "Two application subnet IDs."
  type        = tuple([string, string])
}

variable "security_group_id" {
  description = "Dedicated storage security group ID."
  type        = string
}

variable "role_arn" {
  description = "Application role allowed to mount content."
  type        = string
}
