output "vpc_id" {
  description = "Created VPC ID"

  # main.tf의 aws_vpc.main.id 반환
  value = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "Public subnet IDs"

  # aws_subnet.public 리소스 전체의 id 반환
  value = aws_subnet.public[*].id
}

output "private_app_subnet_ids" {
  description = "Private application subnet IDs"

  # aws_subnet.private_app 리소스 전체의 id 반환
  value = aws_subnet.private_app[*].id
}

output "private_db_subnet_ids" {
  description = "Private database subnet IDs"

  # aws_subnet.private_db 리소스 전체의 id 반환
  value = aws_subnet.private_db[*].id
}

output "private_app_route_table_id" {
  description = "Private application route table ID"

  # aws_route_table.private_app의 id 반환
  value = aws_route_table.private_app.id
}

output "private_db_route_table_id" {
  description = "Private database route table ID"

  # aws_route_table.private_db의 id 반환
  value = aws_route_table.private_db.id
}

output "availability_zones" {
  description = "Selected availability zones"
  value       = var.availability_zones
}
