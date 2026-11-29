#!/usr/bin/env python3

import argparse
import hashlib
import json
import statistics
import sys
import time

from datetime import datetime, timezone
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError


# ==========================================
# 1. Project Configuration
# ==========================================

ROOT_DIR = Path(__file__).resolve().parents[2]

REPORT_DIR = ROOT_DIR / "artifacts/integration"

BASELINE_DIR = ROOT_DIR / "artifacts/baseline"

SOURCE_FILES = ROOT_DIR / "onprem/files"

# [프로젝트별 수정]
PAGE_SIZE = 100
REQUEST_TIMEOUT = 20
PERFORMANCE_SAMPLES = 10

RESULTS = []


# ==========================================
# 2. HTTP Request
# ==========================================

def request(base_url, path, method="GET", payload=None):

    data = None

    headers = {
        "Accept": "application/json"
    }

    if payload is not None:

        data = json.dumps(payload).encode()

        headers["Content-Type"] = "application/json"

    req = Request(
        base_url.rstrip("/") + path,
        data=data,
        headers=headers,
        method=method
    )

    start = time.perf_counter()

    try:

        with urlopen(req, timeout=REQUEST_TIMEOUT) as response:

            status = response.status
            body = response.read()

    except HTTPError as exc:

        status = exc.code
        body = exc.read()

    elapsed = (time.perf_counter() - start) * 1000

    return status, body, elapsed


# ==========================================
# 3. JSON Request
# ==========================================

def get_json(base_url, path):

    status, body, _ = request(base_url, path)

    if status != 200:
        raise RuntimeError(
            f"{path}: unexpected HTTP {status}"
        )

    return json.loads(body)


# ==========================================
# 4. Test Result
# ==========================================

def check(name, condition, detail=""):

    result = {
        "test": name,
        "status": "PASS" if condition else "FAIL",
        "detail": detail
    }

    RESULTS.append(result)

    print(
        f"[{result['status']}] {name}: {detail}",
        flush=True
    )

    if not condition:
        raise RuntimeError(name)


# ==========================================
# 5. Order List Normalization
# ==========================================

def extract_orders(payload):

    # API가 배열을 직접 반환하는 경우
    if isinstance(payload, list):
        return payload

    # API가 JSON 객체 안에 배열을 반환하는 경우
    if isinstance(payload, dict):

        for key in ("orders", "items", "data"):

            if isinstance(payload.get(key), list):
                return payload[key]

    raise RuntimeError("Unexpected order API format")


def fetch_all_orders(base_url, expected_count):

    orders = []

    offset = 0

    while offset < expected_count:

        payload = get_json(
            base_url,
            f"/api/v1/orders?limit={PAGE_SIZE}&offset={offset}"
        )

        batch = extract_orders(payload)

        if not batch:
            raise RuntimeError("Unexpected empty order page")

        orders.extend(batch)

        offset += len(batch)

    # 누락 및 중복 검증
    ids = [order["id"] for order in orders]

    if len(orders) != expected_count:
        raise RuntimeError("Order count mismatch")

    if len(ids) != len(set(ids)):
        raise RuntimeError("Duplicate order IDs")

    # 반환 순서 차이가 비교 결과에 영향을 주지 않도록 정렬
    return sorted(orders, key=lambda order: order["id"])


# ==========================================
# 6. File Checksum
# ==========================================

def sha256(data):

    return hashlib.sha256(data).hexdigest()


# ==========================================
# 7. Performance Measurement
# ==========================================

def measure(base_url, path):

    samples = []

    # 초기 요청에 따른 영향을 줄이기 위한 Warm-up
    status, _, _ = request(base_url, path)

    if status != 200:
        raise RuntimeError("Warm-up request failed")

    for _ in range(PERFORMANCE_SAMPLES):

        status, _, elapsed = request(base_url, path)

        if status != 200:
            raise RuntimeError(
                f"Performance request failed: HTTP {status}"
            )

        samples.append(elapsed)

    return {
        "samples": len(samples),
        "min_ms": round(min(samples), 2),
        "median_ms": round(statistics.median(samples), 2),
        "mean_ms": round(statistics.mean(samples), 2),
        "max_ms": round(max(samples), 2)
    }


# ==========================================
# 8. Integration Test
# ==========================================

