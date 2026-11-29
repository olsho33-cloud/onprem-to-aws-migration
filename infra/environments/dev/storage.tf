# 현재 인증된 AWS 계정 정보 조회
data "aws_caller_identity" "current" {}

module "storage" {
  # Storage Module 디렉터리 참조
  source = "../../modules/storage"

  # locals.tf의 name_prefix 참조
  name_prefix = local.name_prefix

  # 위 data.aws_caller_identity.current의
  # account_id 속성 참조
  account_id = data.aws_caller_identity.current.account_id

  # variables.tf의 AWS 리전 참조
  aws_region = var.aws_region

  # 실습 종료 시 객체까지 삭제 가능
  force_destroy = true
}
