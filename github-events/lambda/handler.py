"""Verify GitHub deliveries and queue repository events."""

import base64
import hmac
import json
import os
import re
from datetime import datetime, timezone
from functools import cache

import boto3

_sqs = boto3.client("sqs")
_MAX_BODY_BYTES = 1024 * 1024


@cache
def _get_secret():
    response = boto3.client("ssm").get_parameter(
        Name=os.environ["HMAC_SECRET_PARAM"], WithDecryption=True
    )
    return response["Parameter"]["Value"].encode()


def handler(event, _context):
    headers = {k.lower(): v for k, v in (event.get("headers") or {}).items()}
    body = event.get("body") or ""
    raw = base64.b64decode(body) if event.get("isBase64Encoded") else body.encode()
    if len(raw) > _MAX_BODY_BYTES:
        return {"statusCode": 413, "body": "payload too large"}

    signature = headers.get("x-hub-signature-256", "")
    expected = "sha256=" + hmac.new(_get_secret(), raw, "sha256").hexdigest()
    if not signature.isascii() or not hmac.compare_digest(expected, signature):
        return {"statusCode": 401, "body": "invalid signature"}

    name = headers.get("x-github-event")
    if name == "ping":
        return {"statusCode": 200, "body": "pong"}
    if name not in ("pull_request", "pull_request_review", "check_suite"):
        return {"statusCode": 200, "body": "ignored"}

    try:
        payload = json.loads(raw)
        action = payload["action"]
        if name == "pull_request_review" and action not in ("submitted", "dismissed"):
            return {"statusCode": 200, "body": "ignored"}
        if name == "check_suite" and (
            action != "completed"
            or payload["check_suite"]["head_branch"] == payload["repository"]["default_branch"]
        ):
            return {"statusCode": 200, "body": "ignored"}

        repo = payload["repository"]
        owner = repo["owner"]["login"]
        repository = repo["name"]
        if (
            not re.fullmatch(r"[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*", owner)
            or not re.fullmatch(r"[A-Za-z0-9_.-]+", repository)
            or repository in (".", "..")
            or type(repo["id"]) is not int
            or not isinstance(action, str)
        ):
            return {"statusCode": 400, "body": "invalid payload"}

        record = {
            "delivery_id": headers["x-github-delivery"],
            "event": name,
            "action": action,
            "received_at": datetime.now(timezone.utc).isoformat(),
            "owner": owner,
            "repository": repository,
            "repository_id": repo["id"],
        }
    except (ValueError, KeyError, TypeError):
        return {"statusCode": 400, "body": "invalid payload"}

    _sqs.send_message(QueueUrl=os.environ["QUEUE_URL"], MessageBody=json.dumps(record))
    return {"statusCode": 202, "body": "queued"}
