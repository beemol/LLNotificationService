import base64
import os
import uuid
import pytest


def create_vault(client):
    auth_key = base64.urlsafe_b64encode(
        os.urandom(32)
    ).decode("utf-8").rstrip("=")

    payload = {
        "id": str(uuid.uuid4()),
        "authKey": auth_key,
        "schemaVersion": 1
    }

    return client.post("/v1/vaults", json=payload)


@pytest.mark.rate_limit
def test_vault_creation_rate_limit(client):
    # The first five requests should succeed.
    for _ in range(5):
        response = create_vault(client)
        assert response.status_code == 201

    # The sixth request should be rejected.
    response = create_vault(client)

    assert response.status_code == 429
