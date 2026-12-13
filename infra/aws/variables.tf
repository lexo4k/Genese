variable "aws_region" {
  type    = string
  default = "sa-east-1"
}

variable "environment" {
  type    = string
  default = "production"
}

variable "media_bucket_name" {
  type        = string
  description = "Globally unique S3 bucket name owned by TelaViva."
}

variable "cloudfront_price_class" {
  type    = string
  default = "PriceClass_100"
  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.cloudfront_price_class)
    error_message = "Choose a supported CloudFront price class."
  }
}
