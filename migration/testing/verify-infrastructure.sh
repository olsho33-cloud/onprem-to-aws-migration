#!/usr/bin/env bash

set -Eeuo pipefail

umask 077

export AWS_PAGER=""

# ==========================================
# 1. Project Configuration
# ==========================================

ROOT_DIR="$(
  cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd
)"

cd "$ROOT_DIR"

TF_DIR="$ROOT_DIR/infra/environments/dev"

REPORT_DIR="$ROOT_DIR/artifacts/integration"

mkdir -p "$REPORT_DIR"

# ==========================================
# 2. Terraform Outputs
# ==========================================

CLUSTER="$(
  terraform -chdir="$TF_DIR" output -raw ecs_cluster_name
)"

SERVICE="$(
  terraform -chdir="$TF_DIR" output -raw application_service_name
)"

TG_ARN="$(
  terraform -chdir="$TF_DIR" output -raw application_target_group_arn
)"

RDS_ID="$(
  terraform -chdir="$TF_DIR" output -raw db_instance_identifier
)"

APP_BUCKET="$(
  terraform -chdir="$TF_DIR" output -raw application_bucket_name
)"

VPC_ID="$(
  terraform -chdir="$TF_DIR" output -raw vpc_id
)"

ALB_SG="$(
  terraform -chdir="$TF_DIR" output -raw alb_security_group_id
)"

# ==========================================
# 3. ECS Service
# ==========================================

aws ecs wait services-stable \
  --cluster "$CLUSTER" \
  --services "$SERVICE"

aws ecs describe-services \
  --cluster "$CLUSTER" \
  --services "$SERVICE" \
  --output json \
  > "$REPORT_DIR/ecs-service.json"

# ==========================================
# 4. ALB Target Health
# ==========================================

aws elbv2 describe-target-health \
  --target-group-arn "$TG_ARN" \
  --output json \
  > "$REPORT_DIR/target-health.json"

# ==========================================
# 5. RDS Security
# ==========================================

aws rds describe-db-instances \
  --db-instance-identifier "$RDS_ID" \
  --output json \
  > "$REPORT_DIR/rds-instance.json"

# ==========================================
# 6. S3 Security
# ==========================================

aws s3api get-public-access-block \
  --bucket "$APP_BUCKET" \
  --output json \
  > "$REPORT_DIR/s3-public-access.json"

aws s3api get-bucket-versioning \
  --bucket "$APP_BUCKET" \
  --output json \
  > "$REPORT_DIR/s3-versioning.json"

aws s3api get-bucket-policy-status \
  --bucket "$APP_BUCKET" \
  --output json \
  > "$REPORT_DIR/s3-policy-status.json"

aws s3api get-bucket-encryption \
  --bucket "$APP_BUCKET" \
  --output json \
  > "$REPORT_DIR/s3-encryption.json"

# ==========================================
# 7. VPC Endpoints
# ==========================================

aws ec2 describe-vpc-endpoints \
  --filters "Name=vpc-id,Values=$VPC_ID" \
  --output json \
  > "$REPORT_DIR/vpc-endpoints.json"

# ==========================================
# 8. ALB Security Group
# ==========================================

aws ec2 describe-security-groups \
  --group-ids "$ALB_SG" \
  --output json \
  > "$REPORT_DIR/alb-security-group.json"

# ==========================================
# 9. Application Task Network
# ==========================================

TASK_ARN="$(
  aws ecs list-tasks \
    --cluster "$CLUSTER" \
    --service-name "$SERVICE" \
    --desired-status RUNNING \
    --query 'taskArns[0]' \
    --output text
)"

if [[ -z "$TASK_ARN" || "$TASK_ARN" == "None" ]]
then
  echo "[ERROR] No running application task"
  exit 1
fi

aws ecs describe-tasks \
  --cluster "$CLUSTER" \
  --tasks "$TASK_ARN" \
  --output json \
  > "$REPORT_DIR/ecs-task.json"

ENI_ID="$(
  python3 - "$REPORT_DIR/ecs-task.json" <<'PY'
import json
import sys

with open(sys.argv[1]) as f:
    data = json.load(f)

for attachment in data["tasks"][0]["attachments"]:
    for detail in attachment["details"]:
        if detail["name"] == "networkInterfaceId":
            print(detail["value"])
            sys.exit(0)

sys.exit("Network interface not found")
PY
)"

aws ec2 describe-network-interfaces \
  --network-interface-ids "$ENI_ID" \
  --output json \
  > "$REPORT_DIR/ecs-network.json"

