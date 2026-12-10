provider "aws" {
  region = var.aws_region

  # منع Terraform من نشر الموارد في حساب غير مقصود.
  # إذا حدد terraform.tfvars معرّف حساب AWS الخاص بك، يرفض Terraform
  # أمري plan وapply عند استخدام بيانات اعتماد من حساب آخر.
  allowed_account_ids = var.allowed_account_ids

  # الوسوم المطبقة على جميع الموارد التي ينشئها هذا المزوّد
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = "Dev"
      ManagedBy   = "Terraform"
    }
  }
}

# مصادر بيانات حساب ومنطقة النشر
data "aws_caller_identity" "current" {}
data "aws_region" "current" {}
