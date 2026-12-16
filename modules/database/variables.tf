variable "subnet_ids" {
  description = "Two isolated database subnet IDs."
  type        = tuple([string, string])
}

variable "security_group_id" {
  description = "Dedicated database security group ID."
  type        = string
}

variable "settings" {
  description = "MySQL engine, class, gp3 capacity in GiB and schema name."
  type = object({
    engine_version    = string
    instance_class    = string
    allocated_storage = number
    name              = string
  })
  validation {
    condition = (can(regex("^db[.][a-z0-9-]+[.][a-z0-9-]+$", var.settings.instance_class)) &&
    can(regex("^[0-9]+[.][0-9]+([.][0-9]+)?$", var.settings.engine_version)))
    error_message = "Supply a db.family.size class and numeric MySQL major.minor or major.minor.patch version."
  }
  validation {
    condition     = can(regex("^[A-Za-z][A-Za-z0-9]{0,63}$", var.settings.name)) && var.settings.allocated_storage >= 20 && floor(var.settings.allocated_storage) == var.settings.allocated_storage
    error_message = "Use at least 20 whole GiB and an alphanumeric schema name starting with a letter."
  }
}
