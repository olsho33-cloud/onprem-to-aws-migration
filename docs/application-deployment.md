# AWS Application Deployment

## Architecture

- Internet-facing Application Load Balancer
- ECS Fargate in private application subnets
- RDS PostgreSQL in private database subnets
- Amazon ECR
- Amazon S3
- AWS Secrets Manager
- Amazon CloudWatch Logs
- Interface and Gateway VPC Endpoints

## Security Controls

- No public IP assigned to application tasks.
- ALB access restricted to an approved client CIDR.
- Separate ECS execution and application task roles.
- Dedicated least-privilege PostgreSQL application user.
- PostgreSQL TLS with verify-full.
- Application credentials injected from Secrets Manager.
- Application S3 access restricted to attachments/*.
- Non-root container execution.
- Linux capabilities dropped.
- No NAT Gateway required.

## Migration Controls

- Source database and files migrated before application deployment.
- Original on-premises data preserved.
- Application configured to use RDS and S3.
- Both environments remain read-only before cutover.

## Deployment Validation

- ECS service stability.
- ALB target health.
- Database connectivity.
- Order and customer data retrieval.
- Attachment retrieval from S3.
- Attachment integrity comparison.
- Read-only behavior.
- Private task network configuration.

## Lab Limitations

- Single ECS application task.
- Single-AZ RDS instance.
- Single-AZ interface endpoints.
- HTTP listener restricted to the approved client IP.
- No production user authentication.
- No automatic database credential rotation.
- Writable container root filesystem.
- Synthetic demonstration data only.

Production deployment requires HTTPS, authentication,
multi-AZ availability, stronger operational controls,
and appropriate monitoring and backup policies.
