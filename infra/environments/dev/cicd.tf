# ==========================================
# 1. Existing GitHub OIDC Provider
# ==========================================

# AWS 계정에 이미 존재하는 OIDC Provider 조회
# 공유 리소스이므로 Terraform에서 생성하거나 삭제하지 않음

data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

# ==========================================
# 2. GitHub OIDC Trust Policy
# ==========================================

data "aws_iam_policy_document" "github_assume_role" {

  statement {

    effect = "Allow"

    actions = [
      "sts:AssumeRoleWithWebIdentity"
    ]

    principals {

      type = "Federated"

      # 위 data 블록에서 조회한 OIDC Provider ARN
      identifiers = [
        data.aws_iam_openid_connect_provider.github.arn
      ]
    }

    condition {

      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"

      values = [
        "sts.amazonaws.com"
      ]
    }

    condition {

      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"

      # 지정한 저장소의 main 브랜치에서만
      # 해당 IAM Role을 사용할 수 있도록 제한

      values = [
        "repo:${var.github_owner}@292767241/${var.github_repository}@1476966287:ref:refs/heads/${var.github_branch}"
      ]
    }
  }
}

# ==========================================
# 3. GitHub Actions IAM Role
# ==========================================

resource "aws_iam_role" "github_actions" {

  name = "${local.name_prefix}-github-actions"

  # 위 Trust Policy data 블록에서 생성한 JSON 참조
  assume_role_policy = data.aws_iam_policy_document.github_assume_role.json

  max_session_duration = 3600
}

# ==========================================
# 4. Deployment Permissions
# ==========================================

data "aws_iam_policy_document" "github_deployment" {

  # ECR 인증 토큰은 리소스 단위 제한을 지원하지 않음
  statement {

    sid = "ECRAuthentication"

    actions = [
      "ecr:GetAuthorizationToken"
    ]

    resources = ["*"]
  }

  # Application Repository에만 이미지 업로드 허용
  statement {

    sid = "ApplicationImageAccess"

    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:DescribeImages"
    ]

    # Registry Module의 Application Repository ARN 참조
    resources = [
      module.registry.application_repository_arn
    ]
  }

  # Task Definition 조회 및 신규 Revision 등록
  # 해당 API의 리소스 수준 제한 특성을 고려하여
  # RegisterTaskDefinition 등의 권한은 별도 관리
  statement {

    sid = "TaskDefinitionManagement"

    actions = [
      "ecs:DescribeTaskDefinition",
      "ecs:RegisterTaskDefinition"
    ]

    resources = ["*"]
  }

  # 특정 ECS Service에 대해서만 배포 및 조회 허용
  statement {

    sid = "ApplicationServiceDeployment"

    actions = [
      "ecs:DescribeServices",
      "ecs:UpdateService"
    ]

    # 현재 계정, Region, Cluster, Service 이름으로
    # 대상 ECS Service ARN 구성
    resources = [
      "arn:aws:ecs:${var.aws_region}:${data.aws_caller_identity.current.account_id}:service/${module.migration.cluster_name}/${module.application.service_name}"
    ]
  }

  # Application Target Group 상태 확인
  statement {

    sid = "TargetHealthValidation"

    actions = [
      "elasticloadbalancing:DescribeTargetHealth"
    ]

    resources = ["*"]
  }

  # Application 전용 IAM Role만 ECS에 전달 가능
  statement {

    sid = "PassApplicationRoles"

    actions = [
      "iam:PassRole"
    ]

    # Application Module의 Execution Role 및
    # Task Role ARN Output 참조
    resources = [
      module.application.execution_role_arn,
      module.application.task_role_arn
    ]

    condition {

      test     = "StringEquals"
      variable = "iam:PassedToService"

      values = [
        "ecs-tasks.amazonaws.com"
      ]
    }
  }
}

resource "aws_iam_role_policy" "github_deployment" {

  name = "${local.name_prefix}-github-deployment"

  # 위 aws_iam_role.github_actions의 Role 이름 참조
  role = aws_iam_role.github_actions.name

  # 위 IAM Policy Document의 JSON 참조
  policy = data.aws_iam_policy_document.github_deployment.json
}

# ==========================================
# 5. Outputs
# ==========================================

output "github_actions_role_arn" {

  description = "IAM Role ARN for GitHub Actions"

  # GitHub Actions에서 OIDC 인증 시 사용하는 Role ARN
  value = aws_iam_role.github_actions.arn
}
