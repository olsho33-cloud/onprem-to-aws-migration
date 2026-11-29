# Migration Cutover Runbook

## Objective

Transition the order application from the on-premises
environment to AWS while preserving existing data
and preventing concurrent writes.

## Preconditions

- Source application remains read-only.
- Target application remains read-only.
- Database migration validation has passed.
- File migration validation has passed.
- Application integration tests have passed.
- Infrastructure validation has passed.
- Cutover readiness decision is GO.
- Pre-cutover database backup is available.

## Cutover Procedure

1. Run migration/cutover/precheck.sh.
2. Revalidate the target database.
3. Create a pre-cutover source database backup.
4. Record the cutover start time.
5. Enable AWS application writes using Terraform.
6. Wait for ECS service stabilization.
7. Verify the expected task definition is deployed.
8. Verify source write protection.
9. Verify target write availability.
10. Create a controlled test order.
11. Validate the order and associated database changes.
12. Record the cutover completion time.

## Success Criteria

- Source application rejects write requests.
- Target application accepts valid order requests.
- New order IDs do not conflict with existing records.
- Order and order item counts increase as expected.
- Product stock is updated correctly.
- Foreign key integrity is preserved.
- Existing attachment retrieval remains functional.

## Abort Conditions

- Source write protection cannot be verified.
- Database integrity checks fail.
- ECS deployment fails or rolls back unexpectedly.
- ALB targets become unhealthy.
- Unexpected database changes are detected.
- New order creation cannot be confirmed.

## Rollback Before Target Writes

If no target writes have occurred:

1. Disable target writes.
2. Verify target write protection.
3. Verify database consistency.
4. Re-enable source writes.

## Rollback After Target Writes

If target writes have occurred:

1. Freeze target writes.
2. Drain in-flight write requests.
3. Capture the latest target database state.
4. Export target data.
5. Restore into an isolated source recovery database.
6. Validate restored data and sequences.
7. Switch the source application to the recovered database.
8. Re-enable source writes only after validation.

Never enable both environments for writes simultaneously.

## Recovery Objectives

- Planned rollback RPO target: zero lost committed orders.
- Planned rollback RTO target: 15 minutes.

These are laboratory targets, not production guarantees.

## Limitations

- Traffic switching is simulated using separate application URLs.
- No production DNS record is switched.
- Application-level write protection is used.
- Direct database writes are outside the write-freeze mechanism.
- No continuous change data capture is configured.
- Only synthetic demonstration data is used.
