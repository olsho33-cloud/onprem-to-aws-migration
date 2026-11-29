output "interface_endpoint_ids" {
  value = {
    for name, endpoint in aws_vpc_endpoint.interface :
    name => endpoint.id
  }
}

output "s3_endpoint_id" {
  value = aws_vpc_endpoint.s3.id
}

output "endpoint_security_group_id" {
  value = aws_security_group.endpoint.id
}
