variable "origin_hostname" {
  description = "Owned origin DNS name covered by the regional certificate."
  type        = string
  nullable    = false

}

variable "origin_token" {
  description = "Random origin verification token. Stored in state."
  type        = string
  nullable    = false
  sensitive   = true
}
