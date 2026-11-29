output "cluster_name" {
  # main.tf의 ECS Cluster 이름 참조
  value = aws_ecs_cluster.main.name
}

output "cluster_arn" {
  # main.tf의 ECS Cluster ARN 참조
  value = aws_ecs_cluster.main.arn
}

output "task_definition_arn" {
  # main.tf의 Migration Task Definition ARN 참조
  value = aws_ecs_task_definition.main.arn
}

output "execution_role_arn" {
  # iam.tf의 Execution Role ARN 참조
  value = aws_iam_role.execution.arn
}

output "task_role_arn" {
  # iam.tf의 Task Role ARN 참조
  value = aws_iam_role.task.arn
}

output "log_group_name" {
  # main.tf의 CloudWatch Log Group 이름 참조
  value = aws_cloudwatch_log_group.main.name
}
