import base64
import os
import uuid


def test_create_vault(client):
    vault_id = str(uuid.uuid4())

    # Generate a random 32-byte authentication key.
    auth_key = base64.urlsafe_b64encode(
        os.urandom(32)
    ).decode("utf-8").rstrip("=")

    payload = {
        "id": vault_id,
        "authKey": auth_key,
        "schemaVersion": 1
    }

    response = client.post(
        "/v1/vaults",
        json=payload
    )

    assert response.status_code == 201

    body = response.json()

    assert body["headVersion"] == 0
    assert body["schemaVersion"] == 1
