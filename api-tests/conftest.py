
import os
import pytest
import httpx

BASE_URL = os.getenv(
    "API_BASE_URL",
    "http://127.0.0.1:8080"
)

@pytest.fixture
def client():
    with httpx.Client(
        base_url=BASE_URL,
        timeout=5.0
    ) as client:
        yield client
