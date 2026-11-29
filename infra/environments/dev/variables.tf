# [프로젝트별 수정] AWS 리전
variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "ap-northeast-2"
}

# [환경별 수정] AWS CLI 인증 프로파일
variable "aws_profile" {
  description = "AWS CLI profile"
  type        = string
  default     = "project"
}

# [프로젝트별 수정] 리소스 이름에 사용
variable "project_name" {
  description = "Project name"
  type        = string
  default     = "onprem-migration"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

# [프로젝트별 수정] VPC 네트워크 대역
variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.40.0.0/16"
}

# ALB 접근을 허용할 IP 대역
# 기본값은 접근 차단
variable "allowed_client_cidrs" {
  description = "Allowed client IPv4 CIDRs"
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for cidr in var.allowed_client_cidrs :
      can(cidrnetmask(cidr)) && cidr != "0.0.0.0/0"
    ])

    error_message = "Use restricted IPv4 CIDRs, not 0.0.0.0/0."
  }
}
