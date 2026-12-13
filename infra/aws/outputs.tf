output "media_bucket_name" { value = aws_s3_bucket.media.bucket }
output "media_bucket_arn" { value = aws_s3_bucket.media.arn }
output "cdn_domain_name" { value = aws_cloudfront_distribution.media.domain_name }
output "cdn_distribution_id" { value = aws_cloudfront_distribution.media.id }
