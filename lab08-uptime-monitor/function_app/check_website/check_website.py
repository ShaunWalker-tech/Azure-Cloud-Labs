import azure.functions as func
from azure.data.tables import TableServiceClient
import requests
import datetime
import os
import logging


def main(mytimer: func.TimerRequest) -> None:
    target_url = os.environ["TARGET_URL"]
    storage_conn = os.environ["AzureWebJobsStorage"]
    check_time = datetime.datetime.utcnow()

    result_status = "PASS"
    error_detail = None
    response_ms = None

    try:
        response = requests.get(target_url, timeout=10)
        response_ms = response.elapsed.total_seconds() * 1000

        if response.status_code != 200:
            result_status = "FAIL"
            error_detail = f"HTTP {response.status_code}"
        elif response_ms > 5000:
            result_status = "SLOW"
            error_detail = f"Response time {response_ms:.0f}ms exceeded 5000ms"
        elif "error" in response.text.lower() and "404" in response.text:
            result_status = "FAIL"
            error_detail = "Page contains error indicators"

    except requests.exceptions.ConnectionError:
        result_status = "FAIL"
        error_detail = "Connection refused - server unreachable"
    except requests.exceptions.Timeout:
        result_status = "FAIL"
        error_detail = "Request timed out after 10 seconds"
    except Exception as e:
        result_status = "FAIL"
        error_detail = str(e)

    # PartitionKey is "uptime", not the URL: / and : are not allowed in keys.
    # create_table_if_not_exists lives on TableServiceClient, not TableClient.
    table_service = TableServiceClient.from_connection_string(storage_conn)
    table_service.create_table_if_not_exists("uptimechecks")
    table_client = table_service.get_table_client("uptimechecks")

    entity = {
        "PartitionKey": "uptime",
        "RowKey": check_time.strftime("%Y%m%d%H%M%S"),
        # FIXED: was "Timestamp", a system field Azure sets itself.
        "CheckTimeUtc": check_time.isoformat(),
        "Status": result_status,
        "ResponseMs": int(response_ms) if response_ms else 0,
        "ErrorDetail": error_detail or "",
        "TargetUrl": target_url,
    }

    try:
        table_client.upsert_entity(entity)
        # FIXED: int(response_ms or 0) instead of response_ms:.0f,
        # which crashed when the site was down and response_ms was None.
        logging.info(f"Check: {result_status} | {int(response_ms or 0)}ms | {target_url}")
    except Exception as e:
        logging.error(f"Failed to write result to table: {e}")

    if result_status != "PASS":
        logging.error(f"SITE DOWN: {target_url} | {result_status} | {error_detail}")