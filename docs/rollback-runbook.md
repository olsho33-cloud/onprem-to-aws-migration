# Reverse Migration and Rollback Runbook

## Objective

Recover the on-premises order application after
AWS cutover without losing committed AWS orders.

## Recovery Strategy

- Planned write freeze.
- Logical PostgreSQL backup using pg_dump.
- Encrypted S3 backup transfer.
- SHA-256 checksum validation.
- Restore into an isolated recovery database.
- Preserve the original source database.
- Validate table contents and sequences.
- Prevent concurrent application writes.

## Recovery Procedure

1. Prepare the migration export worker.
2. Enable temporary export IAM permissions.
3. Disable AWS application writes.
4. Verify both environments are read-only.
5. Wait for the AWS deployment to stabilize.
6. Export the latest RDS database.
7. Upload the backup and checksum to S3.
8. Download and verify the backup.
9. Create the isolated recovery database.
10. Restore the database in a single transaction.
11. Compare AWS and recovered database baselines.
12. Connect the on-premises application to recovery DB.
13. Run complete application integration tests.
14. Enable on-premises application writes.
15. Record recovery results and elapsed time.

## Security Controls

- Private RDS database.
- TLS certificate verification.
- Secrets Manager database credentials.
- Non-root migration containers.
- Restricted S3 export permissions.
- Server-side encryption.
- Temporary IAM permissions removed after recovery.
- Raw database backups excluded from Git.

## Final AWS Cutback

1. Disable recovered on-premises application writes.
2. Confirm no local data changes have occurred.
3. Verify database consistency.
4. Re-enable AWS application writes.
5. Verify service readiness and order retrieval.

If local writes have occurred, synchronize those
changes before enabling AWS writes.

## Recovery Objectives

- Planned recovery data loss target: zero records.
- Recovery elapsed time target: 15 minutes.
- Actual measurements are recorded under artifacts/.

## Limitations

- RDS remains accessible during the recovery exercise.
- No catastrophic database failure is simulated.
- No continuous replication or CDC is configured.
- Write freeze is enforced at the application layer.
- Direct database writes are outside the freeze mechanism.
- No new orders are committed during the recovered
  on-premises read-write test.
- File attachments are unchanged during cutover.
- Production DNS switching is not performed.
- The local recovery database uses the existing
  laboratory PostgreSQL container.
