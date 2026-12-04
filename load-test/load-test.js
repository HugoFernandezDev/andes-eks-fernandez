import http from 'k6/http';
import { check, sleep } from 'k6';

// Uso: k6 run -e BASE_URL=http://<ALB_DNS> load-test/load-test.js
const BASE_URL = __ENV.BASE_URL || 'http://localhost:8080';

export const options = {
  stages: [
    { duration: '45s', target: 25 },  // Calentamiento progresivo
    { duration: '2m15s', target: 60 }, // Carga sostenida (> 3 min total) para disparar HPA de 2 a 6 pods
    { duration: '30s', target: 0 },   // Enfriamiento para observar desescalado
  ],
  thresholds: {
    http_req_failed: ['rate<0.02'],
    http_req_duration: ['p(95)<2000'],
  },
};

export default function () {
  const res = http.get(`${BASE_URL}/api/products?work=1`);
  check(res, {
    'HTTP 200': (r) => r.status === 200,
    'devuelve lista de productos': (r) => r.body && r.body.includes('products'),
  });
  sleep(0.15);
}
