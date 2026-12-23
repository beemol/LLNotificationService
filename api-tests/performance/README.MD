
# API Performance Tests

Performance tests for the LLNotificationService API, built with [k6](https://k6.io/).

The tests measure endpoint response times, request reliability, and API behavior under concurrent request load.

## Prerequisites

- LLNotificationService running locally
- [k6](https://grafana.com/docs/k6/latest/set-up/install-k6/)
- Python 3 (used below to generate test credentials)
- `curl`

## Test: Vault Metadata

`vault_meta.js` tests the authenticated endpoint:

```http
GET /v1/vaults/:vaultID/meta
```

Each iteration sends one request using a valid vault ID and authentication key.

The test verifies:

- HTTP 200 response
- `headVersion` is present and numeric
- `schemaVersion` is present and numeric
- Response latency remains within the configured threshold
- No HTTP request failures

### 1. Start the API

From the `LLNotificationService` project:

```bash
swift run LLNotificationService serve \
  --hostname 127.0.0.1 \
  --port 8080
```

Keep the server running in a separate terminal.

### 2. Create a test vault

Generate a unique vault ID and a 32-byte authentication key:

```bash
export VAULT_ID=$(python3 -c 'import uuid; print(uuid.uuid4())')

export VAULT_AUTH_KEY=$(python3 -c \
'import secrets,base64; print(base64.urlsafe_b64encode(secrets.token_bytes(32)).decode().rstrip("="))')
```

Create the vault:

```bash
curl -X POST http://127.0.0.1:8080/v1/vaults \
  -H "Content-Type: application/json" \
  -d "{\"id\":\"$VAULT_ID\",\"authKey\":\"$VAULT_AUTH_KEY\",\"schemaVersion\":1}"
```

A successful request should return HTTP `201`.

### 3. Run the performance test

From the repository root:

```bash
k6 run api-tests/performance/vault_meta.js
```

The test reads the following environment variables:

| Variable | Description |
|---|---|
| `API_BASE_URL` | API base URL; defaults to `http://127.0.0.1:8080` |
| `VAULT_ID` | ID of the test vault |
| `VAULT_AUTH_KEY` | Authentication key for the test vault |

Do not commit credentials or real authentication keys to the repository.

## Load profile

The test uses the `ramping-arrival-rate` executor.

| Stage | Duration | Target rate |
|---|---:|---:|
| Initial load | 10s | 5 iterations/s |
| Ramp up | 20s | 5 → 20 iterations/s |
| Ramp down | 10s | 20 → 0 iterations/s |

Each iteration generates one HTTP request.

Because the rate changes linearly between stages, the expected total is approximately 400 iterations over 40 seconds.

## Performance thresholds

| Metric | Threshold | Purpose |
|---|---|---|
| `http_req_duration` | p95 < 100ms | 95% of requests should complete within 100ms |
| `http_req_failed` | < 1% | Keep HTTP request failures below 1% |
| `checks` | > 99% | Ensure response validations succeed |

A failed threshold indicates that the test did not meet its performance or reliability criteria.

## Interpreting results

Important k6 metrics:

- **http_req_duration** — time spent completing HTTP requests.
- **p(95)** — 95th percentile response time.
- **http_req_failed** — proportion of failed HTTP requests.
- **iterations** — number of completed test iterations.
- **dropped_iterations** — scheduled iterations that k6 could not start.
- **vus** — virtual users actively executing iterations.
- **vus_max** — maximum virtual users available to the scenario.

A low response time alone does not prove that the system can sustain a target request rate. Check dropped iterations and actual throughput as well.

## Scope and limitations

This test measures the authenticated metadata read endpoint against a locally running API.

It does not measure:
- Database write throughput.
- Multi-instance or distributed deployment behavior.
- Network latency outside the local environment.
- Long-running soak-test behavior.

The results are intended as a repeatable baseline for tracking API performance as the service evolves.
