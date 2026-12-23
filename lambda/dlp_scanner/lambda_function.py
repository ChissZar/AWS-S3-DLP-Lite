"""
AWS-S3-DLP-Lite - Ham AWS Lambda quet du lieu nhay cam (dlp-lite-scanner)
Sinh vien: Nguyen Phuoc Minh Triet (24110357)
Chuc nang:
  1. Nhan su kien S3 Object Created tu EventBridge (dlp-lite-s3-upload-rule).
  2. Doc noi dung file van ban va quet PII bang Regex + Luhn checksum.
  3. Gan S3 Object Tag (Sensitivity, ScanStatus).
  4. Kiem tra trang thai public cua bucket (Policy, ACL, Block Public Access).
  5. Luu bao cao da che ky tu vao DynamoDB (DLPScanReports).
  6. Gui canh bao Email qua SNS (dlp-lite-alerts) khi bucket public chua PII hoac muc HIGH.
"""

import json
import os
import re
import urllib.parse
import uuid
from datetime import datetime, timezone

try:
    import boto3
    from botocore.exceptions import ClientError
except ImportError:
    boto3 = None

    class ClientError(Exception):
        def __init__(self, error_response, operation_name=""):
            super().__init__(str(error_response))
            self.response = error_response

# Cau hinh tu bien moi truong
DDB_TABLE = os.environ.get("DDB_TABLE", "DLPScanReports")
SNS_TOPIC_ARN = os.environ.get("SNS_TOPIC_ARN", "")
MAX_FILE_SIZE_BYTES = int(os.environ.get("MAX_FILE_SIZE_BYTES", str(5 * 1024 * 1024)))
SUPPORTED_EXTENSIONS = (".txt", ".csv", ".json", ".log", ".md", ".xml")

# Bieu thuc chinh quy cho 4 loai du lieu ca nhan (PII)
CARD_CANDIDATE_RE = re.compile(r"(?<!\d)(?:\d[ -]?){13,19}(?!\d)")
CCCD_RE = re.compile(r"(?<!\d)0\d{11}(?!\d)")
PHONE_RE = re.compile(r"(?<!\d)(?:\+84[ .-]*|0)(?:3|5|7|8|9)(?:[ .-]*\d){8}(?!\d)")
EMAIL_RE = re.compile(r"\b[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}\b")

PUBLIC_ACL_URIS = (
    "http://acs.amazonaws.com/groups/global/AllUsers",
    "http://acs.amazonaws.com/groups/global/AuthenticatedUsers",
)


def is_valid_luhn(number_str):
    """Kiem tra chuoi so the thanh toan bang thuat toan Luhn (Mod-10)."""
    digits = [int(ch) for ch in number_str if ch.isdigit()]
    if len(digits) < 13 or len(digits) > 19:
        return False

    total = 0
    for idx, digit in enumerate(reversed(digits)):
        if idx % 2 == 1:
            digit *= 2
            if digit > 9:
                digit -= 9
        total += digit
    return total % 10 == 0


def mask_value(kind, raw):
    """Che bot ky tu truoc khi ghi DynamoDB hoac gui SNS (khong luu raw PII)."""
    if kind == "CARD":
        digits = re.sub(r"\D", "", raw)
        return f"{digits[:4]}-****-****-{digits[-4:]}"
    if kind == "CCCD":
        return f"{raw[:3]}******{raw[-3:]}"
    if kind == "PHONE":
        digits = re.sub(r"\D", "", raw)
        return f"{digits[:3]}****{digits[-3:]}"
    if kind == "EMAIL":
        local, domain = raw.split("@", 1)
        prefix = local[:2] if len(local) >= 2 else local[:1]
        return f"{prefix}***@{domain}"
    return "***"


