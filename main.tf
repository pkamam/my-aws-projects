
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "us-east-1"
}

# --------------------------------------------------
# VARIABLES
# --------------------------------------------------

variable "bucket_name" {
  description = "Existing S3 bucket containing the website"
  type        = string
  default     = "pkamam-static-website-bucket-2026"
}

# --------------------------------------------------
# EXISTING S3 BUCKET
# Keep the existing Terraform resource address so
# Terraform manages the existing bucket.
# --------------------------------------------------

resource "aws_s3_bucket" "website_bucket" {
  bucket        = var.bucket_name
  force_destroy = false

  tags = {
    Name        = "static-website-bucket"
    Project     = "StaticWebsite"
    Environment = "Learning"
    ManagedBy   = "Terraform"
  }
}

# --------------------------------------------------
# S3 BLOCK PUBLIC ACCESS
# The bucket remains private.
# CloudFront accesses objects through OAC.
# --------------------------------------------------

resource "aws_s3_bucket_public_access_block" "block_public" {
  bucket = aws_s3_bucket.website_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# --------------------------------------------------
# CLOUDFRONT ORIGIN ACCESS CONTROL (OAC)
# CloudFront signs requests to S3 using SigV4.
# --------------------------------------------------

resource "aws_cloudfront_origin_access_control" "s3_oac" {
  name                              = "frozen-yogurt-s3-oac"
  description                       = "OAC for private Frozen Yogurt Shop S3 bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# --------------------------------------------------
# CLOUDFRONT FUNCTION
# Rewrite:
# /frozenyogurtshop
# /frozenyogurtshop/
# To:
# /frozenyogurtshop/index.html
# --------------------------------------------------

resource "aws_cloudfront_function" "website_rewrite" {
  name    = "frozen-yogurt-shop-url-rewrite"
  runtime = "cloudfront-js-2.0"
  comment = "Rewrite Frozen Yogurt Shop directory URL to index.html"
  publish = true

  code = <<-EOT
    function handler(event) {
        var request = event.request;

        if (
            request.uri === "/frozenyogurtshop" ||
            request.uri === "/frozenyogurtshop/"
        ) {
            request.uri = "/frozenyogurtshop/index.html";
        }

        return request;
    }
  EOT
}

# --------------------------------------------------
# CLOUDFRONT DISTRIBUTION
# S3 is the origin. No ALB or EC2 is required.
# --------------------------------------------------

resource "aws_cloudfront_distribution" "website_cdn" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = "CloudFront distribution for Frozen Yogurt Shop"
  price_class     = "PriceClass_100"

  default_root_object = "index.html"

  origin {
    domain_name              = aws_s3_bucket.website_bucket.bucket_regional_domain_name
    origin_id                = "frozen-yogurt-s3-origin"
    origin_access_control_id = aws_cloudfront_origin_access_control.s3_oac.id

    s3_origin_config {
      origin_access_identity = ""
    }
  }

  default_cache_behavior {
    target_origin_id       = "frozen-yogurt-s3-origin"
    viewer_protocol_policy = "redirect-to-https"

    allowed_methods = [
      "GET",
      "HEAD",
      "OPTIONS"
    ]

    cached_methods = [
      "GET",
      "HEAD"
    ]

    cache_policy_id = "658327ea-f89d-4fab-a63d-7e88639e58f6"

    compress = true

    function_association {
      event_type   = "viewer-request"
      function_arn = aws_cloudfront_function.website_rewrite.arn
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  depends_on = [
    aws_s3_bucket_public_access_block.block_public
  ]

  tags = {
    Name        = "frozen-yogurt-cloudfront"
    Project     = "StaticWebsite"
    Environment = "Learning"
    ManagedBy   = "Terraform"
  }
}

# --------------------------------------------------
# S3 BUCKET POLICY
# Allow ONLY this CloudFront distribution to read
# objects from the private S3 bucket.
# --------------------------------------------------

data "aws_iam_policy_document" "cloudfront_s3_access" {
  statement {
    sid    = "AllowCloudFrontServicePrincipalReadOnly"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    actions = [
      "s3:GetObject"
    ]

    resources = [
      "${aws_s3_bucket.website_bucket.arn}/*"
    ]

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"

      values = [
        aws_cloudfront_distribution.website_cdn.arn
      ]
    }
  }
}

resource "aws_s3_bucket_policy" "allow_cloudfront" {
  bucket = aws_s3_bucket.website_bucket.id
  policy = data.aws_iam_policy_document.cloudfront_s3_access.json
}

# --------------------------------------------------
# STATE MIGRATION
# Preserve the existing bucket policy state address.
# Avoid Terraform treating the old policy as a
# completely separate resource.
# --------------------------------------------------

moved {
  from = aws_s3_bucket_policy.allow_vpce_only
  to   = aws_s3_bucket_policy.allow_cloudfront
}

# --------------------------------------------------
# OUTPUTS
# --------------------------------------------------

output "s3_bucket_name" {
  description = "Existing private S3 bucket name"
  value       = aws_s3_bucket.website_bucket.bucket
}

output "cloudfront_domain_name" {
  description = "CloudFront distribution domain"
  value       = aws_cloudfront_distribution.website_cdn.domain_name
}

output "cloudfront_url" {
  description = "CloudFront HTTPS distribution URL"
  value       = "https://${aws_cloudfront_distribution.website_cdn.domain_name}"
}

output "cloudfront_application_url" {
  description = "Final Frozen Yogurt Shop application URL"
  value       = "https://${aws_cloudfront_distribution.website_cdn.domain_name}/frozenyogurtshop"
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID"
  value       = aws_cloudfront_distribution.website_cdn.id
}

output "s3_object_path" {
  description = "Application index file in S3"
  value       = "s3://${aws_s3_bucket.website_bucket.bucket}/frozenyogurtshop/index.html"
}

