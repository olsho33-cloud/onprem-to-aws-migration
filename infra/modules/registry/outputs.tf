output "application_repository_url" {
  # application ECR Repository URL 참조
  value = aws_ecr_repository.main["application"].repository_url
}

output "application_repository_arn" {
  # application ECR Repository ARN 참조
  value = aws_ecr_repository.main["application"].arn
}

output "migration_repository_url" {
  # migration ECR Repository URL 참조
  value = aws_ecr_repository.main["migration"].repository_url
}

output "migration_repository_arn" {
  # migration ECR Repository ARN 참조
  value = aws_ecr_repository.main["migration"].arn
}
