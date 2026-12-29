variable "yourname" {
  description = "Lowercase, no spaces. Used to name all resources."
  type        = string
}

variable "location" {
  description = "Azure region. If you hit a quota error in East US, use West US 2."
  type        = string
  default     = "East US"
}

variable "target_url" {
  description = "The website to monitor. Must include https://"
  type        = string
}

variable "alert_email" {
  type = string
}

variable "alert_phone" {
  description = "E.164 format, e.g. +15125550100"
  type        = string
}

variable "tags" {
  type = map(string)
  default = {
    project    = "uptime-monitor"
    managed_by = "terraform"
  }
}