# ==========================================
# 10. Automated Validation
# ==========================================

python3 - "$REPORT_DIR" <<'PY'
import json
import ipaddress
import sys

from pathlib import Path

root = Path(sys.argv[1])

results = []


def load(name):
    return json.loads((root / name).read_text())


def check(name, condition):

    status = "PASS" if condition else "FAIL"

    results.append({
        "test": name,
        "status": status
    })

    print(f"[{status}] {name}")


# ECS Service
service = load("ecs-service.json")["services"][0]

check(
    "ECS service active",
    service["status"] == "ACTIVE"
)

check(
    "ECS desired and running count",
    service["desiredCount"] == 1
    and service["runningCount"] == 1
    and service["pendingCount"] == 0
)

check(
    "ECS deployment completed",
    len(service["deployments"]) == 1
    and service["deployments"][0].get("rolloutState") == "COMPLETED"
)

# ALB Target Health
targets = load(
    "target-health.json"
)["TargetHealthDescriptions"]

check(
    "ALB target healthy",
    len(targets) == 1
    and all(
        target["TargetHealth"]["State"] == "healthy"
        for target in targets
    )
)

# RDS
db = load("rds-instance.json")["DBInstances"][0]

check(
    "RDS available",
    db["DBInstanceStatus"] == "available"
)

check(
    "RDS private",
    db["PubliclyAccessible"] is False
)

check(
    "RDS storage encrypted",
    db["StorageEncrypted"] is True
)

# S3
public_access = load(
    "s3-public-access.json"
)["PublicAccessBlockConfiguration"]

check(
    "S3 public access blocked",
    all(
        public_access.get(key) is True
        for key in (
            "BlockPublicAcls",
            "IgnorePublicAcls",
            "BlockPublicPolicy",
            "RestrictPublicBuckets"
        )
    )
)

check(
    "S3 bucket not public",
    load("s3-policy-status.json")["PolicyStatus"]["IsPublic"]
    is False
)

check(
    "S3 versioning enabled",
    load("s3-versioning.json").get("Status") == "Enabled"
)

encryption = load(
    "s3-encryption.json"
)["ServerSideEncryptionConfiguration"]["Rules"]

check(
    "S3 default encryption",
    any(
        rule.get(
            "ApplyServerSideEncryptionByDefault", {}
        ).get("SSEAlgorithm") in ("AES256", "aws:kms")
        for rule in encryption
    )
)

# VPC Endpoints
endpoints = load("vpc-endpoints.json")["VpcEndpoints"]

expected_services = {
    "ecr.api",
    "ecr.dkr",
    "logs",
    "secretsmanager",
    "s3"
}

available_services = set()

for endpoint in endpoints:

    if endpoint["State"] == "available":

        service_name = endpoint["ServiceName"]

        for expected in expected_services:

            if service_name.endswith("." + expected):
                available_services.add(expected)

check(
    "Required VPC endpoints available",
    expected_services.issubset(available_services)
)

# ALB Security Group
sg = load(
    "alb-security-group.json"
)["SecurityGroups"][0]

permissions = sg["IpPermissions"]

restricted = bool(permissions)

for permission in permissions:

    if (
        permission.get("IpProtocol") != "tcp"
        or permission.get("FromPort") != 80
        or permission.get("ToPort") != 80
        or not permission.get("IpRanges")
        or permission.get("Ipv6Ranges")
        or permission.get("PrefixListIds")
        or permission.get("UserIdGroupPairs")
    ):

        restricted = False
        continue

    for item in permission["IpRanges"]:

        network = ipaddress.ip_network(item["CidrIp"])

        if network.version != 4 or network.prefixlen != 32:
            restricted = False

check(
    "ALB ingress restricted to IPv4 /32",
    restricted
)

# ECS Network
eni = load(
    "ecs-network.json"
)["NetworkInterfaces"][0]

check(
    "Application task has no public IP",
    not eni.get("Association", {}).get("PublicIp")
)

check(
    "Application task uses private IP",
    ipaddress.ip_address(
        eni["PrivateIpAddress"]
    ).is_private
)

# Final Report
passed = all(
    result["status"] == "PASS"
    for result in results
)

report = {
    "status": "PASS" if passed else "FAIL",
    "results": results
}

(root / "infrastructure-validation.json").write_text(
    json.dumps(report, indent=2) + "\n"
)

if not passed:
    sys.exit("INFRASTRUCTURE_VALIDATION_FAILED")

print("INFRASTRUCTURE_VALIDATION_PASSED")
PY
