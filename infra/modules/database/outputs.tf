output "db_instance_identifier" {
  description = "RDS instance identifier"

  # main.tf의 aws_db_instance.main.identifier 반환
  value = aws_db_instance.main.identifier
}

output "db_address" {
  description = "RDS hostname without port"

  # main.tf의 aws_db_instance.main.address 반환
  value = aws_db_instance.main.address
}

output "db_endpoint" {
  description = "RDS endpoint including port"

  # main.tf의 aws_db_instance.main.endpoint 반환
  value = aws_db_instance.main.endpoint
}

output "db_port" {
  description = "PostgreSQL port"

  # main.tf의 aws_db_instance.main.port 반환
  value = aws_db_instance.main.port
}

output "db_name" {
  description = "Database name"

  # main.tf의 aws_db_instance.main.db_name 반환
  value = aws_db_instance.main.db_name
}

output "master_secret_arn" {
  description = "RDS managed master secret ARN"

  # aws_db_instance.main의 master_user_secret 블록 참조
  # RDS가 생성한 Secrets Manager Secret의 ARN 반환
  # 실제 비밀번호는 반환하지 않음
  value = aws_db_instance.main.master_user_secret[0].secret_arn
}

output "db_subnet_group_name" {
  description = "Database subnet group name"

  # main.tf의 aws_db_subnet_group.main.name 반환
  value = aws_db_subnet_group.main.name
}

output "db_parameter_group_name" {
  description = "Database parameter group name"

  # main.tf의 aws_db_parameter_group.main.name 반환
  value = aws_db_parameter_group.main.name
}
