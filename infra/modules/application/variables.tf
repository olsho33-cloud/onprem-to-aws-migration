variable "name_prefix" {
  type = string
}

variable "aws_region" {
  type = string
}

variable "account_id" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "private_app_subnet_ids" {
  type = list(string)
}

variable "alb_security_group_id" {
  type = string
}

variable "app_security_group_id" {
  type = string
}

variable "cluster_arn" {
  type = string
}

variable "repository_url" {
  type = string
}

variable "repository_arn" {
  type = string
}

variable "image_tag" {
  type = string
}

variable "application_bucket_name" {
  type = string
}

variable "application_bucket_arn" {
  type = string
}

variable "application_db_secret_arn" {
  type = string
}

variable "db_host" {
  type = string
}

variable "db_port" {
  type = number
}

variable "db_name" {
  type = string
}

variable "desired_count" {
  type    = number
  default = 1

  validation {
    condition = (
      var.desired_count >= 0 &&
      var.desired_count == floor(var.desired_count)
    )
    error_message = "Desired count must be a non-negative integer."
  }
}

variable "read_only" {
  type    = bool
  default = true
}

variable "cpu" {
  type    = number
  default = 256
}

variable "memory" {
  type    = number
  default = 512
}

variable "container_port" {
  type    = number
  default = 8080
}
