output "aws_account_id" {
  description = "معرّف حساب AWS للنشر (أخفه عند المشاركة حسب الحاجة)"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "منطقة النشر"
  value       = data.aws_region.current.region
}

output "cloudfront_url" {
  description = "عنوان التطبيق العام (CloudFront)"
  value       = "https://${aws_cloudfront_distribution.website.domain_name}"
}

output "api_gateway_url" {
  description = "عنوان مرحلة API Gateway"
  value       = "${aws_api_gateway_stage.prod.invoke_url}/"
}

output "chat_api_endpoint" {
  description = "عنوان API للدردشة الذي تستخدمه الواجهة"
  value       = local.chat_api_endpoint
}

output "model_id" {
  description = "معرّف نموذج Bedrock الذي تستدعيه Lambda"
  value       = var.model_id
}

output "chat_lambda_function_name" {
  description = "اسم دالة Lambda للدردشة لمراجعة السجلات والاختبار"
  value       = aws_lambda_function.chat.function_name
}

output "user_pool_id" {
  description = "معرّف مجموعة مستخدمي Cognito"
  value       = aws_cognito_user_pool.chatbot.id
}

output "user_pool_client_id" {
  description = "معرّف عميل مجموعة مستخدمي Cognito"
  value       = aws_cognito_user_pool_client.chatbot.id
}

output "website_bucket_name" {
  description = "اسم حاوي S3 لملفات الواجهة"
  value       = aws_s3_bucket.website.bucket
}

output "cloudfront_distribution_id" {
  description = "معرّف توزيع CloudFront لإبطال ذاكرة التخزين المؤقت وغيرها من العمليات"
  value       = aws_cloudfront_distribution.website.id
}
