# PostgreSQL Database Migration

## Source

- PostgreSQL 16
- Docker Compose
- On-premises simulated environment

## Target

- Amazon RDS PostgreSQL 16
- Private database subnets
- Encrypted storage
- TLS certificate verification

## Migration Method

1. Enable source application read-only mode.
2. Generate PostgreSQL custom-format backup.
3. Generate source database validation baseline.
4. Calculate SHA-256 backup checksum.
5. Upload backup to encrypted Amazon S3.
6. Launch an ECS Fargate migration task.
7. Retrieve RDS credentials from Secrets Manager.
8. Download and validate the backup.
9. Restore using pg_restore in a single transaction.
10. Run database validation using a separate ECS task.
11. Compare source and target validation results.

## Security Controls

- No public access to RDS
- No SSH access to migration tasks
- IAM task roles
- Separate ECS execution and task roles
- TLS verify-full
- Non-root containers
- Encrypted S3 objects
- No hardcoded database credentials

## Validation Criteria

- Table row counts
- Table content checksums
- Foreign key integrity
- Total order amount
- Product stock
- Order status distribution
- Sequence state

## Validation Result

The migration is accepted only when the source and
target validation files match.

## Limitations

- Small-scale migration using pg_dump and pg_restore
- Planned write downtime
- No continuous change data capture
- Single-AZ target database for cost optimization

Validation status: PASS
