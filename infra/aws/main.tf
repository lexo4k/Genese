terraform {
  required_version = ">= 1.6.0"
  required_providers { aws = { source = "hashicorp/aws", version = "~> 5.0" } }
}

provider "aws" { region = var.aws_region }

resource "aws_s3_bucket" "media" {
  bucket = var.media_bucket_name
  force_destroy = false
  tags = { Project = "TelaViva", Environment = var.environment, ManagedBy = "Terraform" }
}
resource "aws_s3_bucket_public_access_block" "media" {
  bucket = aws_s3_bucket.media.id
  block_public_acls = true
  block_public_policy = true
  ignore_public_acls = true
  restrict_public_buckets = true
}
resource "aws_s3_bucket_ownership_controls" "media" {
  bucket = aws_s3_bucket.media.id
  rule { object_ownership = "BucketOwnerEnforced" }
}
resource "aws_s3_bucket_server_side_encryption_configuration" "media" {
  bucket = aws_s3_bucket.media.id
  rule { apply_server_side_encryption_by_default { sse_algorithm = "AES256" } }
}
resource "aws_s3_bucket_versioning" "media" {
  bucket = aws_s3_bucket.media.id
  versioning_configuration { status = "Enabled" }
}
resource "aws_cloudfront_origin_access_control" "media" {
  name = "telaviva-media-oac"
  description = "Private origin access for TelaViva media"
  origin_access_control_origin_type = "s3"
  signing_behavior = "always"
  signing_protocol = "sigv4"
}
resource "aws_cloudfront_cache_policy" "hls" {
  name = "telaviva-hls-cache"
  min_ttl = 0
  default_ttl = 300
  max_ttl = 86400
  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip = true
    enable_accept_encoding_brotli = true
    cookies_config { cookie_behavior = "none" }
    headers_config { header_behavior = "none" }
    query_strings_config { query_string_behavior = "none" }
  }
}
resource "aws_cloudfront_distribution" "media" {
  enabled = true
  comment = "TelaViva private media CDN"
  price_class = var.cloudfront_price_class
  is_ipv6_enabled = true
  http_version = "http2and3"
  origin {
    domain_name = aws_s3_bucket.media.bucket_regional_domain_name
    origin_id = "telaviva-private-media"
    origin_access_control_id = aws_cloudfront_origin_access_control.media.id
  }
  default_cache_behavior {
    target_origin_id = "telaviva-private-media"
    viewer_protocol_policy = "https-only"
    allowed_methods = ["GET", "HEAD", "OPTIONS"]
    cached_methods = ["GET", "HEAD"]
    compress = true
    cache_policy_id = aws_cloudfront_cache_policy.hls.id
  }
  restrictions { geo_restriction { restriction_type = "none" } }
  viewer_certificate { cloudfront_default_certificate = true }
}
data "aws_iam_policy_document" "cdn_read" {
  statement {
    sid = "AllowCloudFrontReadOnly"
    actions = ["s3:GetObject"]
    resources = ["\u0024{aws_s3_bucket.media.arn}/*"]
    principals { type = "Service", identifiers = ["cloudfront.amazonaws.com"] }
    condition {
      test = "StringEquals"
      variable = "AWS:SourceArn"
      values = [ "\u0024{aws_cloudfront_distribution.media.arn}" ]
    }
  }
}
resource "aws_s3_bucket_policy" "media" {
  bucket = aws_s3_bucket.media.id
  policy = data.aws_iam_policy_document.cdn_read.json
}
resource "aws_s3_bucket_lifecycle_configuration" "media" {
  bucket = aws_s3_bucket.media.id
  rule {
    id = "abort-incomplete-multipart"
    status = "Enabled"
    filter {}
    abort_incomplete_multipart_upload { days_after_initiation = 3 }
  }
}
