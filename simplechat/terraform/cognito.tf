# ------------------------------------------------------------
# المصادقة: مجموعة مستخدمي Amazon Cognito
# ------------------------------------------------------------
resource "aws_cognito_user_pool" "chatbot" {
  name = "${var.project_name}-user-pool"

  # استخدام عناوين البريد لتسجيل الدخول.
  username_attributes      = ["email"]
  auto_verified_attributes = ["email"]

  # تعطيل التسجيل الذاتي.
  # إنشاء المستخدمين عبر aws_cognito_user للعناوين في allowed_emails فقط.
  admin_create_user_config {
    allow_admin_create_user_only = true

    # بريد الدعوة (تنتهي كلمة المرور المؤقتة بعد سبعة أيام افتراضيًا)
    invite_message_template {
      email_subject = "simplechat: temporary password"
      email_message = "Your username is {username} and temporary password is {####}"
      sms_message   = "Your username is {username} and temporary password is {####}"
    }
  }

  password_policy {
    minimum_length    = 8
    require_lowercase = true
    require_uppercase = true
    require_numbers   = true
    require_symbols   = false
  }

  # عند تغيير عنوان البريد المستخدم لتسجيل الدخول،
  # يبقى العنوان القديم نشطًا حتى تأكيد العنوان الجديد.
  user_attribute_update_settings {
    attributes_require_verification_before_update = ["email"]
  }

  account_recovery_setting {
    recovery_mechanism {
      name     = "verified_email"
      priority = 1
    }
  }

  verification_message_template {
    default_email_option = "CONFIRM_WITH_CODE"
    email_subject        = "Verify your new account"
    email_message        = "The verification code to your new account is {####}"
  }

  schema {
    name                = "email"
    attribute_data_type = "String"
    required            = true
    mutable             = true

    string_attribute_constraints {
      min_length = 0
      max_length = 2048
    }
  }
}

# المستخدمون المسموح لهم بتسجيل الدخول (allowed_emails في terraform.tfvars)
# يرسل Cognito للمستخدم الجديد دعوة تتضمن كلمة مرور مؤقتة.
# يحدد المستخدم كلمة مرور جديدة عند تسجيل الدخول لأول مرة.
# عدم تمرير كلمات المرور إلى Terraform لأنها ستُحفظ كنص صريح في الحالة.
resource "aws_cognito_user" "allowed" {
  count = length(var.allowed_emails)

  user_pool_id             = aws_cognito_user_pool.chatbot.id
  username                 = var.allowed_emails[count.index]
  desired_delivery_mediums = ["EMAIL"]

  attributes = {
    email          = var.allowed_emails[count.index]
    email_verified = true
  }
}

resource "aws_cognito_user_pool_client" "chatbot" {
  name         = "${var.project_name}-client"
  user_pool_id = aws_cognito_user_pool.chatbot.id

  generate_secret = false # عملاء المتصفح (SPA) لا يستخدمون سر عميل.

  # تسجّل الواجهة الدخول عبر Amplify وSRP.
  # إبقاء المصادقة المباشرة بكلمة المرور (USER_PASSWORD_AUTH) معطّلة.
  # لا تُستخدم واجهة Cognito المستضافة ولا OAuth.
  explicit_auth_flows = [
    "ALLOW_USER_SRP_AUTH",
    "ALLOW_REFRESH_TOKEN_AUTH",
  ]
  supported_identity_providers = ["COGNITO"]

  # عدم الكشف عن وجود المستخدم عند فشل تسجيل الدخول.
  # يمنع ذلك الأطراف الخارجية من معرفة عناوين البريد المسجلة.
  prevent_user_existence_errors = "ENABLED"

  # يتطلب Cognito السمة email. أبقها ضمن السمات القابلة للكتابة.
  # تحدد user_attribute_update_settings كيفية تعديل السمة.
  read_attributes  = ["email", "email_verified", "name", "phone_number"]
  write_attributes = ["email", "name", "phone_number"]
}
