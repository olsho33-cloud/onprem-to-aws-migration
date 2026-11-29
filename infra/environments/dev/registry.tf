module "registry" {
  # Registry Module 디렉터리 참조
  source = "../../modules/registry"

  # locals.tf의 name_prefix 참조
  name_prefix = local.name_prefix

  # 실습 종료 시 이미지까지 삭제 가능
  force_delete = true
}
