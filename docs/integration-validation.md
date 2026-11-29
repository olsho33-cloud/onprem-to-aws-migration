# Integration Validation

## Objective

Validate the functional and data consistency of the
on-premises and AWS environments before cutover.

## Validation Scope

- Application health and readiness.
- Complete order list comparison.
- Individual order detail comparison.
- Database table counts and checksums.
- Foreign key integrity.
- Database sequence consistency.
- Attachment retrieval and SHA-256 verification.
- Read-only enforcement.
- Invalid resource handling.
- Sequential API response time measurements.
- ECS service and ALB target health.
- RDS and S3 security configuration.
- Private application task networking.
- Required VPC endpoint availability.

## Automation

The following scripts are used:

- migration/testing/integration-test.py
- migration/testing/verify-infrastructure.sh
- migration/testing/run-verify.sh
- migration/testing/verify-files.sh
- migration/testing/generate-report.py

## Cutover Decision

GO requires all technical validation checks to pass.

NO-GO requires investigation and remediation before
the application write path is enabled.

The source environment must remain read-only until
the migration decision is finalized.

## Evidence Handling

Raw validation results are stored under artifacts/.

Raw reports may contain infrastructure identifiers
and application data and must not be committed directly.

## Limitations

This is a controlled migration laboratory.

Response time measurements are not load tests.

The validation does not replace a comprehensive
security audit, disaster recovery exercise,
or production change approval process.
