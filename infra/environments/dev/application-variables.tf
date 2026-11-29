variable "application_image_tag" {
  type    = string
  default = "v2"
}

variable "application_desired_count" {
  type    = number
  default = 1
}

variable "application_read_only" {
  type    = bool
  default = true
}
