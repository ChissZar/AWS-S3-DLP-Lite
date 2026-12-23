"""
Unit test cuc bo cho ham Lambda dlp-lite-scanner (chay tren 4 file data/dummy/).
Chay bang lenh: python -m unittest discover -s tests -v
"""

import io
import os
import sys
import unittest
from pathlib import Path
from unittest.mock import MagicMock

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "lambda" / "dlp_scanner"))

import lambda_function as dlp


def make_eventbridge_event(bucket, key, size=500):
    return {
        "source": "aws.s3",
        "detail-type": "Object Created",
        "detail": {
            "bucket": {"name": bucket},
            "object": {"key": key, "size": size},
        },
    }


def make_mock_s3(file_text, is_public_policy=False, bpa_all_true=True):
    s3 = MagicMock()
    s3.get_object.return_value = {"Body": io.BytesIO(file_text.encode("utf-8"))}

    if is_public_policy:
        s3.get_bucket_policy_status.return_value = {"PolicyStatus": {"IsPublic": True}}
    else:
        s3.get_bucket_policy_status.side_effect = dlp.ClientError(
            {"Error": {"Code": "NoSuchBucketPolicy", "Message": "No policy"}},
            "GetBucketPolicyStatus",
        )

    s3.get_bucket_acl.return_value = {"Grants": []}
    s3.get_public_access_block.return_value = {
        "PublicAccessBlockConfiguration": {
            "BlockPublicAcls": bpa_all_true,
            "IgnorePublicAcls": bpa_all_true,
            "BlockPublicPolicy": bpa_all_true,
            "RestrictPublicBuckets": bpa_all_true,
        }
    }
    return s3


