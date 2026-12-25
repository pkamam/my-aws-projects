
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
  description = "Globally unique S3 bucket name"
  type        = string
  default     = "pkamam-static-website-bucket-2026"
}

variable "instance_type" {
  description = "EC2 instance type"
  type        = string
  default     = "t3.micro"
}

# --------------------------------------------------
# DATA SOURCES
# --------------------------------------------------

data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_ami" "amazon_linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }

  filter {
    name   = "architecture"
    values = ["x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

locals {
  availability_zones = slice(
    data.aws_availability_zones.available.names,
    0,
    2
  )

  common_tags = {
    Project     = "StaticWebsite"
    Environment = "Learning"
    ManagedBy   = "Terraform"
  }
}

# --------------------------------------------------
# VPC
# --------------------------------------------------

resource "aws_vpc" "main_vpc" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_support   = true
  enable_dns_hostnames = true

  tags = merge(local.common_tags, {
    Name = "static-site-vpc"
  })
}

# --------------------------------------------------
# PUBLIC SUBNETS
# --------------------------------------------------

resource "aws_subnet" "public_subnet_1" {
  vpc_id                  = aws_vpc.main_vpc.id
  cidr_block              = "10.0.1.0/24"
  availability_zone       = local.availability_zones[0]
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "static-site-public-subnet-1"
  })
}

resource "aws_subnet" "public_subnet_2" {
  vpc_id                  = aws_vpc.main_vpc.id
  cidr_block              = "10.0.2.0/24"
  availability_zone       = local.availability_zones[1]
  map_public_ip_on_launch = true

  tags = merge(local.common_tags, {
    Name = "static-site-public-subnet-2"
  })
}

# --------------------------------------------------
# INTERNET GATEWAY
# --------------------------------------------------

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main_vpc.id

  tags = merge(local.common_tags, {
    Name = "static-site-igw"
  })
}

# --------------------------------------------------
# ROUTE TABLE
# --------------------------------------------------

resource "aws_route_table" "public_rt" {
  vpc_id = aws_vpc.main_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = merge(local.common_tags, {
    Name = "static-site-public-rt"
  })
}

resource "aws_route_table_association" "public_rta_1" {
  subnet_id      = aws_subnet.public_subnet_1.id
  route_table_id = aws_route_table.public_rt.id
}

resource "aws_route_table_association" "public_rta_2" {
  subnet_id      = aws_subnet.public_subnet_2.id
  route_table_id = aws_route_table.public_rt.id
}

# --------------------------------------------------
# ALB SECURITY GROUP
# --------------------------------------------------

resource "aws_security_group" "alb_sg" {
  name        = "static-site-alb-sg"
  description = "Allow HTTP traffic to the ALB"
  vpc_id      = aws_vpc.main_vpc.id

  ingress {
    description = "HTTP from internet"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "static-site-alb-sg"
  })
}

# --------------------------------------------------
# EC2 SECURITY GROUP
# Only ALB can access EC2 on port 80
# --------------------------------------------------

resource "aws_security_group" "ec2_sg" {
  name        = "static-site-ec2-sg"
  description = "Allow HTTP traffic only from ALB"
  vpc_id      = aws_vpc.main_vpc.id

  ingress {
    description     = "HTTP from ALB"
    from_port       = 80
    to_port         = 80
    protocol        = "tcp"
    security_groups = [aws_security_group.alb_sg.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "static-site-ec2-sg"
  })
}

# --------------------------------------------------
# EC2 INSTANCE
# --------------------------------------------------

