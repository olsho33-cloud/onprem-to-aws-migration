module "endpoints" {

  source = "../../modules/endpoints"

  # locals.tf의 프로젝트 이름
  name_prefix = local.name_prefix

  aws_region = var.aws_region

  # Network Module의 VPC ID
  vpc_id = module.network.vpc_id

  # Network Module의 Private Application Subnet 목록
  private_app_subnet_ids = module.network.private_app_subnet_ids

  # Network Module의 Private Application Route Table ID
  private_app_route_table_id = module.network.private_app_route_table_id

  # Security Module의 Application SG ID
  app_security_group_id = module.security.app_security_group_id

  # Security Module의 Migration SG ID
  # Private DNS 활성화 이후 Migration Worker도
  # Interface Endpoint를 사용하므로 접근 허용 필요
  migration_security_group_id = module.security.migration_security_group_id
}

output "interface_endpoint_ids" {
  value = module.endpoints.interface_endpoint_ids
}

output "s3_endpoint_id" {
  value = module.endpoints.s3_endpoint_id
}
