import os
import json
import logging
import boto3
import requests

logger = logging.getLogger()
logger.setLevel(logging.INFO)

s3 = boto3.client("s3")
secrets = boto3.client("secretsmanager")

BUCKET = os.environ.get("BUCKET_NAME")
SPLUNK_SECRET_ARN = os.environ.get("SPLUNK_SECRET_ARN")
FALLBACK_SPLUNK_TOKEN = os.environ.get("SPLUNK_TOKEN")
SPLUNK_URL = os.environ.get("SPLUNK_URL")

def get_splunk_token():
    if SPLUNK_SECRET_ARN:
        try:
            resp = secrets.get_secret_value(SecretId=SPLUNK_SECRET_ARN)
            secret_str = resp.get("SecretString")
            if secret_str:
                try:
                    d = json.loads(secret_str)
                    return d.get("token") or d.get("splunk_token") or d.get("value")
                except Exception:
                    return secret_str
        except Exception as e:
            logger.exception("could not read secret from Secrets Manager: %s", e)
    return FALLBACK_SPLUNK_TOKEN

def upload_to_splunk(local_path, filename, splunk_url, token):
    url = f"{splunk_url.rstrip('/')}/services/data/lookup-table-files"
    headers = {"Authorization": f"Bearer {token}"}
    with open(local_path, "rb") as fh:
        files = {"file": (filename, fh)}
        resp = requests.post(url, headers=headers, files=files, verify=True, timeout=60)
        logger.info("splunk upload status: %s, body: %s", resp.status_code, resp.text)
        resp.raise_for_status()

def lambda_handler(event, context):
    logger.info("Event received: %s", event)
    token = get_splunk_token()
    if not token:
        raise Exception("No Splunk token available. Check Secrets Manager or SPLUNK_TOKEN env var.")
    if not SPLUNK_URL:
        raise Exception("No SPLUNK_URL env var configured")

    try:
        resp = s3.list_objects_v2(Bucket=BUCKET, Prefix="lookups/")
        for obj in resp.get("Contents", []):
            key = obj["Key"]
            filename = key.split("/")[-1]
            if not filename:
                continue
            tmp_path = f"/tmp/{filename}"
            s3.download_file(BUCKET, key, tmp_path)
            logger.info("Downloaded %s to %s", key, tmp_path)
            try:
                upload_to_splunk(tmp_path, filename, SPLUNK_URL, token)
            except Exception:
                logger.exception("Failed to upload to Splunk for %s", filename)
    except Exception:
        logger.exception("Error processing S3 objects")
    return {"status": "done"}
