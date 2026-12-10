#!/usr/bin/env bash
# ------------------------------------------------------------
# إنشاء حاوي S3 لحالة Terraform وكتابة terraform/backend.hcl.
#
# الاستخدام (نفّذ من جذر المستودع):
#   ./scripts/setup-state-bucket.sh
#
# - أعد استخدام الحاوي إن وُجد، وتحقق من إعداداته واكتب backend.hcl.
#   شغّل البرنامج مجددًا عند استئناف العمل في Codespace جديد.
# - استخدم متغير البيئة AWS_REGION. القيمة الافتراضية us-east-1.
# ------------------------------------------------------------
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="${SCRIPT_DIR}/../terraform"

REGION="${AWS_REGION:-us-east-1}"
STATE_KEY="simplechat/terraform.tfstate"

ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
CALLER_ARN="$(aws sts get-caller-identity --query Arn --output text)"
BUCKET="${STATE_BUCKET:-simplechat-tfstate-${ACCOUNT_ID}-${REGION}}"

# إخفاء اسم جلسة SSO في نهاية ARN لأنه قد يتضمن عنوان بريد.
CALLER_ROLE="${CALLER_ARN}"
if [[ "${CALLER_ARN}" == *":assumed-role/"*/* ]]; then
  CALLER_ROLE="${CALLER_ARN%/*}/(اسم الجلسة مخفي)"
fi

echo "حساب AWS : ${ACCOUNT_ID}"
echo "دور التنفيذ     : ${CALLER_ROLE}"
echo "المنطقة     : ${REGION}"
echo "حاوي الحالة : ${BUCKET}"
echo

if aws s3api head-bucket --bucket "${BUCKET}" --expected-bucket-owner "${ACCOUNT_ID}" >/dev/null 2>&1; then
  echo "الحاوي موجود بالفعل. جارٍ فحص إعداداته."
else
  echo "جارٍ إنشاء الحاوي."
  if [ "${REGION}" = "us-east-1" ]; then
    aws s3api create-bucket --bucket "${BUCKET}" --region "${REGION}" >/dev/null
  else
    aws s3api create-bucket --bucket "${BUCKET}" --region "${REGION}" \
      --create-bucket-configuration "LocationConstraint=${REGION}" >/dev/null
  fi
  aws s3api wait bucket-exists --bucket "${BUCKET}" --expected-bucket-owner "${ACCOUNT_ID}"
fi

# حظر الوصول العام.
aws s3api put-public-access-block --bucket "${BUCKET}" \
  --public-access-block-configuration \
  "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

# تفعيل إدارة الإصدارات لاستعادة الحالة السابقة إذا تلفت بالخطأ.
aws s3api put-bucket-versioning --bucket "${BUCKET}" \
  --versioning-configuration Status=Enabled

# التشفير أثناء التخزين (SSE-S3)
aws s3api put-bucket-encryption --bucket "${BUCKET}" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"},"BucketKeyEnabled":true}]}'

# إلزام استخدام HTTPS.
aws s3api put-bucket-policy --bucket "${BUCKET}" --policy "$(cat <<EOF
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "DenyInsecureTransport",
      "Effect": "Deny",
      "Principal": "*",
      "Action": "s3:*",
      "Resource": ["arn:aws:s3:::${BUCKET}", "arn:aws:s3:::${BUCKET}/*"],
      "Condition": {"Bool": {"aws:SecureTransport": "false"}}
    }
  ]
}
EOF
)"

aws s3api put-bucket-tagging --bucket "${BUCKET}" \
  --tagging 'TagSet=[{Key=Project,Value=simplechat},{Key=Purpose,Value=terraform-state}]'

# كتابة إعدادات الواجهة الخلفية لـ Terraform.
cat > "${TF_DIR}/backend.hcl" <<EOF
bucket       = "${BUCKET}"
key          = "${STATE_KEY}"
region       = "${REGION}"
encrypt      = true
use_lockfile = true
EOF

echo
echo "تم إنشاء terraform/backend.hcl:"
cat "${TF_DIR}/backend.hcl"
echo
echo "نفّذ في مجلد terraform:"
echo "  terraform init -backend-config=backend.hcl"