def run_tests(onprem_url, aws_url):

    # --------------------------------------
    # Application Environment
    # --------------------------------------

    source_root = get_json(onprem_url, "/")
    target_root = get_json(aws_url, "/")

    check(
        "Source environment",
        source_root.get("environment") == "onprem"
        and source_root.get("storage_backend") == "local"
    )

    check(
        "Target environment",
        target_root.get("environment") == "aws"
        and target_root.get("storage_backend") == "s3"
    )

    # --------------------------------------
    # Health and Readiness
    # --------------------------------------

    for name, url in (
        ("On-Premises", onprem_url),
        ("AWS", aws_url)
    ):

        for path in ("/health", "/ready"):

            status, _, _ = request(url, path)

            check(
                f"{name} {path}",
                status == 200,
                f"HTTP {status}"
            )

    # --------------------------------------
    # Database Statistics
    # --------------------------------------

    source_stats = get_json(
        onprem_url, "/api/v1/stats"
    )

    target_stats = get_json(
        aws_url, "/api/v1/stats"
    )

    check(
        "Database statistics",
        source_stats == target_stats,
        json.dumps(source_stats, sort_keys=True)
    )

    # API 응답에 stats 객체가 있는 경우도 지원
    counts = source_stats.get("stats", source_stats)

    expected_orders = int(counts["orders"])

    # --------------------------------------
    # All Order Records
    # --------------------------------------

    source_orders = fetch_all_orders(
        onprem_url, expected_orders
    )

    target_orders = fetch_all_orders(
        aws_url, expected_orders
    )

    check(
        "Complete order list",
        source_orders == target_orders,
        f"{expected_orders} orders compared"
    )

    # --------------------------------------
    # All Order Details
    # --------------------------------------

    for index, order in enumerate(source_orders, start=1):

        order_id = order["id"]

        path = f"/api/v1/orders/{order_id}"

        source_detail = get_json(onprem_url, path)

        target_detail = get_json(aws_url, path)

        if source_detail != target_detail:

            check(
                "Order detail integrity",
                False,
                f"Order ID {order_id} mismatch"
            )

        if index % 100 == 0:
            print(
                f"[INFO] Order details: "
                f"{index}/{expected_orders}",
                flush=True
            )

    check(
        "All order details",
        True,
        f"{expected_orders} records compared"
    )

    # --------------------------------------
    # Attachment Integrity
    # --------------------------------------

    # 현재 실습의 초기 데이터는 attachment ID와
    # invoice 파일 번호가 1:1로 대응한다.
    # 다른 프로젝트에서는 실제 ID/Object Key 매핑 사용.

    expected_files = int(
        (BASELINE_DIR / "source-file-count.txt")
        .read_text()
        .strip()
    )

    check(
        "Attachment count",
        int(counts["attachments"]) == expected_files,
        f"{expected_files} attachments"
    )

    for attachment_id in range(1, expected_files + 1):

        filename = f"invoice-{attachment_id}.txt"

        source_file = SOURCE_FILES / filename

        expected_hash = sha256(source_file.read_bytes())

        path = f"/api/v1/attachments/{attachment_id}"

        for name, url in (
            ("On-Premises", onprem_url),
            ("AWS", aws_url)
        ):

            status, body, _ = request(url, path)

            if status != 200:

                check(
                    "Attachment download",
                    False,
                    f"{name}: {filename}, HTTP {status}"
                )

            if sha256(body) != expected_hash:

                check(
                    "Attachment checksum",
                    False,
                    f"{name}: {filename}"
                )

        if attachment_id % 20 == 0:

            print(
                f"[INFO] Attachments: "
                f"{attachment_id}/{expected_files}",
                flush=True
            )

    check(
        "All attachment checksums",
        True,
        f"{expected_files} files verified with SHA-256"
    )

    # --------------------------------------
    # Read-Only Validation
    # --------------------------------------

    # 빈 JSON 객체를 사용하여 Read-Only가 잘못
    # 해제되어 있어도 정상 주문이 생성되지 않도록 함.

    for name, url in (
        ("On-Premises", onprem_url),
        ("AWS", aws_url)
    ):

        status, _, _ = request(
            url,
            "/api/v1/orders",
            method="POST",
            payload={}
        )

        check(
            f"{name} read-only",
            status == 503,
            f"HTTP {status}"
        )

    # --------------------------------------
    # Invalid Resource Handling
    # --------------------------------------

    for name, url in (
        ("On-Premises", onprem_url),
        ("AWS", aws_url)
    ):

        status, _, _ = request(
            url,
            "/api/v1/orders/999999999"
        )

        check(
            f"{name} missing order",
            status == 404,
            f"HTTP {status}"
        )

    # --------------------------------------
    # Performance Measurement
    # --------------------------------------

    performance = {}

    for path in (
        "/ready",
        "/api/v1/stats",
        "/api/v1/orders?limit=20",
        "/api/v1/attachments/1"
    ):

        performance[path] = {
            "onprem": measure(onprem_url, path),
            "aws": measure(aws_url, path)
        }

        print(
            f"[INFO] Performance {path}: "
            f"{json.dumps(performance[path])}",
            flush=True
        )

    check(
        "Performance measurement",
        True,
        "Response time samples collected"
    )

    return performance


# ==========================================
# 9. Main and Report
# ==========================================

def main():

    parser = argparse.ArgumentParser()

    parser.add_argument("--onprem-url", required=True)

    parser.add_argument("--aws-url", required=True)

    args = parser.parse_args()

    REPORT_DIR.mkdir(parents=True, exist_ok=True)

    report = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "status": "FAIL",
        "results": RESULTS,
        "performance": {}
    }

    exit_code = 1

    try:

        report["performance"] = run_tests(
            args.onprem_url,
            args.aws_url
        )

        report["status"] = "PASS"

        exit_code = 0

    except Exception as exc:

        report["error"] = str(exc)

        print(
            f"[ERROR] {type(exc).__name__}: {exc}",
            file=sys.stderr
        )

    finally:

        report_path = REPORT_DIR / "api-validation.json"

        report_path.write_text(
            json.dumps(
                report,
                indent=2,
                ensure_ascii=False
            ) + "\n"
        )

        print(f"[INFO] Report: {report_path}")

        print(
            f"[RESULT] INTEGRATION_TEST_{report['status']}"
        )

    return exit_code


if __name__ == "__main__":

    sys.exit(main())
