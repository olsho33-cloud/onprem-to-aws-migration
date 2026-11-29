output "alb_security_group_id" {
  # main.tf의 aws_security_group.alb.id 반환
  value = aws_security_group.alb.id
}

output "app_security_group_id" {
  # main.tf의 aws_security_group.app.id 반환
  value = aws_security_group.app.id
}

output "db_security_group_id" {
  # main.tf의 aws_security_group.db.id 반환
  value = aws_security_group.db.id
}

output "migration_security_group_id" {
  # main.tf의 aws_security_group.migration.id 반환
  value = aws_security_group.migration.id
}
