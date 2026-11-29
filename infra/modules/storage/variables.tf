variable "name_prefix" {
  description = "Resource name prefix"
  type        = string
}

variable "account_id" {
  description = "AWS account ID for unique bucket names"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

# 실습 환경에서 버킷 내부 객체까지 삭제할 수 있도록 설정
# 실제 운영 환경에서는 false 권장
variable "force_destroy" {
  description = "Allow deletion of non-empty buckets"
  type        = bool
  default     = true
}
