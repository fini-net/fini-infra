# variables.tf

variable "hostname" {
  description = "Fully qualified domain name for the monitoring server"
  type        = string
  default     = "mon00.fini.net"
}
