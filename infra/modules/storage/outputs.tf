output "migration_bucket_name" {
  # main.tf의 migration 버킷 이름 참조
  value = aws_s3_bucket.main["migration"].bucket
}

output "migration_bucket_arn" {
  # main.tf의 migration 버킷 ARN 참조
  value = aws_s3_bucket.main["migration"].arn
}

output "application_bucket_name" {
  # main.tf의 application 버킷 이름 참조
  value = aws_s3_bucket.main["application"].bucket
}

output "application_bucket_arn" {
  # main.tf의 application 버킷 ARN 참조
  value = aws_s3_bucket.main["application"].arn
}
