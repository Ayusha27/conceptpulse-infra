import os
import json
import urllib.request
import urllib.error
from datetime import datetime, timezone
import boto3

s3 = boto3.client("s3")


def handler(event, context):
    target_ip = os.environ.get("TARGET_EC2_IP", "")
    bucket = os.environ.get("ARCHIVE_BUCKET", "")

    if not target_ip:
        return {"statusCode": 400, "body": "TARGET_EC2_IP not configured"}

    health_url = f"http://{target_ip}/api/health"
    state_url = f"http://{target_ip}/api/state"

    try:
        with urllib.request.urlopen(health_url, timeout=5) as resp:
            health_data = json.loads(resp.read().decode())

        with urllib.request.urlopen(state_url, timeout=5) as resp:
            state_data = json.loads(resp.read().decode())

        topic = state_data.get("topic", {})
        result = {
            "timestamp": datetime.now(timezone.utc).isoformat(),
            "status": "HEALTHY",
            "api_version": health_data.get("version"),
            "active_topic": topic.get("title"),
            "confusion_percent": topic.get("confusion_percent"),
            "alert_active": topic.get("alert"),
        }

        if bucket and topic.get("alert"):
            ts = datetime.now(timezone.utc).strftime("%Y%m%dT%H%M%SZ")
            s3.put_object(
                Bucket=bucket,
                Key=f"alerts/threshold-breach-{ts}.json",
                Body=json.dumps(result, indent=2),
                ContentType="application/json",
            )

        print(json.dumps(result))
        return {"statusCode": 200, "body": json.dumps(result)}

    except (urllib.error.URLError, TimeoutError) as exc:
        error_payload = {"status": "UNREACHABLE", "target": target_ip, "error": str(exc)}
        print(json.dumps(error_payload))
        return {"statusCode": 502, "body": json.dumps(error_payload)}