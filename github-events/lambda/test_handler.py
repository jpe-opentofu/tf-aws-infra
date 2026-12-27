import base64
import hmac
import json
import os
import sys
import unittest
from datetime import datetime, timezone
from unittest import mock

with mock.patch.dict(sys.modules, boto3=mock.Mock()):
    import handler


def delivery(name, body):
    return {
        "headers": {
            "X-GitHub-Event": name,
            "X-GitHub-Delivery": "abc-123",
            "X-Hub-Signature-256": "sha256=" + hmac.digest(b"test", body.encode(), "sha256").hex(),
        },
        "body": body,
    }


def payload(action, branch="topic", owner="test-org", repo="demo_1.js"):
    return json.dumps({
        "action": action,
        "repository": {
            "owner": {"login": owner},
            "name": repo,
            "id": 42,
            "default_branch": "trunk",
        },
        "check_suite": {"head_branch": branch},
    })


@mock.patch.dict(os.environ, QUEUE_URL="test-queue")
@mock.patch.object(handler, "_get_secret", return_value=b"test")
class HandlerTests(unittest.TestCase):
    def test_admission(self, _secret):
        for name, body, status in [
            ("ping", "{}", 200),
            ("push", "{}", 200),
            ("check_run", payload("completed"), 200),
            ("pull_request", payload("opened"), 202),
            ("pull_request", payload("unlabeled"), 202),
            ("pull_request_review", payload("submitted"), 202),
            ("pull_request_review", payload("dismissed"), 202),
            ("pull_request_review", '{"action":"edited"}', 200),
            ("check_suite", payload("completed"), 202),
            ("check_suite", payload("completed", "trunk"), 200),
            ("check_suite", payload("requested"), 200),
            ("pull_request", payload("opened", owner="bad_org"), 400),
            ("pull_request", payload("opened", repo="bad/name"), 400),
            ("pull_request", payload("opened", repo=".."), 400),
            ("pull_request", payload({"nested": "value"}), 400),
            ("pull_request", "not json", 400),
        ]:
            with self.subTest(name=name, body=body), mock.patch.object(handler, "_sqs") as sqs:
                result = handler.handler(delivery(name, body), None)
                self.assertEqual(result["statusCode"], status)
                if status == 202:
                    sqs.send_message.assert_called_once()
                else:
                    sqs.send_message.assert_not_called()

    def test_signature_and_size(self, _secret):
        limit = 1024 * 1024
        for body, signature, status in [
            ("invalid json", "", 401),
            ("invalid json", "sha256=" + "0" * 64, 401),
            ("x" * limit, None, 200),
            ("x" * (limit + 1), None, 413),
        ]:
            with self.subTest(size=len(body), signature=signature):
                event = delivery("ping" if signature is None else "pull_request", body)
                if signature is not None:
                    event["headers"]["X-Hub-Signature-256"] = signature
                self.assertEqual(handler.handler(event, None)["statusCode"], status)
        handler._sqs.send_message.assert_not_called()

    def test_queued_record(self, _secret):
        event = delivery("pull_request", payload("closed") + "\n")
        event["isBase64Encoded"] = True
        event["body"] = base64.b64encode(event["body"].encode()).decode()
        with mock.patch.object(handler, "_sqs") as sqs:
            handler.handler(event, None)
            sqs.send_message.assert_called_once()
            args = sqs.send_message.call_args.kwargs
        self.assertEqual(args["QueueUrl"], "test-queue")
        record = json.loads(args["MessageBody"])
        stamp = datetime.fromisoformat(record.pop("received_at"))
        self.assertEqual(stamp.tzinfo, timezone.utc)
        self.assertEqual(record, {
            "delivery_id": "abc-123",
            "event": "pull_request",
            "action": "closed",
            "owner": "test-org",
            "repository": "demo_1.js",
            "repository_id": 42,
        })
