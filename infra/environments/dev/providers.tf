provider "aws" {
  # variables.tf의 aws_region 변수 참조
  region = var.aws_region

  # variables.tf의 aws_profile 변수 참조
  profile = var.aws_profile

  # 모든 AWS 리소스에 공통 태그 적용
  default_tags {
    # locals.tf의 common_tags 참조
    tags = local.common_tags
  }
}
