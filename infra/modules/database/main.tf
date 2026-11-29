# ==========================================
# 1. DB Subnet Group
# ==========================================

resource "aws_db_subnet_group" "main" {
  name = "${var.name_prefix}-db-subnets"

  description = "Private subnets for PostgreSQL"

  # variables.tf의 private_db_subnet_ids 참조
  # Root Module에서 Network Module의
  # private_db_subnet_ids 출력을 전달받음
  subnet_ids = var.private_db_subnet_ids

  tags = {
    Name = "${var.name_prefix}-db-subnets"
  }
}

# ==========================================
# 2. DB Parameter Group
# ==========================================

resource "aws_db_parameter_group" "main" {
  name_prefix = "${var.name_prefix}-postgres-"

  # variables.tf의 parameter_group_family 참조
  # PostgreSQL 16에서는 postgres16 사용
  family = var.parameter_group_family

  description = "Secure PostgreSQL parameters"

  # SSL/TLS 연결 강제
  parameter {
    name         = "rds.force_ssl"
    value        = "1"
    apply_method = "pending-reboot"
  }

  # 장시간 실행되는 쿼리 기록
  # 단위: 밀리초
  parameter {
    name         = "log_min_duration_statement"
    value        = "1000"
    apply_method = "immediate"
  }

  # Parameter Group 교체 시 새 그룹을 먼저 생성
  lifecycle {
    create_before_destroy = true
  }

  tags = {
    Name = "${var.name_prefix}-postgres-params"
  }
}

# ==========================================
# 3. RDS PostgreSQL
# ==========================================

resource "aws_db_instance" "main" {

  # RDS 인스턴스 식별자
  identifier = "${var.name_prefix}-postgres"

  # PostgreSQL 엔진 설정
  engine = "postgres"

  # variables.tf의 engine_version 참조
  engine_version = var.engine_version

  # variables.tf의 instance_class 참조
  instance_class = var.instance_class

  # ========================================
  # Storage
  # ========================================

  # variables.tf의 allocated_storage 참조
  allocated_storage = var.allocated_storage

  storage_type = "gp3"

  # 스토리지 자동 확장 비활성화
  max_allocated_storage = 0

  # AWS 관리형 KMS 키를 이용한 스토리지 암호화
  storage_encrypted = true

  # ========================================
  # Database Authentication
  # ========================================

  # variables.tf의 db_name 참조
  db_name = var.db_name

  # variables.tf의 master_username 참조
  username = var.master_username

  # RDS가 관리자 비밀번호를 생성하고
  # Secrets Manager에서 관리하도록 설정
  #
  # Terraform 코드에 password를 직접 작성하지 않음
  manage_master_user_password = true

  port = 5432

  # ========================================
  # Network Security
  # ========================================

  # 위 aws_db_subnet_group.main의 name 속성 참조
  # RDS를 Private DB Subnet에 배치
  db_subnet_group_name = aws_db_subnet_group.main.name

  # variables.tf의 db_security_group_id 참조
  # Root Module에서 Security Module의
  # db_security_group_id 출력을 전달받음
  vpc_security_group_ids = [
    var.db_security_group_id
  ]

  # 외부 인터넷 접근 차단
  publicly_accessible = false

  # 위 aws_db_parameter_group.main의 name 참조
  # SSL 강제 및 쿼리 로그 설정 적용
  parameter_group_name = aws_db_parameter_group.main.name

  # ========================================
  # Availability
  # ========================================

  # variables.tf의 multi_az 참조
  # 비용 절감을 위해 기본값 false
  multi_az = var.multi_az

  # PostgreSQL 마이너 버전 자동 업데이트
  auto_minor_version_upgrade = true

  allow_major_version_upgrade = false

  # 실습 중 설정 변경 즉시 반영 요청
  apply_immediately = true

  # ========================================
  # Backup
  # ========================================

  # variables.tf의 backup_retention_period 참조
  backup_retention_period = var.backup_retention_period

  # UTC 기준 백업 시간
  backup_window = "18:00-18:30"

  # UTC 기준 유지보수 시간
  maintenance_window = "sun:19:00-sun:19:30"

  copy_tags_to_snapshot = true

  # ========================================
  # Monitoring
  # ========================================

  # Enhanced Monitoring 비활성화
  monitoring_interval = 0

  # Performance Insights 비활성화
  performance_insights_enabled = false

  # 추가 CloudWatch Logs 내보내기는
  # 운영 모니터링 단계에서 검토
  enabled_cloudwatch_logs_exports = []

  # ========================================
  # Cleanup
  # ========================================

  # variables.tf의 deletion_protection 참조
  deletion_protection = var.deletion_protection

  # variables.tf의 skip_final_snapshot 참조
  skip_final_snapshot = var.skip_final_snapshot

  # 최종 스냅샷을 활성화할 경우 사용할 이름
  final_snapshot_identifier = (
    var.skip_final_snapshot
    ? null
    : "${var.name_prefix}-postgres-final"
  )

  # RDS 삭제 시 자동 백업도 제거
  delete_automated_backups = true

  tags = {
    Name = "${var.name_prefix}-postgres"
    Tier = "database"
  }
}
