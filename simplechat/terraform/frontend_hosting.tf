# ------------------------------------------------------------
# استضافة الواجهة: يخزّن S3 الملفات ويوزّعها CloudFront.
# ------------------------------------------------------------

# حاوي S3 لملفات الواجهة (HTML وJS وCSS)
resource "aws_s3_bucket" "website" {
  bucket_prefix = "${var.project_name}-web-"

  # في هذا التمرين، يحذف terraform destroy الحاوي ومحتوياته.
  force_destroy = true
}

# إبقاء الحاوي خاصًا وإتاحة القراءة عبر CloudFront فقط.
resource "aws_s3_bucket_public_access_block" "website" {
  bucket = aws_s3_bucket.website.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_cors_configuration" "website" {
  bucket = aws_s3_bucket.website.id

  cors_rule {
    allowed_headers = ["*"]
    allowed_methods = ["GET", "HEAD"]
    allowed_origins = ["*"]
    max_age_seconds = 3000
  }
}

# وصول موقّع من CloudFront إلى S3 ‏(Origin Access Control)
resource "aws_cloudfront_origin_access_control" "website" {
  name                              = "${var.project_name}-oac-${data.aws_caller_identity.current.account_id}"
  description                       = "OAC for ${var.project_name} website bucket"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# سياسة ذاكرة التخزين المؤقت من AWS للملفات الثابتة
data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

# استخدام سياسة ترويسات الأمان المُدارة من AWS.
# تفرض HTTPS ‏(HSTS) وتقيّد العرض داخل الإطارات (X-Frame-Options)، ضمن تدابير أخرى.
data "aws_cloudfront_response_headers_policy" "security_headers" {
  name = "Managed-SecurityHeadersPolicy"
}

resource "aws_cloudfront_distribution" "website" {
  comment             = "${var.project_name} frontend"
  enabled             = true
  is_ipv6_enabled     = true
  http_version        = "http2"
  default_root_object = "index.html"
  price_class         = "PriceClass_All"

  origin {
    origin_id                = "s3-website"
    domain_name              = aws_s3_bucket.website.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.website.id
  }

  default_cache_behavior {
    target_origin_id           = "s3-website"
    viewer_protocol_policy     = "redirect-to-https"
    allowed_methods            = ["GET", "HEAD", "OPTIONS"]
    cached_methods             = ["GET", "HEAD", "OPTIONS"]
    compress                   = true
    cache_policy_id            = data.aws_cloudfront_cache_policy.caching_optimized.id
    response_headers_policy_id = data.aws_cloudfront_response_headers_policy.security_headers.id
  }

  # لتطبيق الصفحة الواحدة، إرجاع index.html إذا لم يقابل المسار ملفًا.
  custom_error_response {
    error_code         = 403
    response_code      = 200
    response_page_path = "/index.html"
  }

  custom_error_response {
    error_code         = 404
    response_code      = 200
    response_page_path = "/index.html"
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# سياسة الحاوي التي تسمح بالقراءة من توزيع CloudFront هذا فقط
data "aws_iam_policy_document" "website_bucket" {
  statement {
    sid       = "AllowCloudFrontServicePrincipalReadOnly"
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.website.arn}/*"]

    principals {
      type        = "Service"
      identifiers = ["cloudfront.amazonaws.com"]
    }

    condition {
      test     = "StringEquals"
      variable = "AWS:SourceArn"
      values   = [aws_cloudfront_distribution.website.arn]
    }
  }
}

resource "aws_s3_bucket_policy" "website" {
  bucket = aws_s3_bucket.website.id
  policy = data.aws_iam_policy_document.website_bucket.json

  depends_on = [aws_s3_bucket_public_access_block.website]
}