def scan_text(content):
    """Quet noi dung van ban va tra ve muc nhay cam, so luong, loai PII va mau da che."""
    findings = []
    card_spans = []

    # Quet so the thanh toan va loc qua Luhn checksum
    for match in CARD_CANDIDATE_RE.finditer(content):
        raw = match.group(0).strip()
        digits = re.sub(r"\D", "", raw)
        if 13 <= len(digits) <= 19 and is_valid_luhn(digits):
            findings.append(("CARD", mask_value("CARD", raw)))
            card_spans.append((match.start(), match.end()))

    def overlaps_card(start, end):
        return any(not (end <= cs or start >= ce) for cs, ce in card_spans)

    # Quet CCCD 12 chu so (bat dau bang 0)
    for match in CCCD_RE.finditer(content):
        if not overlaps_card(match.start(), match.end()):
            findings.append(("CCCD", mask_value("CCCD", match.group(0))))

    # Quet so dien thoai di dong Viet Nam
    for match in PHONE_RE.finditer(content):
        if not overlaps_card(match.start(), match.end()):
            raw = match.group(0).strip()
            digits = re.sub(r"\D", "", raw)
            if (digits.startswith("0") and len(digits) == 10) or (
                digits.startswith("84") and len(digits) == 11
            ):
                findings.append(("PHONE", mask_value("PHONE", raw)))

    # Quet dia chi Email
    for match in EMAIL_RE.finditer(content):
        findings.append(("EMAIL", mask_value("EMAIL", match.group(0))))

    finding_types = sorted({kind for kind, _ in findings})
    masked_samples = [f"{kind}:{masked}" for kind, masked in findings][:20]

    # Phan loai muc do nhay cam theo quy tac thiet ke
    if "CARD" in finding_types or "CCCD" in finding_types:
        sensitivity = "HIGH"
    elif "PHONE" in finding_types:
        sensitivity = "MEDIUM"
    elif "EMAIL" in finding_types:
        sensitivity = "LOW"
    else:
        sensitivity = "NONE"

    return {
        "sensitivity": sensitivity,
        "findingCount": len(findings),
        "findingTypes": finding_types,
        "maskedSamples": masked_samples,
    }


def check_bucket_public(s3_client, bucket_name):
    """Kiem tra bucket S3 co dang cong khai (Policy / ACL / Block Public Access) hay khong."""
    reasons = []

    # Kiem tra Bucket Policy Status (API chuan cua S3)
    try:
        resp = s3_client.get_bucket_policy_status(Bucket=bucket_name)
        if resp.get("PolicyStatus", {}).get("IsPublic", False):
            reasons.append("BucketPolicyPublic")
    except ClientError as err:
        if err.response.get("Error", {}).get("Code") != "NoSuchBucketPolicy":
            print(f"[WARN] Khong doc duoc BucketPolicyStatus: {err}")

    # Kiem tra Bucket ACL
    try:
        acl = s3_client.get_bucket_acl(Bucket=bucket_name)
        for grant in acl.get("Grants", []):
            uri = grant.get("Grantee", {}).get("URI", "")
            if uri in PUBLIC_ACL_URIS:
                reasons.append("BucketACLPublic")
                break
    except ClientError as err:
        print(f"[WARN] Khong doc duoc BucketACL: {err}")

    # Kiem tra Block Public Access
    try:
        pab = s3_client.get_public_access_block(Bucket=bucket_name)
        cfg = pab.get("PublicAccessBlockConfiguration", {})
        all_blocked = all(
            cfg.get(flag, False)
            for flag in (
                "BlockPublicAcls",
                "IgnorePublicAcls",
                "BlockPublicPolicy",
                "RestrictPublicBuckets",
            )
        )
        if not all_blocked:
            reasons.append("BlockPublicAccessDisabled")
    except ClientError as err:
        if err.response.get("Error", {}).get("Code") == "NoSuchPublicAccessBlockConfiguration":
            reasons.append("NoPublicAccessBlock")
        else:
            print(f"[WARN] Khong doc duoc PublicAccessBlock: {err}")

    is_public = len(reasons) > 0
    return is_public, reasons


def extract_s3_event(event):
    """Boc tach ten bucket va object key tu su kien EventBridge (hoac S3 truc tiep)."""
    if "detail" in event and "bucket" in event["detail"]:
        bucket = event["detail"]["bucket"]["name"]
        # EventBridge truyen nguyen goc ten file (khong URL-encode dau '+' hay khoang trang)
        key = event["detail"]["object"]["key"]
        size = event["detail"]["object"].get("size")
        return bucket, key, size

    if "Records" in event and event["Records"]:
        s3_info = event["Records"][0]["s3"]
        bucket = s3_info["bucket"]["name"]
        key = urllib.parse.unquote_plus(s3_info["object"]["key"])
        size = s3_info["object"].get("size")
        return bucket, key, size

    raise ValueError("Khong nhan dien duoc dinh dang su kien S3 trong event.")


def apply_object_tags(s3_client, bucket_name, object_key, sensitivity, scan_status):
    """Gan S3 Object Tags (Sensitivity va ScanStatus) len doi tuong vua quet."""
    s3_client.put_object_tagging(
        Bucket=bucket_name,
        Key=object_key,
        Tagging={
            "TagSet": [
                {"Key": "Sensitivity", "Value": sensitivity},
                {"Key": "ScanStatus", "Value": scan_status},
            ]
        },
    )


