import uuid
import pytest

@pytest.mark.functional
@pytest.mark.parametrize(
    "payload, expected_status",
    [
        (
            {
                "id": str(uuid.uuid4()),
                "authKey": "invalid",
                "schemaVersion": 1
            },
            400
        ),
        (
            {
                "id": str(uuid.uuid4()),
                "authKey": "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA",
                "schemaVersion": 999
            },
            422
        ),
    ]
)
def test_create_vault_validation(client, payload, expected_status):
    response = client.post(
        "/v1/vaults",
        json=payload
    )

    assert response.status_code == expected_status
