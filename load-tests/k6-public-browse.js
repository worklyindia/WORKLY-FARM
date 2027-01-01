import http from 'k6/http';
import { check } from 'k6';
import { Rate, Trend } from 'k6/metrics';

const failures = new Rate('marketplace_read_failures');
const productsLatency = new Trend('products_latency', true);
const categoriesLatency = new Trend('categories_latency', true);

const baseUrl = (__ENV.BASE_URL || '').replace(/\/+$/, '');
const anonKey = __ENV.SUPABASE_ANON_KEY || '';

if (__ENV.TARGET_ENV !== 'staging') {
  throw new Error('Safety stop: set TARGET_ENV=staging. Do not run this load test against production.');
}
if (!baseUrl || !anonKey) {
  throw new Error('Set BASE_URL and SUPABASE_ANON_KEY for the isolated staging project.');
}

export const options = {
  scenarios: {
    product_browse: {
      executor: 'ramping-arrival-rate',
      startRate: 5,
      timeUnit: '1s',
      preAllocatedVUs: 30,
      maxVUs: 500,
      stages: [
        { target: 20, duration: '1m' },
        { target: 50, duration: '2m' },
        { target: 100, duration: '2m' },
        { target: 0, duration: '30s' },
      ],
      exec: 'browseProducts',
    },
    category_browse: {
      executor: 'constant-arrival-rate',
      rate: 5,
      timeUnit: '1s',
      duration: '5m30s',
      preAllocatedVUs: 5,
      maxVUs: 50,
      exec: 'browseCategories',
    },
  },
  thresholds: {
    marketplace_read_failures: ['rate<0.01'],
    products_latency: ['p(95)<500', 'p(99)<1000'],
    categories_latency: ['p(95)<500', 'p(99)<1000'],
  },
};

const headers = {
  apikey: anonKey,
  Authorization: 'Bearer ' + anonKey,
  Accept: 'application/json',
};

export function browseProducts() {
  const response = http.get(
    baseUrl + '/rest/v1/products?select=id&status=eq.active&limit=24',
    { headers, tags: { endpoint: 'products' } },
  );
  productsLatency.add(response.timings.duration);
  const ok = check(response, {
    'products browse returns HTTP 200': (r) => r.status === 200,
    'products browse returns JSON array': (r) => {
      try { return Array.isArray(r.json()); } catch (_) { return false; }
    },
  });
  failures.add(!ok);
}

export function browseCategories() {
  const response = http.get(
    baseUrl + '/rest/v1/categories?select=id&is_active=eq.true&limit=24',
    { headers, tags: { endpoint: 'categories' } },
  );
  categoriesLatency.add(response.timings.duration);
  const ok = check(response, {
    'categories browse returns HTTP 200': (r) => r.status === 200,
    'categories browse returns JSON array': (r) => {
      try { return Array.isArray(r.json()); } catch (_) { return false; }
    },
  });
  failures.add(!ok);
}
