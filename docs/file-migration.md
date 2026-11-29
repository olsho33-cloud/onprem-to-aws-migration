# File Storage Migration

## Source Environment

- Local filesystem
- Docker Compose bind-mounted attachment directory
- PostgreSQL attachment metadata

## Target Environment

- Amazon S3 application bucket
- Attachment prefix: attachments/
- Server-side encryption using SSE-S3
- S3 Versioning enabled
- Public access blocked

## Migration Strategy

The application storage backend is changed from
the local filesystem to Amazon S3.

Existing database object keys are preserved.

## Migration Procedure

1. Freeze source application writes.
2. Validate the source file inventory.
3. Validate source SHA-256 checksums.
4. Upload files using AWS CLI.
5. Retrieve the S3 object inventory.
6. Compare database metadata with S3 object keys.
7. Download target objects to a temporary directory.
8. Compare source and target SHA-256 checksums.
9. Verify S3 security settings.

## Security Controls

- S3 Block Public Access
- BucketOwnerEnforced object ownership
- SSE-S3 encryption
- HTTPS-only bucket policy
- S3 Versioning
- Symbolic link upload prevention
- No automatic destination object deletion
- Automatic removal of temporary validation files

## Validation Criteria

- Source and target file counts match.
- Source and target file names match.
- All SHA-256 checksums match.
- Database metadata matches S3 object keys.
- Unauthenticated object access is denied.

## Limitations

- Small-scale migration using AWS CLI.
- No continuous file synchronization.
- Source writes must remain frozen during migration.
- Application-level download testing is performed
  after the AWS application deployment.

## Validation Result

Validation status: PASS

Source files: 100

Target objects: 100

File checksums: MATCH

Database metadata: MATCH
