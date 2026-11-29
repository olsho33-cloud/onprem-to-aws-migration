output "application_service_name" {
  value = module.application.service_name
}

output "application_task_definition_arn" {
  value = module.application.task_definition_arn
}

output "application_alb_dns_name" {
  value = module.application.alb_dns_name
}

output "application_alb_arn" {
  value = module.application.alb_arn
}

output "application_url" {
  value = "http://${module.application.alb_dns_name}"
}

output "application_target_group_arn" {
  value = module.application.target_group_arn
}

output "application_log_group_name" {
  value = module.application.log_group_name
}

output "application_execution_role_arn" {
  value = module.application.execution_role_arn
}

output "application_task_role_arn" {
  value = module.application.task_role_arn
}