resource "aws_instance" "website_server" {
  ami                         = data.aws_ami.amazon_linux.id
  instance_type               = var.instance_type
  subnet_id                   = aws_subnet.public_subnet_1.id
  vpc_security_group_ids      = [aws_security_group.ec2_sg.id]
  associate_public_ip_address = true

  user_data = <<-EOF
    #!/bin/bash
    dnf update -y
    dnf install -y httpd

    systemctl enable httpd
    systemctl start httpd

    mkdir -p /var/www/html/frozenyogurtshop

    cat > /var/www/html/index.html <<'HTML'
    <!DOCTYPE html>
    <html>
    <head><title>My AWS Website</title></head>
    <body>
      <h1>Welcome to my AWS website!</h1>
      <p>Served by Amazon Linux EC2, Apache, ALB and CloudFront.</p>
    </body>
    </html>
    HTML

    cat > /var/www/html/frozenyogurtshop/index.html <<'HTML'
    <!DOCTYPE html>
    <html>
    <head>
      <title>Frozen Yogurt Shop</title>
      <style>
        body {
          font-family: Arial, sans-serif;
          text-align: center;
          background: #fff0f5;
          padding: 50px;
        }
        h1 { color: #d63384; }
      </style>
    </head>
    <body>
      <h1>Welcome to Frozen Yogurt Shop!</h1>
      <p>Delicious frozen yogurt served fresh.</p>
      <p>Hosted on AWS using Terraform.</p>
    </body>
    </html>
    HTML

    echo "healthy" > /var/www/html/health.html
  EOF

  tags = merge(local.common_tags, {
    Name = "static-site-web-server"
  })
}

# --------------------------------------------------
# APPLICATION LOAD BALANCER
# --------------------------------------------------

resource "aws_lb" "external_alb" {
  name               = "static-site-alb"
  internal           = false
  load_balancer_type = "application"

  security_groups = [
    aws_security_group.alb_sg.id
  ]

  subnets = [
    aws_subnet.public_subnet_1.id,
    aws_subnet.public_subnet_2.id
  ]

  tags = merge(local.common_tags, {
    Name = "static-site-alb"
  })
}

# --------------------------------------------------
# TARGET GROUP
# --------------------------------------------------

resource "aws_lb_target_group" "website_tg" {
  name        = "static-site-targets"
  port        = 80
  protocol    = "HTTP"
  vpc_id      = aws_vpc.main_vpc.id
  target_type = "instance"

  health_check {
    enabled             = true
    path                = "/health.html"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    healthy_threshold   = 2
    unhealthy_threshold = 3
  }

  tags = merge(local.common_tags, {
    Name = "static-site-target-group"
  })
}

resource "aws_lb_target_group_attachment" "website_attachment" {
  target_group_arn = aws_lb_target_group.website_tg.arn
  target_id        = aws_instance.website_server.id
  port             = 80
}

# --------------------------------------------------
# ALB LISTENER
# --------------------------------------------------

resource "aws_lb_listener" "http_listener" {
  load_balancer_arn = aws_lb.external_alb.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.website_tg.arn
  }
}

# --------------------------------------------------
# PRIVATE S3 BUCKET
# For storing website assets in a later step
# --------------------------------------------------

resource "aws_s3_bucket" "website_bucket" {
  bucket        = var.bucket_name
  force_destroy = false

  tags = merge(local.common_tags, {
    Name = "static-website-bucket"
  })
}

resource "aws_s3_bucket_public_access_block" "website_bucket_block" {
  bucket = aws_s3_bucket.website_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# --------------------------------------------------
# CLOUDFRONT DISTRIBUTION
# ALB is the CloudFront origin
# --------------------------------------------------

resource "aws_cloudfront_distribution" "website_cdn" {
  enabled         = true
  is_ipv6_enabled = true
  comment         = "CloudFront distribution for static website"
  price_class     = "PriceClass_100"

  origin {
    domain_name = aws_lb.external_alb.dns_name
    origin_id   = "alb-origin"

    custom_origin_config {
      http_port              = 80
      https_port             = 443
      origin_protocol_policy = "http-only"

      origin_ssl_protocols = ["TLSv1.2"]
    }
  }

  default_cache_behavior {
    target_origin_id = "alb-origin"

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

    forwarded_values {
      query_string = false

      cookies {
        forward = "none"
      }
    }

    compress = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }

  tags = local.common_tags
}

# --------------------------------------------------
# OUTPUTS
# --------------------------------------------------

output "alb_dns_name" {
  description = "Application Load Balancer DNS name"
  value       = aws_lb.external_alb.dns_name
}

output "alb_website_url" {
  description = "Direct ALB website URL"
  value       = "http://${aws_lb.external_alb.dns_name}"
}

output "cloudfront_url" {
  description = "CloudFront website URL"
  value       = "https://${aws_cloudfront_distribution.website_cdn.domain_name}"
}

output "instance_id" {
  description = "Website EC2 instance ID"
  value       = aws_instance.website_server.id
}

output "s3_bucket_name" {
  description = "Private S3 bucket name"
  value       = aws_s3_bucket.website_bucket.bucket
}