def send_sns_alert(sns_client, topic_arn, report, public_reasons):
    """Gui email canh bao qua Amazon SNS."""
    is_critical = report["isBucketPublic"] and report["sensitivity"] != "NONE"
    level = "CRITICAL" if is_critical else "HIGH"

    if is_critical:
        subject = f"[CRITICAL][DLP-Lite] Public S3 bucket chua du lieu nhay cam ({report['sensitivity']})"
    else:
        subject = f"[HIGH][DLP-Lite] Phat hien du lieu nhay cam muc HIGH tren S3"

    lines = [
        f"CANH BAO {level} - HE THONG AWS-S3-DLP-LITE",
        "=" * 56,
        f"Thoi gian (UTC)  : {report['scannedAt']}",
        f"Ma luot quet     : {report['scanId']}",
        f"S3 Bucket        : {report['bucketName']}",
        f"Object Key       : {report['objectKey']}",
        f"Muc do nhay cam  : {report['sensitivity']}",
        f"So muc PII       : {report['findingCount']}",
        f"Loai PII         : {', '.join(report['findingTypes'])}",
        f"Mau da che ky tu : {', '.join(report['maskedSamples'])}",
        f"Bucket Public    : {report['isBucketPublic']} ({', '.join(public_reasons) if public_reasons else 'Private'})",
    ]
    if is_critical:
        lines.append("")
        lines.append("KHUYEN NGHI KHAN CAP: Bat lai Block All Public Access va go bo Bucket Policy/ACL public ngay lap tuc!")

    sns_client.publish(
        TopicArn=topic_arn,
        Subject=subject[:100],
        Message="\n".join(lines),
    )


def lambda_handler(event, context, s3_client=None, ddb_resource=None, sns_client=None):
    """Ham xu ly chinh cua AWS Lambda dlp-lite-scanner."""
    s3_client = s3_client or boto3.client("s3")
    ddb_resource = ddb_resource or boto3.resource("dynamodb")
    sns_client = sns_client or boto3.client("sns")

    bucket_name, object_key, file_size = extract_s3_event(event)
    scanned_at = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    scan_id = str(uuid.uuid4())

    print(f"[INFO] Bat dau quet s3://{bucket_name}/{object_key} (scanId={scan_id})")

    # Bo qua thu muc rong hoac dinh dang khong phai van ban
    if object_key.endswith("/") or not object_key.lower().endswith(SUPPORTED_EXTENSIONS):
        apply_object_tags(s3_client, bucket_name, object_key, "NONE", "SKIPPED")
        print(f"[SKIP] Bo qua file khong ho tro dinh dang: {object_key}")
        return {"scanId": scan_id, "status": "SKIPPED", "objectKey": object_key}

    # Kiem tra dung luong file truoc khi doc
    if file_size is None:
        head = s3_client.head_object(Bucket=bucket_name, Key=object_key)
        file_size = head.get("ContentLength", 0)

    if file_size > MAX_FILE_SIZE_BYTES:
        apply_object_tags(s3_client, bucket_name, object_key, "NONE", "SKIPPED")
        print(f"[SKIP] File vuot gioi han dung luong ({file_size} bytes): {object_key}")
        return {"scanId": scan_id, "status": "SKIPPED", "objectKey": object_key}

    # Tai noi dung file va quet PII
    try:
        obj = s3_client.get_object(Bucket=bucket_name, Key=object_key)
        raw_bytes = obj["Body"].read()
        content = raw_bytes.decode("utf-8", errors="ignore")
    except Exception as err:
        apply_object_tags(s3_client, bucket_name, object_key, "NONE", "ERROR")
        print(f"[ERROR] Loi doc file S3: {err}")
        raise

    scan_result = scan_text(content)
    is_public, public_reasons = check_bucket_public(s3_client, bucket_name)

    # Gan Object Tag len S3
    apply_object_tags(s3_client, bucket_name, object_key, scan_result["sensitivity"], "SCANNED")

    # Quyet dinh gui canh bao SNS
    should_alert = (
        bool(SNS_TOPIC_ARN)
        and (
            (is_public and scan_result["sensitivity"] != "NONE")
            or scan_result["sensitivity"] == "HIGH"
        )
    )

    report = {
        "scanId": scan_id,
        "bucketName": bucket_name,
        "objectKey": object_key,
        "sensitivity": scan_result["sensitivity"],
        "findingCount": scan_result["findingCount"],
        "findingTypes": scan_result["findingTypes"],
        "maskedSamples": scan_result["maskedSamples"],
        "isBucketPublic": is_public,
        "alertSent": should_alert,
        "scannedAt": scanned_at,
    }

    # Gui SNS neu can
    if should_alert:
        send_sns_alert(sns_client, SNS_TOPIC_ARN, report, public_reasons)
        print(f"[ALERT] Da gui canh bao SNS cho {object_key} (public={is_public}, sensitivity={report['sensitivity']})")

    # Luu bao cao vao DynamoDB
    table = ddb_resource.Table(DDB_TABLE)
    table.put_item(Item=report)
    print(f"[DONE] Hoan tat quet {object_key}: sensitivity={report['sensitivity']}, findings={report['findingCount']}")

    return report
