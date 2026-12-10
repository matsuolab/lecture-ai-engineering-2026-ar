# تثبيت إصدارات Terraform والمزوّدين الذين يستخدمهم لإدارة موارد السحابة.
# تُسجَّل إصدارات المزوّدين المختارة في .terraform.lock.hcl وتُشارك عبر Git.
terraform {
  required_version = ">= 1.10.0, < 2.0.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.73"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.8"
    }
  }

  # تربط الحالة الإعداد بالموارد الفعلية وتُحفَظ
  # في حاوي S3 بحساب AWS الخاص بك. ولا تُحذف عند حذف Codespace.
  # حدّد الحاوي والقيم الأخرى في backend.hcl، ثم حمّله كما يلي:
  #   terraform init -backend-config=backend.hcl
  # ينشئ scripts/setup-state-bucket.sh ملف backend.hcl.
  # يستخدم use_lockfile = true ملف قفل على S3 لمنع العمليات المتزامنة.
  backend "s3" {}
}
