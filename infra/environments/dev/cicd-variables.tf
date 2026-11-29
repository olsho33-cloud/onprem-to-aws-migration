# [프로젝트별 수정] GitHub 저장소 소유자
variable "github_owner" {
  type = string
}

# [프로젝트별 수정] GitHub 저장소 이름
variable "github_repository" {
  type    = string
  default = "onprem-to-aws-migration"
}

# [프로젝트별 수정] 배포 허용 브랜치
variable "github_branch" {
  type    = string
  default = "main"
}
