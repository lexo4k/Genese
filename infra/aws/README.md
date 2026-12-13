# TelaViva AWS media storage and CDN foundation

This Terraform stack provisions a private S3 bucket and CloudFront distribution with Origin Access Control. Public S3 access is blocked, objects are encrypted at rest, versioning is enabled, and incomplete multipart uploads are cleaned up.

This is infrastructure code, not a deployed service. It does not create an AWS account, buy a domain, ingest content, configure DRM, or grant content rights.

## Prerequisites

- AWS account controlled by TelaViva and billing access.
- AWS CLI authenticated to the intended account (`aws sts get-caller-identity`).
- Terraform >= 1.6 and a globally unique bucket name.

## Deploy only after cost approval

```sh
cd infra/aws
terraform init
terraform validate
terraform plan -var="media_bucket_name=YOUR-UNIQUE-BUCKET-NAME"
# Review AWS pricing and the plan before applying.
terraform apply -var="media_bucket_name=YOUR-UNIQUE-BUCKET-NAME"
```

Do not apply until the account owner has reviewed AWS pricing and approved the spend. Store Terraform state remotely with encryption and locking before team/production use; never commit state or credentials.

## Critical playback security boundary

S3 is private, but CloudFront paths are publicly requestable unless signed URLs/cookies or an edge authorization layer is added. Do not upload paid SVOD assets and expose this hostname to customers until short-lived signed delivery is implemented and tested. The existing media service HMAC URLs do not automatically authorize CloudFront objects.

## Production work still required

1. Server-issued CloudFront signed cookies/URLs after checking user session, plan, device policy, territory, rights window and title entitlement.
2. Custom domain, ACM certificate in us-east-1, DNS and HTTPS.
3. Multi-bitrate HLS/DASH packaging, audio/subtitle preservation and DRM where contracts require it.
4. Connect ingestion to S3 multipart upload and publish manifests atomically.
5. Alarms, access logs, cost budgets, request metrics and retention policy.
6. Load-test from Brazil and tune cache policy/price class.
7. Honor each distributor contract, approved CDN hosts and territorial restrictions.

CloudFront, S3 storage, requests, transfer, logs and transcoding are billable. PriceClass_100 is a conservative starting point, not a price guarantee. Configure AWS Budgets before serving traffic.
