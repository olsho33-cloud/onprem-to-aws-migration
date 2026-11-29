variable "name_prefix" {
  description = "Resource name prefix"
  type        = string
}

variable "force_delete" {
  description = "Allow repository deletion with images"
  type        = bool
  default     = true
}
