# ------------------------------------------------------------
# رفع ملفات الواجهة.
#   شغّل npm run build في frontend/ أولًا لإنشاء frontend/build.
# ------------------------------------------------------------
locals {
  frontend_build_dir = "${path.module}/../frontend/build"
  index_html_path    = "${local.frontend_build_dir}/index.html"

  # سرد ملفات البناء باستثناء index.html وconfig.js، إذ يُعالجان بشكل منفصل.
  frontend_files = setsubtract(fileset(local.frontend_build_dir, "**"), ["index.html", "config.js"])

  # تحديد Content-Type من امتداد الملف.
  content_types = {
    html  = "text/html"
    js    = "application/javascript"
    css   = "text/css"
    json  = "application/json"
    map   = "application/json"
    txt   = "text/plain"
    ico   = "image/x-icon"
    png   = "image/png"
    jpg   = "image/jpeg"
    jpeg  = "image/jpeg"
    gif   = "image/gif"
    svg   = "image/svg+xml"
    webp  = "image/webp"
    woff  = "font/woff"
    woff2 = "font/woff2"
  }
}

# تخزين ملفات JS وCSS المبنية مؤقتًا كالمعتاد لأن أسماءها تتضمن بصمات.
resource "aws_s3_object" "frontend" {
  for_each = local.frontend_files

  bucket       = aws_s3_bucket.website.id
  key          = each.value
  source       = "${local.frontend_build_dir}/${each.value}"
  etag         = filemd5("${local.frontend_build_dir}/${each.value}")
  content_type = lookup(local.content_types, lower(element(split(".", each.value), length(split(".", each.value)) - 1)), "application/octet-stream")
}

# إدراج وسم script لتحميل config.js قبل رفع index.html.
resource "aws_s3_object" "index_html" {
  bucket        = aws_s3_bucket.website.id
  key           = "index.html"
  content_type  = "text/html"
  cache_control = "no-cache" # عرض الصفحة المحدَّثة فور إعادة النشر.

  content = fileexists(local.index_html_path) ? replace(
    file(local.index_html_path),
    "</head>",
    "<script src=\"/config.js\"></script></head>",
  ) : ""

  lifecycle {
    precondition {
      condition     = fileexists(local.index_html_path)
      error_message = "الملف frontend/build/index.html مفقود. ابنِ الواجهة قبل تشغيل Terraform."
    }
  }
}

# يمرّر config.js عنوان API ومعرّفات Cognito إلى الواجهة.
resource "aws_s3_object" "config_js" {
  bucket        = aws_s3_bucket.website.id
  key           = "config.js"
  content_type  = "application/javascript"
  cache_control = "no-cache"

  content = templatefile("${path.module}/templates/config.js.tftpl", {
    api_endpoint        = local.chat_api_endpoint
    user_pool_id        = aws_cognito_user_pool.chatbot.id
    user_pool_client_id = aws_cognito_user_pool_client.chatbot.id
    region              = data.aws_region.current.region
  })
}
