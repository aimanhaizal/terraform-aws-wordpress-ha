variable "availability_zones" {
  description = "Two distinct Singapore AZs in subnet order."
  type        = tuple([string, string])
  validation {
    condition     = length(distinct(var.availability_zones)) == 2 && alltrue([for az in var.availability_zones : can(regex("^ap-southeast-1[a-z]$", az))])
    error_message = "Choose two distinct Singapore Availability Zones."
  }
}

variable "subnet_cidrs" {
  description = "Six distinct /24 networks in the site VPC, ordered by zone."
  type = object({
    public      = tuple([string, string])
    application = tuple([string, string])
    database    = tuple([string, string])
  })
  validation {
    condition     = length(distinct(flatten(values(var.subnet_cidrs)))) == 6 && alltrue([for c in flatten(values(var.subnet_cidrs)) : can(cidrnetmask(c)) && can(regex("^10[.]0[.](0|[1-9][0-9]{0,2})[.]0/24$", c))])
    error_message = "Provide six unique canonical 10.0.x.0/24 networks."
  }
}
