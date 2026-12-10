# lambda/index.py
import json
import os
import boto3
import re  # استيراد وحدة التعبيرات النمطية.
from datetime import datetime, timedelta, timezone
from botocore.config import Config
from botocore.exceptions import ClientError


# استخراج المنطقة من سياق Lambda.
def extract_region_from_arn(arn):
    # صيغة ARN: arn:aws:lambda:region:account-id:function:function-name
    match = re.search('arn:aws:lambda:([^:]+):', arn)
    if match:
        return match.group(1)
    return "us-east-1"  # المنطقة الافتراضية

# تهيئة العميل العام قبل تشغيل المعالج.
bedrock_client = None
bedrock_region = None

# معرّف النموذج
MODEL_ID = os.environ.get("MODEL_ID", "us.amazon.nova-lite-v1:0")

# ------------------------------------------------------------
# الرجوع إلى الوصول المشترك إلى Bedrock
# آلية مؤقتة للمحاضرة 07. لا تستخدمها في المشروع النهائي.
# يُزال الدور المشترك بعد الموعد النهائي للواجب.
#
# إذا لم يتوفر Bedrock في حسابك (التحقق جارٍ أو حصة الرموز اليومية
# صفر)، فتولَّ الدور المشترك في حساب فريق الدورة
# واستدعِ Bedrock هناك. تتوفر نماذج Amazon Nova فقط.
# ------------------------------------------------------------
SHARED_BEDROCK_ROLE_ARN = os.environ.get("SHARED_BEDROCK_ROLE_ARN", "")
use_shared_bedrock = False   # بعد التحويل، تواصل مثيلة Lambda هذه استخدام الوصول المشترك.
shared_bedrock_client = None
shared_bedrock_expiration = None


def cannot_use_own_bedrock(error):
    # التحقق مما إذا كان الخطأ يدل على أن Bedrock غير متاح في هذا الحساب.
    if not isinstance(error, ClientError):
        return False
    code = error.response.get("Error", {}).get("Code", "")
    message = error.response.get("Error", {}).get("Message", "")
    return ((code == "AccessDeniedException" and "being verified" in message)
            or (code == "ThrottlingException" and "tokens per day" in message))


def get_shared_bedrock_client():
    # تولّي الدور المشترك وإنشاء عميل Bedrock ببيانات اعتماده المؤقتة.
    # تنتهي صلاحية بيانات الاعتماد بعد ساعة. جدّدها عندما يتبقى أقل من خمس دقائق.
    global shared_bedrock_client, shared_bedrock_expiration
    now = datetime.now(timezone.utc)
    if shared_bedrock_client is None or shared_bedrock_expiration - now < timedelta(minutes=5):
        sts = boto3.client('sts', region_name=bedrock_region)
        credentials = sts.assume_role(
            RoleArn=SHARED_BEDROCK_ROLE_ARN,
            RoleSessionName="simplechat-shared-bedrock"
        )["Credentials"]
        shared_bedrock_client = boto3.client(
            'bedrock-runtime',
            region_name=bedrock_region,
            aws_access_key_id=credentials["AccessKeyId"],
            aws_secret_access_key=credentials["SecretAccessKey"],
            aws_session_token=credentials["SessionToken"]
        )
        shared_bedrock_expiration = credentials["Expiration"]
    return shared_bedrock_client


def invoke_bedrock(**kwargs):
    # استدعاء Bedrock في حسابك أولًا. التحويل إلى الوصول المشترك عند عدم توفره فقط.
    global use_shared_bedrock
    if not use_shared_bedrock:
        try:
            return bedrock_client.invoke_model(**kwargs)
        except ClientError as error:
            if not SHARED_BEDROCK_ROLE_ARN or not cannot_use_own_bedrock(error):
                raise
            print("This account cannot use Bedrock yet:", error.response["Error"]["Code"])
            print("Switching to the shared Bedrock role (temporary, for lecture 7):", SHARED_BEDROCK_ROLE_ARN)
            use_shared_bedrock = True
    return get_shared_bedrock_client().invoke_model(**kwargs)

# تقييد حجم الطلب للتحكم في تكاليف Bedrock.
MAX_MESSAGE_CHARS = 4000     # عدد المحارف في الرسالة
MAX_HISTORY_MESSAGES = 20    # رسائل السجل المرسلة إلى النموذج، مع إسقاط الأقدم أولًا

# ترويسات استجابة HTTP للواجهة (CORS)
RESPONSE_HEADERS = {
    "Content-Type": "application/json",
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "Content-Type,X-Amz-Date,Authorization,X-Api-Key,X-Amz-Security-Token",
    "Access-Control-Allow-Methods": "OPTIONS,POST"
}


# استثناء للطلبات غير الصالحة (يعيد رمز HTTP 400).
class BadRequest(Exception):
    pass


def make_response(status_code, body):
    return {
        "statusCode": status_code,
        "headers": RESPONSE_HEADERS,
        "body": json.dumps(body)
    }