class TestDLPScanner(unittest.TestCase):
    def setUp(self):
        self.dummy_dir = REPO_ROOT / "data" / "dummy"

    def test_luhn_checksum(self):
        self.assertTrue(dlp.is_valid_luhn("4111-1111-1111-1111"))
        self.assertTrue(dlp.is_valid_luhn("5500 0000 0000 0004"))
        self.assertFalse(dlp.is_valid_luhn("4111-1111-1111-1112"))
        self.assertFalse(dlp.is_valid_luhn("5500-0000-0000-0001"))
        self.assertFalse(dlp.is_valid_luhn("1234 5678 9012 3456"))

    def test_masking_hides_raw_pii(self):
        self.assertEqual(dlp.mask_value("CARD", "4111-1111-1111-1111"), "4111-****-****-1111")
        self.assertEqual(dlp.mask_value("CCCD", "079204000123"), "079******123")
        self.assertEqual(dlp.mask_value("PHONE", "0912345678"), "091****678")
        self.assertEqual(dlp.mask_value("EMAIL", "nguyenvana@example.com"), "ng***@example.com")

    def test_dummy_clean_document(self):
        text = (self.dummy_dir / "clean_document.txt").read_text(encoding="utf-8")
        res = dlp.scan_text(text)
        self.assertEqual(res["sensitivity"], "NONE")
        self.assertEqual(res["findingCount"], 0)
        self.assertEqual(res["findingTypes"], [])

    def test_dummy_contact_csv(self):
        text = (self.dummy_dir / "sample_contact.csv").read_text(encoding="utf-8")
        res = dlp.scan_text(text)
        self.assertEqual(res["sensitivity"], "MEDIUM")
        self.assertEqual(res["findingTypes"], ["EMAIL", "PHONE"])
        self.assertEqual(res["findingCount"], 6)

    def test_dummy_customer_pii_json(self):
        text = (self.dummy_dir / "sample_customer_pii.json").read_text(encoding="utf-8")
        res = dlp.scan_text(text)
        self.assertEqual(res["sensitivity"], "HIGH")
        self.assertEqual(res["findingTypes"], ["CARD", "CCCD", "EMAIL", "PHONE"])
        self.assertEqual(res["findingCount"], 8)
        # Dam bao khong luu raw PII trong maskedSamples
        joined = " ".join(res["maskedSamples"])
        self.assertNotIn("079204000123", joined)
        self.assertNotIn("4111-1111-1111-1111", joined)

    def test_dummy_invalid_luhn_rejected(self):
        text = (self.dummy_dir / "sample_invalid_luhn.txt").read_text(encoding="utf-8")
        res = dlp.scan_text(text)
        self.assertEqual(res["sensitivity"], "NONE")
        self.assertEqual(res["findingCount"], 0)

    def test_handler_private_clean_no_sns(self):
        text = (self.dummy_dir / "clean_document.txt").read_text(encoding="utf-8")
        s3 = make_mock_s3(text, is_public_policy=False, bpa_all_true=True)
        ddb = MagicMock()
        sns = MagicMock()
        dlp.SNS_TOPIC_ARN = "arn:aws:sns:us-east-1:343409622108:dlp-lite-alerts"

        report = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", "uploads/clean_document.txt", len(text)),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )

        self.assertEqual(report["sensitivity"], "NONE")
        self.assertFalse(report["isBucketPublic"])
        self.assertFalse(report["alertSent"])
        s3.put_object_tagging.assert_called_once()
        ddb.Table.return_value.put_item.assert_called_once()
        sns.publish.assert_not_called()

    def test_handler_public_bucket_with_medium_pii_triggers_critical_sns(self):
        text = (self.dummy_dir / "sample_contact.csv").read_text(encoding="utf-8")
        s3 = make_mock_s3(text, is_public_policy=True, bpa_all_true=False)
        ddb = MagicMock()
        sns = MagicMock()
        dlp.SNS_TOPIC_ARN = "arn:aws:sns:us-east-1:343409622108:dlp-lite-alerts"

        report = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", "uploads/sample_contact.csv", len(text)),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )

        self.assertEqual(report["sensitivity"], "MEDIUM")
        self.assertTrue(report["isBucketPublic"])
        self.assertTrue(report["alertSent"])
        sns.publish.assert_called_once()
        subject = sns.publish.call_args.kwargs["Subject"]
        self.assertIn("[CRITICAL]", subject)

    def test_handler_unsupported_extension_skipped(self):
        s3 = MagicMock()
        ddb = MagicMock()
        sns = MagicMock()

        res = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", "uploads/photo.png", 1024),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )
        self.assertEqual(res["status"], "SKIPPED")
        s3.get_object.assert_not_called()
        sns.publish.assert_not_called()

    def test_handler_pdf_extension_skipped(self):
        s3 = MagicMock()
        ddb = MagicMock()
        sns = MagicMock()

        res = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", "edge-cases/sample_doc.pdf", 2048),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )
        self.assertEqual(res["status"], "SKIPPED")
        s3.get_object.assert_not_called()
        s3.put_object_tagging.assert_called_once()
        sns.publish.assert_not_called()

    def test_handler_empty_text_file(self):
        s3 = make_mock_s3("", is_public_policy=False, bpa_all_true=True)
        ddb = MagicMock()
        sns = MagicMock()
        dlp.SNS_TOPIC_ARN = "arn:aws:sns:us-east-1:343409622108:dlp-lite-alerts"

        report = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", "edge-cases/empty_file.txt", 0),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )
        self.assertEqual(report["sensitivity"], "NONE")
        self.assertEqual(report["findingCount"], 0)
        self.assertFalse(report["alertSent"])
        ddb.Table.return_value.put_item.assert_called_once()
        sns.publish.assert_not_called()

    def test_handler_email_only_low_sensitivity(self):
        text = "Lien he ho tro: support.demo@example.com"
        s3 = make_mock_s3(text, is_public_policy=False, bpa_all_true=True)
        ddb = MagicMock()
        sns = MagicMock()
        dlp.SNS_TOPIC_ARN = "arn:aws:sns:us-east-1:343409622108:dlp-lite-alerts"

        report = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", "edge-cases/email_only.txt", len(text)),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )
        self.assertEqual(report["sensitivity"], "LOW")
        self.assertEqual(report["findingTypes"], ["EMAIL"])
        self.assertEqual(report["findingCount"], 1)
        self.assertFalse(report["alertSent"])
        sns.publish.assert_not_called()

    def test_handler_special_chars_in_filename_eventbridge(self):
        special_key = "edge-cases/bao cao+2026 (test) #1.txt"
        text = "SDT lien he: 0912345678, email: demo@example.com"
        s3 = make_mock_s3(text, is_public_policy=False, bpa_all_true=True)
        ddb = MagicMock()
        sns = MagicMock()
        dlp.SNS_TOPIC_ARN = "arn:aws:sns:us-east-1:343409622108:dlp-lite-alerts"

        report = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", special_key, len(text)),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )
        # Xac nhan key giu nguyen dau '+' va khoang trang khi goi S3
        s3.get_object.assert_called_once_with(Bucket="s3-dlp-lite-24110357", Key=special_key)
        self.assertEqual(report["objectKey"], special_key)
        self.assertEqual(report["sensitivity"], "MEDIUM")
        self.assertEqual(report["findingCount"], 2)

    def test_handler_oversized_file_skipped(self):
        s3 = MagicMock()
        ddb = MagicMock()
        sns = MagicMock()

        res = dlp.lambda_handler(
            make_eventbridge_event("s3-dlp-lite-24110357", "edge-cases/huge.log", 10 * 1024 * 1024),
            None,
            s3_client=s3,
            ddb_resource=ddb,
            sns_client=sns,
        )
        self.assertEqual(res["status"], "SKIPPED")
        s3.get_object.assert_not_called()
        sns.publish.assert_not_called()


if __name__ == "__main__":
    unittest.main()
