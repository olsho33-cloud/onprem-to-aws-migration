output "db_instance_identifier" {
  # Database Module의 outputs.tf 참조
  value = module.database.db_instance_identifier
}

output "db_address" {
  # Database Module의 db_address 출력 참조
  value = module.database.db_address
}

output "db_endpoint" {
  # Database Module의 db_endpoint 출력 참조
  value = module.database.db_endpoint
}

output "db_port" {
  # Database Module의 db_port 출력 참조
  value = module.database.db_port
}

output "db_name" {
  # Database Module의 db_name 출력 참조
  value = module.database.db_name
}

output "db_master_secret_arn" {
  # Database Module의 master_secret_arn 출력 참조
  value = module.database.master_secret_arn
}

output "db_subnet_group_name" {
  # Database Module의 db_subnet_group_name 출력 참조
  value = module.database.db_subnet_group_name
}

output "db_parameter_group_name" {
  # Database Module의 db_parameter_group_name 출력 참조
  value = module.database.db_parameter_group_name
}
