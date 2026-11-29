# Source Environment Assessment

## Source Environment

- Application: Flask / Gunicorn
- Runtime: Python 3.12
- Container platform: Docker Compose
- Database: PostgreSQL 16
- File storage: Local filesystem
- Application port: 8080
- Database port: 5432

## Application Dependencies

- PostgreSQL database
- Local attachment storage
- Environment variables
- Docker internal networking

## Target Environment

- Amazon ECS Fargate
- Amazon ECR
- Amazon RDS PostgreSQL
- Amazon S3
- Application Load Balancer
- AWS Secrets Manager
- Amazon CloudWatch Logs

## Migration Strategy

The application and database will be replatformed
to AWS managed services.

Local attachment files will be migrated to Amazon S3.

## Migration Risks

- Data loss during migration
- Database schema incompatibility
- Missing attachment files
- Database connection failures
- Incorrect IAM permissions
- Application downtime
- Data inconsistency during cutover

## Success Criteria

- Source and target table counts match
- Source and target database checksums match
- Attachment file checksums match
- Application health checks succeed
- Existing orders remain accessible
- New orders can be created after cutover
- Rollback procedures are documented and tested
