import os
import unittest

from unittest.mock import patch

# 테스트 환경에서는 AWS 및 실제 DB를 사용하지 않음
os.environ["APP_ENV"] = "test"
os.environ["STORAGE_BACKEND"] = "local"
os.environ["READ_ONLY"] = "true"

from app import app


class ApplicationTests(unittest.TestCase):

    def setUp(self):

        app.config["TESTING"] = True

        self.client = app.test_client()

    def test_health(self):

        response = self.client.get("/health")

        self.assertEqual(response.status_code, 200)

    def test_application_information(self):

        response = self.client.get("/")

        self.assertEqual(response.status_code, 200)

        data = response.get_json()

        self.assertEqual(
            data["storage_backend"],
            "local"
        )

    def test_read_only_write_rejected(self):

        with patch.dict(
            os.environ,
            {"READ_ONLY": "true"}
        ):

            response = self.client.post(
                "/api/v1/orders",
                json={
                    "customer_id": 1,
                    "product_id": 1,
                    "quantity": 1
                }
            )

        self.assertEqual(response.status_code, 503)

    def test_invalid_order(self):

        with patch.dict(
            os.environ,
            {"READ_ONLY": "false"}
        ):

            response = self.client.post(
                "/api/v1/orders",
                json={}
            )

        self.assertEqual(response.status_code, 400)

    def test_missing_route(self):

        response = self.client.get(
            "/nonexistent-test-route"
        )

        self.assertEqual(response.status_code, 404)


if __name__ == "__main__":
    unittest.main()