# التحقق من جسم الطلب واستخراج الرسالة وسجل المحادثة.
def parse_request(event):
    try:
        body = json.loads(event.get('body') or '')
    except json.JSONDecodeError:
        raise BadRequest("request body must be JSON")
    if not isinstance(body, dict):
        raise BadRequest("request body must be a JSON object")

    message = body.get('message')
    if not isinstance(message, str) or not message.strip():
        raise BadRequest("message must be a non-empty string")
    if len(message) > MAX_MESSAGE_CHARS:
        raise BadRequest(f"message must be at most {MAX_MESSAGE_CHARS} characters")

    conversation_history = body.get('conversationHistory', [])
    if not isinstance(conversation_history, list):
        raise BadRequest("conversationHistory must be a list")
    for msg in conversation_history:
        if (not isinstance(msg, dict)
                or msg.get("role") not in ("user", "assistant")
                or not isinstance(msg.get("content"), str)
                or len(msg["content"]) > MAX_MESSAGE_CHARS):
            raise BadRequest("conversationHistory has an invalid message")

    # الاحتفاظ بآخر MAX_HISTORY_MESSAGES رسالة فقط.
    # يجب أن تبدأ المحادثة برسالة من المستخدم، لذا احذف رسائل المساعد في بدايتها.
    history = conversation_history[-MAX_HISTORY_MESSAGES:]
    while history and history[0]["role"] != "user":
        history = history[1:]

    return message, history


def lambda_handler(event, context):
    try:
        # قراءة منطقة التنفيذ من السياق وتهيئة العميل.
        global bedrock_client, bedrock_region
        if bedrock_client is None:
            bedrock_region = extract_region_from_arn(context.invoked_function_arn)
            # إعادة المحاولة مرة واحدة على الأكثر لتفادي تأخير التحويل إلى الحساب المشترك.
            bedrock_client = boto3.client('bedrock-runtime', region_name=bedrock_region,
                                          config=Config(retries={"mode": "standard", "max_attempts": 2}))
            print(f"Initialized Bedrock client in region: {bedrock_region}")

        # قد يحتوي الحدث على رموز مصادقة في Authorization وعناوين بريد،
        # لذا تجنّب تسجيل الحدث بصيغته الخام.

        # تحليل جسم الطلب.
        message, conversation_history = parse_request(event)

        print("Processing message:", message)
        print("Using model:", MODEL_ID)

        # استخدام سجل المحادثة.
        messages = conversation_history.copy()

        # إلحاق رسالة المستخدم.
        messages.append({
            "role": "user",
            "content": message
        })

        # إنشاء حمولة الطلب لنموذج Nova Lite.
        # تضمين سجل المحادثة.
        bedrock_messages = []
        for msg in messages:
            if msg["role"] == "user":
                bedrock_messages.append({
                    "role": "user",
                    "content": [{"text": msg["content"]}]
                })
            elif msg["role"] == "assistant":
                bedrock_messages.append({
                    "role": "assistant",
                    "content": [{"text": msg["content"]}]
                })

        # حمولة طلب invoke_model
        request_payload = {
            "messages": bedrock_messages,
            "inferenceConfig": {
                "maxTokens": 512,
                "stopSequences": [],
                "temperature": 0.7,
                "topP": 0.9
            }
        }

        # استخدام ensure_ascii=False للإبقاء على Unicode مقروءًا دون تسلسلات إفلات.
        print("Calling Bedrock invoke_model API with payload:", json.dumps(request_payload, ensure_ascii=False))

        # استدعاء invoke_model عبر Bedrock المشترك إذا لم يتوفر في هذا الحساب.
        response = invoke_bedrock(
            modelId=MODEL_ID,
            body=json.dumps(request_payload),
            contentType="application/json"
        )

        # تحليل الاستجابة.
        response_body = json.loads(response['body'].read())
        print("Bedrock response:", json.dumps(response_body, default=str, ensure_ascii=False))

        # التحقق من الاستجابة.
        if not response_body.get('output') or not response_body['output'].get('message') or not response_body['output']['message'].get('content'):
            raise Exception("No response content from the model")

        # قراءة رد المساعد.
        assistant_response = response_body['output']['message']['content'][0]['text']

        # إلحاق رد المساعد بالسجل.
        messages.append({
            "role": "assistant",
            "content": assistant_response
        })

        # إرجاع استجابة نجاح.
        return make_response(200, {
            "success": True,
            "response": assistant_response,
            "conversationHistory": messages
        })

    except BadRequest as error:
        print("Bad request:", str(error))
        return make_response(400, {
            "success": False,
            "error": str(error)
        })

    except Exception as error:
        # حصر تفاصيل التشخيص في السجلات، بما فيها معرّفات ARN للأدوار.
        print("Error:", str(error))
        return make_response(500, {
            "success": False,
            "error": "Internal server error"
        })
