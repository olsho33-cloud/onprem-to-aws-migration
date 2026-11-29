# ==========================================
# 1. S3 Bucket 이름 정의
# ==========================================

locals {
  # variables.tf의 프로젝트명, 계정 ID, 리전 참조
  # 전 세계에서 고유해야 하는 S3 이름 구성
  buckets = {
    migration   = "${var.name_prefix}-migration-${var.account_id}-${var.aws_region}"
    application = "${var.name_prefix}-files-${var.account_id}-${var.aws_region}"
  }
}

# ==========================================
# 2. S3 Bucket 생성
# ==========================================

resource "aws_s3_bucket" "main" {
  # local.buckets의 migration, application 항목 반복
  for_each = local.buckets

  # 현재 반복 중인 버킷 이름 참조
  bucket = each.value

  # variables.tf의 force_destroy 참조
  force_destroy = var.force_destroy

  tags = {
    Name = each.value
    Role = each.key
  }
}

# ==========================================
# 3. Public Access Block
# ==========================================

resource "aws_s3_bucket_public_access_block" "main" {
  # 위 aws_s3_bucket.main 리소스 전체 참조
  for_each = aws_s3_bucket.main

  # 현재 반복 중인 S3 Bucket의 id 참조
  bucket = each.value.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ==========================================
# 4. Object Ownership
# ==========================================

resource "aws_s3_bucket_ownership_controls" "main" {
  # aws_s3_bucket.main 리소스 전체 참조
  for_each = aws_s3_bucket.main

  # 현재 S3 Bucket의 id 참조
  bucket = each.value.id

  rule {
    # ACL 비활성화 및 버킷 소유자 중심 관리
    object_ownership = "BucketOwnerEnforced"
  }
}

# ==========================================
# 5. Server-Side Encryption
# ==========================================

resource "aws_s3_bucket_server_side_encryption_configuration" "main" {
  # aws_s3_bucket.main 리소스 전체 참조
  for_each = aws_s3_bucket.main

  # 현재 S3 Bucket의 id 참조
  bucket = each.value.id

  rule {
    apply_server_side_encryption_by_default {
      # 추가 KMS 키 비용 없이 S3 관리형 암호화 적용
      sse_algorithm = "AES256"
    }
  }
}

# ==========================================
# 6. Versioning
# ==========================================

resource "aws_s3_bucket_versioning" "main" {
  # aws_s3_bucket.main 리소스 전체 참조
  for_each = aws_s3_bucket.main

  # 현재 S3 Bucket의 id 참조
  bucket = each.value.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ==========================================
# 7. HTTPS 강제
# ==========================================

resource "aws_s3_bucket_policy" "secure_transport" {
  # aws_s3_bucket.main 리소스 전체 참조
  for_each = aws_s3_bucket.main

  # 현재 S3 Bucket의 id 참조
  bucket = each.value.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid       = "DenyInsecureTransport"
        Effect    = "Deny"
        Principal = "*"
        Action    = "s3:*"

        # 현재 S3 Bucket의 ARN 및 내부 객체 ARN 참조
        Resource = [
          each.value.arn,
          "${each.value.arn}/*"
        ]

        Condition = {
          Bool = {
            "aws:SecureTransport" = "false"
          }
        }
      }
    ]
  })
}

# ==========================================
# 8. Lifecycle
# ==========================================

resource "aws_s3_bucket_lifecycle_configuration" "migration" {
  # aws_s3_bucket.main 중 migration 버킷의 id 참조
  bucket = aws_s3_bucket.main["migration"].id

  rule {
    id     = "migration-backup-expiration"
    status = "Enabled"

    filter {}

    # 실습용 백업의 장기 보관 방지
    expiration {
      days = 7
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }

  # aws_s3_bucket_versioning.main의 migration 설정이
  # 완료된 후 Lifecycle 적용
  depends_on = [
    aws_s3_bucket_versioning.main
  ]
}
