variable "aws_region" {
  description = "منطقة AWS للنشر"
  type        = string
  default     = "us-east-1"
}

variable "allowed_account_ids" {
  description = "معرّفات حسابات AWS المسموح بالنشر فيها. القيمة null تلغي القيد."
  type        = list(string)
  default     = null
}

variable "allowed_emails" {
  description = "عناوين البريد المسموح لها بتسجيل الدخول. العناوين الأخرى لا يمكنها التسجيل أو تسجيل الدخول."
  type        = list(string)

  validation {
    condition     = length(var.allowed_emails) > 0
    error_message = "أدخل عنوان بريد للدخول على الأقل في allowed_emails."
  }

  validation {
    condition     = alltrue([for e in var.allowed_emails : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", e))])
    error_message = "أدخل عنوان بريد صالحًا في allowed_emails (مثل name@example.ac.jp)."
  }

  validation {
    condition     = alltrue([for e in var.allowed_emails : !endswith(lower(e), "@example.com")])
    error_message = "استبدل عنوان المثال (@example.com) في allowed_emails بعنوانك."
  }

  validation {
    condition     = length(distinct([for e in var.allowed_emails : lower(e)])) == length(var.allowed_emails)
    error_message = "أزل عناوين البريد المكررة في allowed_emails."
  }
}

variable "project_name" {
  description = "اسم المشروع لبادئات أسماء الموارد ووسومها (أحرف ASCII صغيرة وأرقام وشرطات)"
  type        = string
  default     = "simplechat"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.project_name))
    error_message = "استخدم 3 إلى 20 من الأحرف الإنجليزية الصغيرة أو الأرقام أو الشرطات في project_name."
  }
}

variable "model_id" {
  description = "معرّف نموذج Bedrock الذي تستدعيه Lambda (معرّف ملف تعريف الاستدلال)"
  type        = string
  default     = "us.amazon.nova-lite-v1:0"
}

# آلية مؤقتة للمحاضرة 07. لا تستخدمها في المشروع النهائي.
# يُزال الدور المشترك بعد الموعد النهائي للواجب.
variable "shared_bedrock_role_arn" {
  description = "دور Bedrock المشترك الذي تستخدمه Lambda إذا لم يتوفر Bedrock في هذا الحساب (اتركه فارغًا لتعطيله)"
  type        = string
  default     = "arn:aws:iam::801829805030:role/simplechat-shared-bedrock"
}

variable "lambda_timeout_seconds" {
  description = "مهلة دالة Lambda للدردشة بالثواني"
  type        = number
  default     = 30
}

variable "log_retention_days" {
  description = "مدة الاحتفاظ بسجلات Lambda في CloudWatch Logs بالأيام"
  type        = number
  default     = 7
}
