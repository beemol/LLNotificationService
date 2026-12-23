
import http from 'k6/http';
import { check } from 'k6';

const BASE_URL = __ENV.API_BASE_URL || 'http://127.0.0.1:8080';
const VAULT_ID = __ENV.VAULT_ID;
const AUTH_KEY = __ENV.VAULT_AUTH_KEY;

export const options = {
    scenarios: {
        vault_meta_load: {
            executor: 'ramping-arrival-rate',
            startRate: 5,
            timeUnit: '1s',
            preAllocatedVUs: 5,
            maxVUs: 20,
            stages: [
                { duration: '10s', target: 5 },
                { duration: '20s', target: 20 },
                { duration: '10s', target: 0 },
            ],
        },
    },

    thresholds: {
        dropped_iterations: ['count==0'],
        http_req_duration: ['p(95)<100'],
        http_req_failed: ['rate<0.01'],
        checks: ['rate>0.99'],
    },
};

export default function () {
    if (!VAULT_ID || !AUTH_KEY) {
        throw new Error('VAULT_ID and VAULT_AUTH_KEY must be provided');
    }

    const response = http.get(
        `${BASE_URL}/v1/vaults/${VAULT_ID}/meta`,
        {
            headers: {
                Authorization: `Bearer ${AUTH_KEY}`,
                Accept: 'application/json',
            },
            tags: {
                endpoint: 'vault_meta',
            },
        }
    );

    check(response, {
        'returns HTTP 200': (r) => r.status === 200,
        'returns headVersion': (r) =>
            typeof r.json('headVersion') === 'number',
        'returns schemaVersion': (r) =>
            typeof r.json('schemaVersion') === 'number',
    });
}
