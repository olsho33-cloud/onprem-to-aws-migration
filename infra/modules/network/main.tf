# ==========================================
# 1. Subnet CIDR 계산
# ==========================================

locals {
  # VPC CIDR을 더 작은 Subnet CIDR로 분할
  # 기본 /16 VPC에서는 각각 /24 Subnet 생성
  public_cidrs = [
    cidrsubnet(var.vpc_cidr, 8, 1),
    cidrsubnet(var.vpc_cidr, 8, 2)
  ]

  private_app_cidrs = [
    cidrsubnet(var.vpc_cidr, 8, 11),
    cidrsubnet(var.vpc_cidr, 8, 12)
  ]

  private_db_cidrs = [
    cidrsubnet(var.vpc_cidr, 8, 21),
    cidrsubnet(var.vpc_cidr, 8, 22)
  ]
}

# ==========================================
# 2. VPC
# ==========================================

resource "aws_vpc" "main" {
  # variables.tf의 vpc_cidr 변수 참조
  cidr_block = var.vpc_cidr

  # AWS 서비스의 DNS 이름 사용
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = {
    Name = "${var.name_prefix}-vpc"
  }
}

# ==========================================
# 3. Internet Gateway
# ==========================================

resource "aws_internet_gateway" "main" {
  # 위 aws_vpc.main 리소스의 id 참조
  # Internet Gateway를 해당 VPC에 연결
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.name_prefix}-igw"
  }
}

# ==========================================
# 4. Public Subnets
# ==========================================

resource "aws_subnet" "public" {
  count = 2

  # aws_vpc.main의 id 참조
  # Subnet을 해당 VPC 내부에 생성
  vpc_id = aws_vpc.main.id

  # local.public_cidrs에서 현재 인덱스의 CIDR 참조
  cidr_block = local.public_cidrs[count.index]

  # 전달받은 AZ 목록에서 현재 인덱스 참조
  availability_zone = var.availability_zones[count.index]

  # EC2 생성 시 Public IP 자동 할당 방지
  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-public-${count.index + 1}"
    Tier = "public"
  }
}

# ==========================================
# 5. Private Application Subnets
# ==========================================

resource "aws_subnet" "private_app" {
  count = 2

  # aws_vpc.main의 id 참조
  vpc_id = aws_vpc.main.id

  # local.private_app_cidrs의 CIDR 참조
  cidr_block = local.private_app_cidrs[count.index]

  # 전달받은 AZ 목록 참조
  availability_zone = var.availability_zones[count.index]

  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-private-app-${count.index + 1}"
    Tier = "application"
  }
}

# ==========================================
# 6. Private Database Subnets
# ==========================================

resource "aws_subnet" "private_db" {
  count = 2

  # aws_vpc.main의 id 참조
  vpc_id = aws_vpc.main.id

  # local.private_db_cidrs의 CIDR 참조
  cidr_block = local.private_db_cidrs[count.index]

  # 전달받은 AZ 목록 참조
  availability_zone = var.availability_zones[count.index]

  map_public_ip_on_launch = false

  tags = {
    Name = "${var.name_prefix}-private-db-${count.index + 1}"
    Tier = "database"
  }
}

# ==========================================
# 7. Public Route Table
# ==========================================

resource "aws_route_table" "public" {
  # aws_vpc.main의 id 참조
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"

    # aws_internet_gateway.main의 id 참조
    # 외부 목적지 트래픽을 IGW로 전달
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.name_prefix}-public-rt"
  }
}

# Public Subnet 2개에 Route Table 연결
resource "aws_route_table_association" "public" {
  count = 2

  # aws_subnet.public의 현재 인덱스 id 참조
  subnet_id = aws_subnet.public[count.index].id

  # aws_route_table.public의 id 참조
  route_table_id = aws_route_table.public.id
}

# ==========================================
# 8. Private Application Route Table
# ==========================================

resource "aws_route_table" "private_app" {
  # aws_vpc.main의 id 참조
  vpc_id = aws_vpc.main.id

  # 현재는 인터넷 연결 경로를 생성하지 않음
  # 이후 NAT 또는 Endpoint 구성 검토

  tags = {
    Name = "${var.name_prefix}-private-app-rt"
  }
}

resource "aws_route_table_association" "private_app" {
  count = 2

  # aws_subnet.private_app의 현재 인덱스 id 참조
  subnet_id = aws_subnet.private_app[count.index].id

  # aws_route_table.private_app의 id 참조
  route_table_id = aws_route_table.private_app.id
}

# ==========================================
# 9. Private Database Route Table
# ==========================================

resource "aws_route_table" "private_db" {
  # aws_vpc.main의 id 참조
  vpc_id = aws_vpc.main.id

  # 외부 인터넷 경로 없이 VPC 내부 통신만 허용

  tags = {
    Name = "${var.name_prefix}-private-db-rt"
  }
}

resource "aws_route_table_association" "private_db" {
  count = 2

  # aws_subnet.private_db의 현재 인덱스 id 참조
  subnet_id = aws_subnet.private_db[count.index].id

  # aws_route_table.private_db의 id 참조
  route_table_id = aws_route_table.private_db.id
}
