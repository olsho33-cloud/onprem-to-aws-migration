# On-Premises to AWS Migration

**온프레미스 주문 관리 시스템을 AWS로 이전하고, 데이터 무결성 검증부터 Cutover·Rollback·CI/CD까지 구현한 개인 클라우드 인프라 프로젝트입니다.**

![AWS](https://img.shields.io/badge/AWS-232F3E?logo=amazonwebservices&logoColor=white) ![Terraform](https://img.shields.io/badge/Terraform-844FBA?logo=terraform&logoColor=white) ![Docker](https://img.shields.io/badge/Docker-2496ED?logo=docker&logoColor=white) ![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?logo=postgresql&logoColor=white) ![Python](https://img.shields.io/badge/Python-3776AB?logo=python&logoColor=white) ![GitHub Actions](https://img.shields.io/badge/GitHub_Actions-2088FF?logo=githubactions&logoColor=white)

## 1. 프로젝트 개요

Docker Compose로 기존 온프레미스 환경을 모의 구성하고, PostgreSQL 데이터베이스와 로컬 첨부파일을 각각 Amazon RDS와 Amazon S3로 이전했습니다. 기존 애플리케이션의 핵심 로직을 유지하면서 관리형 서비스로 전환하는 Replatform 전략을 적용했습니다.

- **프로젝트 유형:** 개인 실습 및 포트폴리오
- **리전:** ap-northeast-2 (서울)
- **마이그레이션 방식:** PostgreSQL Backup/Restore 및 S3 파일 이전
- **핵심 목표:** 데이터 정합성 확보, 안전한 전환 및 복구, 보안 중심의 인프라 자동화

## 2. 아키텍처

```mermaid
flowchart LR
    subgraph Local["On-Premises (Docker Compose)"]
        Src["Flask API"]
        PG[("PostgreSQL 16")]
        Files["Local files"]
        Src --> PG
        Src --> Files
    end

    Client["Authorized client"] --> ALB
    subgraph VPC["AWS VPC · 2 AZ 후보"]
        subgraph Public["Public subnets"]
            ALB["ALB :80"]
            Worker["Migration Worker<br/>Temporary Fargate task"]
        end
        subgraph Private["Private application subnets"]
            ECS["ECS Fargate :8080"]
            EP["Interface endpoints"]
        end
        subgraph DB["Private DB subnets"]
            RDS[("RDS PostgreSQL :5432")]
        end
        ALB --> ECS
        ECS --> RDS
        ECS --> EP
        Worker --> RDS
        Worker --> EP
    end

    PG -. "pg_dump" .-> Backup[("S3 migration bucket")]
    Backup --> Worker
    Files -. "sync" .-> S3[("S3 application bucket")]
    Worker --> Backup
    ECS --> GW["S3 Gateway endpoint"] --> S3

    EP --> ECR["ECR"]
    EP --> SM["Secrets Manager"]
    EP --> CW["CloudWatch Logs"]
    GitHub["GitHub Actions"] --> OIDC["IAM / OIDC"]
    OIDC --> ECR
    OIDC --> ECS
```

| 기존 환경 | AWS 전환 환경 |
|---|---|
| Docker Compose / Flask | ECS Fargate + ALB |
| PostgreSQL Container | RDS PostgreSQL |
| Local File Storage | S3 |
| 로컬 컨테이너 이미지 | ECR |
| 로컬 환경변수 | Secrets Manager |
| 컨테이너 로그 | CloudWatch Logs |

애플리케이션과 RDS는 Private Subnet에 배치하고, 애플리케이션 Task의 공인 IP를 비활성화했습니다. NAT Gateway 대신 ECR API/DKR, Logs, Secrets Manager Interface Endpoint와 S3 Gateway Endpoint를 구성했습니다. 일회성 Migration Worker는 Public Subnet에서 실행하되 인바운드 연결은 허용하지 않습니다.

## 3. 주요 구현

| 영역 | 구현 내용 |
|---|---|
| IaC | Terraform 모듈 기반 VPC, Security Group, RDS, ECS, ECR, S3, IAM 구축 |
| Database Migration | pg_dump Custom Format, SHA-256 검증, ECS Worker 기반 pg_restore |
| File Migration | S3 객체 이전, DB 첨부파일 메타데이터와 객체 목록 및 파일 해시 비교 |
| Cutover | 양쪽 쓰기 상태 확인, 최종 검증, AWS 쓰기 활성화 |
| Reverse Migration | AWS에서 생성된 데이터까지 백업하고 별도 로컬 Recovery DB로 복원 |
| CI/CD | GitHub Actions 테스트, Docker Build, Trivy, OIDC 인증, Immutable Image Tag, ECS Rolling Deployment |
| Operations | CloudWatch Logs 기반 장애 분석, Terraform Drift 동기화, 리소스 정리 |

## 4. 마이그레이션 및 검증 절차

```mermaid
flowchart TD
    A["Source assessment"] --> B["Source write freeze"]
    B --> C["Backup + SHA-256"]
    C --> D["RDS restore / S3 upload"]
    D --> E["DB · File · API · Infrastructure validation"]
    E --> F{"GO / NO-GO"}
    F -->|NO-GO| G["원인 수정 및 재검증"]
    G --> E
    F -->|GO| H["AWS 쓰기 활성화"]
    H --> I["신규 주문 생성 및 조회 검증"]
    I --> J["Reverse migration / Rollback rehearsal"]
```

### 데이터 무결성 검증

단순 Row Count 비교뿐 아니라 다음 검증을 구현했습니다.

- 고객·상품·주문·주문 항목·첨부파일 테이블의 데이터 체크섬
- 외래키 무결성, 주문 금액 합계, 재고 합계, 주문 상태별 개수, Sequence 상태
- S3 객체 수, DB에 기록된 파일명과 객체 Key 일치 여부, 파일별 SHA-256
- 양쪽 API 응답 및 첨부파일 비교, Health/Readiness, 쓰기 차단 여부

초기 합성 데이터는 고객 100명, 상품 50개, 주문 1,000건, 주문 항목 1,000건, 첨부파일 100개로 구성했습니다. 실제 고객 데이터는 사용하지 않았습니다.

### Cutover와 Rollback

원본 시스템의 쓰기를 중지한 뒤 데이터 일치를 확인하고, 대상 시스템의 쓰기를 활성화합니다. 전환 후 신규 주문을 생성하여 AWS에서 정상 처리되는지 확인합니다.

Rollback은 단순히 이전 애플리케이션 Revision으로 돌아가는 것과 구분했습니다. AWS에서 추가된 주문까지 보존할 수 있도록 RDS를 백업하여 별도의 `orders_recovery` 데이터베이스에 복원하는 역마이그레이션 절차를 구현했습니다. 계획된 복구 시험이며, 실제 장애 상황에서 무손실 복구를 보장하는 것은 아닙니다.

## 5. 보안 설계

- ALB 접근 IP 제한 및 Security Group 간 참조를 통한 네트워크 격리
- RDS Public Access 비활성화, 저장소 암호화, TLS `verify-full` 연결
- RDS 관리자 계정과 애플리케이션 전용 DB 사용자 분리, 필요한 SQL 권한만 부여
- ECS Execution Role / Task Role / GitHub Deploy Role 분리
- GitHub OIDC Trust Policy를 특정 저장소와 main 브랜치로 제한
- S3 Public Access Block, SSE-S3, Versioning, TLS 강제 정책 및 객체 Prefix 단위 IAM 권한
- Non-root 컨테이너, 불필요한 Linux Capability 제거, Trivy 취약점 검사
- Terraform State, 실제 tfvars, DB 백업, Secret 및 검증 원본 파일의 Git 제외

## 6. CI/CD

```mermaid
flowchart LR
    Push["Git Push"] --> CI["Application CI<br/>Test / Build / Scan"]
    Manual["Manual CD"] --> Gate["Test / Build / Scan"]
    Gate --> Auth["OIDC"]
    Auth --> Registry["ECR Push"]
    Registry --> Deploy["ECS Task Revision<br/>Rolling Deployment"]
    Deploy --> Check["Service & Target Health"]
    Check --> Sync["Terraform reconciliation"]
```

CI는 Git Push 및 PR에서 코드와 컨테이너를 검증합니다. CD는 마이그레이션 환경의 변경 통제를 위해 main 브랜치에서 수동 실행하도록 구성했습니다. CI 성공만으로 배포 성공으로 판단하지 않고, 실제 ECS Task Definition과 ALB Target 상태를 확인합니다.

## 7. 트러블슈팅

실습 중 발생한 문제를 분석하고 다음과 같이 개선했습니다.

| 문제 | 원인 / 해결 |
|---|---|
| Migration Task ECR 인증 타임아웃 | Private DNS 활성화 이후 Worker의 Endpoint 접근이 차단됨 → Migration SG의 HTTPS 접근 허용 |
| RDS Role 설정 실패 | 관리형 PostgreSQL에서 제한된 Role 속성 변경 → 불필요한 관리자 전용 속성 제거 |
| CloudWatch Log Stream 조회 실패 | Task 종료 상태와 로그 생성 여부를 구분하여 확인 |
| Trivy Action 실행 실패 | 존재하지 않는 버전 참조 → 유효한 릴리스로 수정 |
| Trivy DB 다운로드 실패 | 대체 DB 저장소 및 Timeout 구성 |
| libzstd1 취약점 검출 | Dockerfile에서 패키지 업그레이드, 재빌드 및 설치 버전 검증 |
| GitHub OIDC 인증 실패 | Subject Claim 불일치 → Owner/Repository ID를 포함한 정확한 Trust 조건 적용 |
| ECR DescribeImages 실패 | 저장소 URL과 이름 혼동 → Repository Name만 사용 |
| Terraform 동기화 실패 | CI 성공과 CD 성공을 구분하고 실제 배포 이미지 태그를 검증한 후 Plan 생성 |

## 8. 저장소 구조

```text
.
├── app/                   # Flask API, Dockerfile, tests
├── onprem/                # PostgreSQL 초기화 SQL, 로컬 파일 경로
├── compose.yaml           # 온프레미스 모의 환경
├── compose.recovery.yaml  # 복구 DB 연결 설정
├── infra/
│   ├── environments/dev/  # Terraform Root Module
│   └── modules/           # Network, DB, ECS, IAM 등
├── migration/
│   ├── database/          # 백업 및 복원
│   ├── files/             # 파일 이전
│   ├── worker/            # ECS Migration Worker
│   ├── testing/           # 데이터 및 통합 검증
│   ├── cutover/           # 서비스 전환
│   └── rollback/          # 역마이그레이션
├── scripts/               # 배포 상태 동기화 및 운영 도구
├── docs/                  # 프로젝트 문서
└── .github/workflows/     # CI/CD
```

## 9. 로컬 실행

필요 도구: Docker 및 Docker Compose, Python 3.12, Git. AWS 단계에서는 AWS CLI v2와 Terraform이 추가로 필요합니다.

새로 클론한 실습 디렉터리에서만 아래 초기화를 실행합니다. 기존 데이터 또는 `.env` 파일은 덮어쓰지 않습니다.

```bash
# 로컬 전용 DB 비밀번호 생성
if [ ! -f .env ]; then
  (umask 077; sed "s/REPLACE_ME/$(openssl rand -hex 24)/" .env.example > .env)
fi

# 합성 첨부파일 생성
mkdir -p onprem/files
for i in $(seq 1 100); do
  if [ ! -e "onprem/files/invoice-${i}.txt" ]; then
    printf 'Invoice ID: %s\nOrder ID: %s\nSource: On-Premises\n' \
      "$i" "$i" > "onprem/files/invoice-${i}.txt"
  fi
done

docker compose up -d --build --wait
curl -fsS http://127.0.0.1:8080/health
curl -fsS http://127.0.0.1:8080/ready
curl -fsS http://127.0.0.1:8080/api/v1/stats
```

AWS 구축은 기존 실습의 단계별 절차에 따라 진행해야 합니다. 이 저장소는 실제 실습 코드이며, 최종 Terraform 설정을 신규 계정에서 한 번에 적용하는 방식은 권장하지 않습니다. 이미지 등록, DB 복원, Secret 초기화, Service 활성화 순서를 지켜야 합니다. 별도 재사용 템플릿과 기존 Terraform State는 혼용하지 않습니다.

## 10. 운영 환경과의 차이 및 개선 방향

비용과 학습 범위를 고려하여 RDS Single-AZ, ECS Task 1개, Interface Endpoint 단일 AZ 배치, IP 제한 HTTP ALB를 사용했습니다. 사용자 인증, HTTPS, 다중 AZ 가용성, 실시간 CDC 및 자동 복구는 운영 전환 시 추가 검토가 필요한 사항입니다.

- 대용량·최소 중단 마이그레이션: AWS DMS CDC 등 검토
- 고가용성: RDS Multi-AZ, 다중 Task, Endpoint AZ 분산
- 운영 보안: ACM 기반 HTTPS, 사용자 인증, 감사 로깅, Secret 회전
- 운영 자동화: 원격 State 및 잠금, 경보·대시보드, 복구 자동화

실습 종료 시에는 배포 중단, 데이터 백업, Terraform Destroy Plan 검토, 잔여 과금 리소스 확인 순으로 정리합니다. AWS 리소스의 실제 현재 상태나 비용은 이 README만으로 보장하지 않습니다.

---

**핵심 학습:** 데이터 이전 자체뿐 아니라 이전 전후의 정합성, 쓰기 전환, 복구, 배포 및 보안까지 하나의 마이그레이션 수명 주기로 관리하는 방법을 학습했습니다.
