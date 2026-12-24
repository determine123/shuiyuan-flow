import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import { createApp, VERSION, RATE_LIMIT } from '../server.mjs';

const originalFetch = globalThis.fetch;
let upstreamCalls = 0;
let upstreamMode = 'ok';

globalThis.fetch = async (url, options = {}) => {
  upstreamCalls += 1;
  if (upstreamMode === 'fail') throw new Error('simulated upstream outage');
  const body = JSON.stringify({
    topic_list: {
      topics: [{
        id: 101,
        title: `测试话题 #${upstreamCalls}`,
        posts_count: 2,
        tags: ['精品'],
        category_id: 3,
      }],
    },
    users: [],
    requestKey: options.headers?.['User-Api-Key'] || null,
  });
  return new Response(body, {
    status: 200,
    headers: { 'content-type': 'application/json; charset=utf-8' },
  });
};

const server = createApp();
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const base = `http://127.0.0.1:${server.address().port}`;

test.after(() => {
  globalThis.fetch = originalFetch;
  server.close();
});

function requestLocal(method, route, { headers = {}, body } = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request(
      { host: '127.0.0.1', port: server.address().port, method, path: route, headers },
      (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          const headers = res.headers;
          resolve({
            status: res.statusCode,
            headers: { ...headers, get: (name) => headers[String(name).toLowerCase()] },
            text: Buffer.concat(chunks).toString('utf8'),
          });
        });
      },
    );
    req.on('error', reject);
    if (body !== undefined) req.write(body);
    req.end();
  });
}

async function get(path, headers = {}) {
  const res = await requestLocal('GET', path, { headers });
  return { ...res, data: JSON.parse(res.text) };
}

async function post(path, body, headers = {}) {
  const text = body === undefined ? undefined : JSON.stringify(body);
  const res = await requestLocal('POST', path, {
    headers: { ...(text ? { 'content-type': 'application/json' } : {}), ...headers },
    body: text,
  });
  return { ...res, data: JSON.parse(res.text) };
}

test('兼容健康检查与 v1 契约', async () => {
  const legacy = await get('/api/health');
  assert.equal(legacy.status, 200);
  assert.equal(legacy.data.ok, true);
  assert.equal(legacy.headers.get('x-content-type-options'), 'nosniff');

  const health = await get('/api/v1/health');
  assert.equal(health.status, 200);
  assert.equal(health.data.version, VERSION);
  assert.equal(health.data.rateLimit.limit, RATE_LIMIT);
  assert.equal(typeof health.data.cache.hits, 'number');

  const config = await get('/api/v1/config');
  assert.equal(config.status, 200);
  assert.equal(config.data.communityOrigin, 'https://shuiyuan.sjtu.edu.cn');
  assert.equal(config.data.featuredTag, '精品');
  assert.equal(config.data.authEnabled, true);
});

test('静态首页与安全响应头', async () => {
  const res = await requestLocal('GET', '/');
  assert.equal(res.status, 200);
  assert.match(res.headers.get('content-type'), /text\/html/);
  assert.equal(res.headers.get('x-frame-options'), 'DENY');
  assert.equal(res.headers.get('referrer-policy'), 'strict-origin-when-cross-origin');
  assert.match(res.text, /源流/);
});

test('代理白名单与统一错误包', async () => {
  const bad = await get('/api/discourse/evil.example.com/admin.json');
  assert.equal(bad.status, 403);
  assert.equal(bad.data.code, 'FORBIDDEN');
  assert.equal(typeof bad.data.error, 'string');

  const unknown = await get('/api/v1/nope');
  assert.equal(unknown.status, 404);
  assert.equal(unknown.data.code, 'NOT_FOUND');

  const media = await get('/api/media?url=' + encodeURIComponent('https://example.com/a.png'));
  assert.equal(media.status, 403);
  assert.equal(media.data.code, 'FORBIDDEN');
});

test('授权握手返回公钥与 nonce，非法密文一次性报错', async () => {
  const begin = await post('/api/auth/begin');
  assert.equal(begin.status, 200);
  const data = begin.data;
  const uri = new URL(data.authorizeUrl);
  assert.equal(uri.origin, 'https://shuiyuan.sjtu.edu.cn');
  assert.equal(uri.pathname, '/user-api-key/new');
  assert.equal(uri.searchParams.get('nonce'), data.nonce);
  assert.match(uri.searchParams.get('public_key') || '', /BEGIN PUBLIC KEY/);
  assert.equal(uri.searchParams.get('scopes'), 'read,write');

  const bind = await post('/api/auth/bind', { cipher: 'not-valid-base64' });
  assert.equal(bind.status, 400);
  assert.equal(bind.data.code, 'BAD_REQUEST');
});

test('可缓存 GET 命中隔离凭据，且上游故障回退陈旧值', async () => {
  upstreamCalls = 0;
  upstreamMode = 'ok';
  const authA = { 'X-Shuiyuan-Key': 'key-aaa', 'X-Shuiyuan-Client-Id': 'cid-a' };
  const authB = { 'X-Shuiyuan-Key': 'key-bbb', 'X-Shuiyuan-Client-Id': 'cid-b' };

  const first = await get('/api/discourse/latest.json', authA);
  assert.equal(first.status, 200);
  assert.equal(first.headers.get('x-cache'), 'MISS');
  assert.equal(first.data.requestKey, 'key-aaa');

  const second = await get('/api/discourse/latest.json', authA);
  assert.equal(second.headers.get('x-cache'), 'HIT');
  assert.equal(second.data.requestKey, 'key-aaa');

  const other = await get('/api/discourse/latest.json', authB);
  assert.equal(other.headers.get('x-cache'), 'MISS');
  assert.equal(other.data.requestKey, 'key-bbb');

  // 私有接口永不缓存
  const session1 = await get('/api/discourse/session/current.json', authA);
  const session2 = await get('/api/discourse/session/current.json', authA);
  assert.equal(session1.headers.get('x-cache'), 'BYPASS');
  assert.equal(session2.headers.get('x-cache'), 'BYPASS');

  // 缓存过期后上游不可用，应回退陈旧 JSON 而不是报错
  upstreamMode = 'fail';
  const realNow = Date.now;
  Date.now = () => realNow() + 120_000;
  try {
    const stale = await get('/api/discourse/latest.json', authA);
    assert.equal(stale.status, 200);
    assert.equal(stale.headers.get('x-cache'), 'STALE');
    assert.equal(stale.data.requestKey, 'key-aaa');
  } finally {
    Date.now = realNow;
  }
});
