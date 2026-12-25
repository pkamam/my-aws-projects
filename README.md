# AWS Static Website Hosting using Terraform, CloudFront, S3 OAC and Jenkins CI/CD

## 1. Project Overview

This project demonstrates Infrastructure as Code (IaC) and CI/CD automation using Terraform, AWS and Jenkins.

A static web application named **Frozen Yogurt Shop** is hosted in a private Amazon S3 bucket and delivered securely over HTTPS using Amazon CloudFront.

CloudFront uses Origin Access Control (OAC) to access private S3 objects. The S3 bucket is not publicly accessible.

Terraform provisions and manages the AWS infrastructure, while Jenkins automates the Terraform workflow using build parameters.

The Jenkins pipeline supports two operations:

- `CREATE` – Provision or update the infrastructure.
- `DESTROY` – Remove Terraform-managed infrastructure after manual approval.

## 2. Architecture

```text
                  Internet Users
                        |
                        |
                  HTTPS Request
                        |
                        v
                +----------------+
                |  CloudFront    |
                |  Distribution  |
                +----------------+
                        |
                        |
                CloudFront Function
                URL Path Rewrite
                        |
                        v
                +----------------+
                | Origin Access  |
                | Control (OAC)  |
                | SigV4 Signing  |
                +----------------+
                        |
                        | Authenticated S3 request
                        v
                +----------------+
                |  Private S3    |
                |    Bucket      |
                +----------------+
                        |
                        v
                frozenyogurtshop/
                        |
                        v
                    index.html
```

### Request Flow

1. A user accesses the Frozen Yogurt Shop application using the CloudFront HTTPS URL.
2. CloudFront receives the request.
3. A CloudFront Function rewrites the application path to the S3 index object.
4. CloudFront signs the request using AWS Signature Version 4.
5. The S3 bucket policy verifies that the request comes from the authorised CloudFront distribution.
6. S3 returns the requested object to CloudFront.
7. CloudFront delivers the application to the user over HTTPS.

## 3. AWS Resources Created Using Terraform

| AWS Resource | Purpose |
|---|---|
| Amazon S3 Bucket | Stores the uploaded Frozen Yogurt Shop application |
| S3 Public Access Block | Prevents public access to the bucket |
| S3 Bucket Policy | Allows the authorised CloudFront distribution to read objects |
| CloudFront Origin Access Control | Provides secure access to private S3 objects |
| CloudFront Distribution | Delivers application content over HTTPS |
| CloudFront Function | Rewrites the application URL to the correct index file |

### S3 Bucket Details

**Bucket name:**

```text
pkamam-static-website-bucket-2026
```

**AWS Region:**

```text
us-east-1
```

**Application folder:**

```text
frozenyogurtshop/
    |
    |-- index.html
    |-- CSS files
    |-- JavaScript files
    |-- Images and other static assets
```

The application files are uploaded to S3 separately. Terraform manages the bucket and its access configuration but does not upload or overwrite application files.

The bucket remains private with all four S3 Block Public Access settings enabled.

## 4. CloudFront and Origin Access Control (OAC)

CloudFront OAC allows CloudFront to securely retrieve content from a private S3 bucket without enabling public bucket access.

OAC configuration:

- Origin type: S3
- Signing protocol: AWS Signature Version 4
- Signing behaviour: Always sign requests
- S3 access: Read-only (`s3:GetObject`)
- Access restriction: Only the configured CloudFront distribution

### S3 Bucket Policy

The bucket policy grants permission to the CloudFront service principal.

Access is restricted using the distribution's ARN through the `AWS:SourceArn` condition.

This ensures that the application objects cannot be accessed anonymously through the direct S3 URL.

## 5. CloudFront URL and Application Path

The CloudFront distribution domain is generated dynamically by Terraform.

The application is accessed using:

```text
https://<cloudfront-domain>/frozenyogurtshop
```

Example:

```text
https://dxxxxxxxxxxxxx.cloudfront.net/frozenyogurtshop
```

### CloudFront Function

The CloudFront Function rewrites the following application paths:

| Incoming URL path | Rewritten S3 object path |
|---|---
