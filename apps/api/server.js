'use strict';

const express = require('express');
const { Pool } = require('pg');
const crypto = require('crypto');
const os = require('os');

const PORT = Number(process.env.PORT || 3000);
// Deployed automatically via GitHub Actions OIDC -> Amazon ECR -> Amazon EKS
const APP_VERSION = process.env.APP_VERSION || 'v1.1.0';
const NODE_ENV = process.env.NODE_ENV || 'production';

const pool = new Pool({
  host: process.env.DB_HOST || 'db-service',
  port: Number(process.env.DB_PORT || 5432),
  database: process.env.DB_NAME || 'andes_market',
  user: process.env.DB_USER || 'andes_admin',
  password: process.env.DB_PASSWORD,
  max: 10,
  idleTimeoutMillis: 30000,
  connectionTimeoutMillis: 5000,
});

const app = express();
app.use(express.json());

// Structured JSON logging for CloudWatch Container Insights / Fluent Bit
function log(level, message, extra = {}) {
  console.log(
    JSON.stringify({
      timestamp: new Date().toISOString(),
      level,
      service: 'andes-market-api',
      version: APP_VERSION,
      pod: os.hostname(),
      message,
      ...extra,
    }),
  );
}

app.use((req, res, next) => {
  const start = Date.now();
  res.on('finish', () => {
    log('INFO', 'http_request', {
      method: req.method,
      path: req.originalUrl,
      status: res.statusCode,
      duration_ms: Date.now() - start,
    });
  });
  next();
});

async function initDatabase() {
  const createTableSql = `
    CREATE TABLE IF NOT EXISTS products (
      id SERIAL PRIMARY KEY,
      name VARCHAR(120) NOT NULL,
      category VARCHAR(80) NOT NULL DEFAULT 'General',
      price NUMERIC(10, 2) NOT NULL CHECK (price >= 0),
      stock INTEGER NOT NULL DEFAULT 0 CHECK (stock >= 0),
      created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
    );
  `;
  await pool.query(createTableSql);

  const { rows } = await pool.query('SELECT COUNT(*)::int AS total FROM products');
  if (rows[0].total === 0) {
    await pool.query(`
      INSERT INTO products (name, category, price, stock) VALUES
        ('Laptop Ultrabook 14" Andes Pro', 'Tecnología', 2899.90, 25),
        ('Cafetera Espresso Barista Lima', 'Hogar', 649.00, 40),
        ('Audífonos Bluetooth Noise Cancel', 'Audio', 329.50, 80),
        ('Mochila Impermeable Trekking Cusco', 'Deportes', 189.00, 60);
    `);
    log('INFO', 'db_seeded', { initial_products: 4 });
  }
}

// Liveness probe: confirms the Node.js event loop is alive
app.get('/api/health', (_req, res) => {
  res.status(200).json({
    status: 'ok',
    service: 'andes-market-api',
    version: APP_VERSION,
    environment: NODE_ENV,
    pod: os.hostname(),
  });
});

// Readiness probe: confirms PostgreSQL connectivity before receiving ALB traffic
app.get('/api/ready', async (_req, res) => {
  try {
    await pool.query('SELECT 1');
    res.status(200).json({
      status: 'ready',
      database: 'connected',
      version: APP_VERSION,
      pod: os.hostname(),
    });
  } catch (err) {
    log('ERROR', 'readiness_check_failed', { error: err.message });
    res.status(503).json({
      status: 'not_ready',
      database: 'disconnected',
      version: APP_VERSION,
    });
  }
});

// GET /api/products — lists catalog products + optional CPU load param (?work=1) for HPA testing
app.get('/api/products', async (req, res) => {
  try {
    // Optional deterministic CPU work when load-testing HPA (e.g., GET /api/products?work=1)
    if (req.query.work === '1') {
      crypto.pbkdf2Sync('andes-cyber-wow', 'salt-ap7', 12000, 32, 'sha256');
    }

    const { rows } = await pool.query(
      'SELECT id, name, category, price::float AS price, stock, created_at FROM products ORDER BY id DESC',
    );
    res.status(200).json({
      version: APP_VERSION,
      pod: os.hostname(),
      count: rows.length,
      products: rows,
    });
  } catch (err) {
    log('ERROR', 'list_products_failed', { error: err.message });
    res.status(500).json({ error: 'Error al consultar productos', version: APP_VERSION });
  }
});

// POST /api/products — creates a new product in PostgreSQL
app.post('/api/products', async (req, res) => {
  try {
    const name = typeof req.body.name === 'string' ? req.body.name.trim() : '';
    const category =
      typeof req.body.category === 'string' && req.body.category.trim()
        ? req.body.category.trim()
        : 'Cyber Wow';
    const price = Number(req.body.price);
    const stock = req.body.stock !== undefined ? Number(req.body.stock) : 10;

    if (!name) {
      return res.status(400).json({ error: 'El campo "name" es obligatorio.' });
    }
    if (!Number.isFinite(price) || price < 0) {
      return res.status(400).json({ error: 'El campo "price" debe ser un número mayor o igual a 0.' });
    }
    if (!Number.isInteger(stock) || stock < 0) {
      return res.status(400).json({ error: 'El campo "stock" debe ser un entero mayor o igual a 0.' });
    }

    const { rows } = await pool.query(
      `INSERT INTO products (name, category, price, stock)
       VALUES ($1, $2, $3, $4)
       RETURNING id, name, category, price::float AS price, stock, created_at`,
      [name, category, price, stock],
    );

    log('INFO', 'product_created', { product_id: rows[0].id, name });
    return res.status(201).json({
      version: APP_VERSION,
      pod: os.hostname(),
      product: rows[0],
    });
  } catch (err) {
    log('ERROR', 'create_product_failed', { error: err.message });
    return res.status(500).json({ error: 'Error al crear producto', version: APP_VERSION });
  }
});

async function start() {
  const maxRetries = 15;
  for (let attempt = 1; attempt <= maxRetries; attempt++) {
    try {
      await initDatabase();
      break;
    } catch (err) {
      log('WARN', 'db_init_retry', { attempt, maxRetries, error: err.message });
      if (attempt === maxRetries) {
        log('ERROR', 'db_init_exhausted', { error: err.message });
        process.exit(1);
      }
      await new Promise((resolve) => setTimeout(resolve, 2000));
    }
  }

  const server = app.listen(PORT, '0.0.0.0', () => {
    log('INFO', 'server_started', { port: PORT, version: APP_VERSION });
  });

  // Graceful shutdown for zero-downtime RollingUpdate (SIGTERM from Kubernetes)
  const shutdown = () => {
    log('INFO', 'sigterm_received_draining');
    server.close(async () => {
      await pool.end();
      log('INFO', 'server_closed_cleanly');
      process.exit(0);
    });
  };
  process.on('SIGTERM', shutdown);
  process.on('SIGINT', shutdown);
}

start();
