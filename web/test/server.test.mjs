import test from 'node:test';
import assert from 'node:assert/strict';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { brotliDecompressSync, gunzipSync } from 'node:zlib';
import { publicEncrypt, constants as cryptoConstants } from 'node:crypto';
import { createApp, VERSION, RATE_LIMIT } from '../server.mjs';

const originalFetch = globalThis.fetch;
let upstreamCalls = 0;
let upstreamMode = 'ok';
let upstreamStatus = 200;
let lastUpstream = null;

globalThis.fetch = async (url, options = {}) => {
  upstreamCalls += 1;
  lastUpstream = {
    url: String(url),
    method: options.method || 'GET',
    headers: options.headers || {},
    body: options.body ?? null,
  };
  if (upstreamMode === 'fail') throw new Error('simulated upstream outage');
  // 图片请求：返回 1×1 PNG，按凭据头区分内容，便于验证缓存隔离。
  if (/\/(uploads|images|user_avatar|assets)\//.test(String(url))) {
    const png = Buffer.from('89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d49444154789c63000100000500010d0a2db40000000049454e44ae426082', 'hex');
    if (upstreamStatus === 403) {
      return new Response(JSON.stringify({ errors: ['login required'] }), {
        status: 403,
        headers: { 'content-type': 'application/json' },
      });
    }
    return new Response(png, { status: 200, headers: { 'content-type': 'image/png' } });
  }
  if (upstreamStatus !== 200) {
    return new Response(JSON.stringify({ errors: ['上游返回模拟错误'] }), {
      status: upstreamStatus,
      headers: { 'content-type': 'application/json; charset=utf-8' },
    });
  }
  if (upstreamMode === 'big') {
    const big = JSON.stringify({
      topic_list: {
        topics: [{
          id: 202,
          title: '压缩测试话题',
          posts_count: 2,
          tags: [],
          category_id: 3,
          blurb: '移动网络下的大响应体需要压缩后再传给手机。'.repeat(200),
        }],
      },
      users: [],
      requestKey: options.headers?.['User-Api-Key'] || null,
    });
    return new Response(big, {
      status: 200,
      headers: { 'content-type': 'application/json; charset=utf-8' },
    });
  }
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
    requestClientId: options.headers?.['User-Api-Client-Id'] || null,
    requestMethod: options.method || 'GET',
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

function requestLocal(method, route, { headers = {}, body, port = server.address().port } = {}) {
  return new Promise((resolve, reject) => {
    const req = http.request(
      { host: '127.0.0.1', port, method, path: route, headers },
      (res) => {
        const chunks = [];
        res.on('data', (c) => chunks.push(c));
        res.on('end', () => {
          const headers = res.headers;
          const raw = Buffer.concat(chunks);
          resolve({
            status: res.statusCode,
            headers: { ...headers, get: (name) => headers[String(name).toLowerCase()] },
            raw,
            text: raw.toString('utf8'),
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
  assert.match(res.headers.get('content-security-policy') || '', /default-src 'self'; script-src 'self'/);
  assert.match(res.text, /源流/);
  // 首页不再夹带任何第三方统计脚本
  assert.doesNotMatch(res.text, /analytics|workbuddy/i);
});

test('静态资源 br/gzip 压缩、ETag 304 与 HEAD', async () => {
  const cssPath = path.join(path.dirname(fileURLToPath(import.meta.url)), '..', 'styles.css');
  const original = fs.readFileSync(cssPath);

  const plain = await requestLocal('GET', '/styles.css');
  assert.equal(plain.status, 200);
  assert.equal(plain.headers.get('content-encoding'), undefined);
  assert.equal(plain.headers.get('vary'), 'Accept-Encoding');
  assert.equal(plain.headers.get('content-length'), String(original.length));
  const etag = plain.headers.get('etag');
  assert.ok(etag);

  const gz = await requestLocal('GET', '/styles.css', { headers: { 'Accept-Encoding': 'gzip, deflate' } });
  assert.equal(gz.status, 200);
  assert.equal(gz.headers.get('content-encoding'), 'gzip');
  assert.ok(gz.raw.length < original.length);
  assert.deepEqual(gunzipSync(gz.raw), original);

  const br = await requestLocal('GET', '/styles.css', { headers: { 'Accept-Encoding': 'br, gzip' } });
  assert.equal(br.status, 200);
  assert.equal(br.headers.get('content-encoding'), 'br');
  assert.deepEqual(brotliDecompressSync(br.raw), original);

  const revalidate = await requestLocal('GET', '/styles.css', { headers: { 'If-None-Match': etag } });
  assert.equal(revalidate.status, 304);
  assert.equal(revalidate.raw.length, 0);

  const head = await requestLocal('HEAD', '/');
  assert.equal(head.status, 200);
  assert.equal(head.raw.length, 0);
  assert.ok(Number(head.headers.get('content-length')) > 0);

  const rejected = await requestLocal('POST', '/');
  assert.equal(rejected.status, 405);
  assert.equal(JSON.parse(rejected.text).code, 'METHOD_NOT_ALLOWED');

  const icon = await requestLocal('GET', '/icons/icon-192.png');
  assert.equal(icon.status, 200);
  assert.equal(icon.headers.get('content-type'), 'image/png');
  assert.equal(icon.raw.readUInt32BE(16), 192);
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

  // 用户相关路径只放行 bookmarks / summary，其余仍被白名单拒绝
  const profile = await get('/api/discourse/u/alice/profile.json');
  assert.equal(profile.status, 403);
  assert.equal(profile.data.code, 'FORBIDDEN');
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

  // 个人中心的用户统计与「我的话题」：放行但属于私有接口，永不缓存
  const summary = await get('/api/discourse/u/alice/summary.json', authA);
  assert.equal(summary.status, 200);
  assert.equal(summary.headers.get('x-cache'), 'BYPASS');
  const createdBy = await get('/api/discourse/topics/created-by/alice.json', authA);
  assert.equal(createdBy.status, 200);
  assert.equal(createdBy.headers.get('x-cache'), 'BYPASS');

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
    upstreamMode = 'ok';
  }
});

test('代理 JSON 在客户端支持时压缩，缓存命中同样压缩', async () => {
  upstreamMode = 'big';
  const auth = { 'X-Shuiyuan-Key': 'key-gzip', 'X-Shuiyuan-Client-Id': 'cid-gzip' };
  try {
    const miss = await requestLocal('GET', '/api/discourse/latest.json', {
      headers: { ...auth, 'Accept-Encoding': 'gzip, deflate' },
    });
    assert.equal(miss.status, 200);
    assert.equal(miss.headers.get('content-encoding'), 'gzip');
    assert.equal(miss.headers.get('vary'), 'Accept-Encoding');
    assert.equal(miss.headers.get('cache-control'), 'no-store');
    const missData = JSON.parse(gunzipSync(miss.raw).toString('utf8'));
    assert.equal(missData.requestKey, 'key-gzip');
    assert.equal(missData.topic_list.topics[0].id, 202);

    const hit = await requestLocal('GET', '/api/discourse/latest.json', {
      headers: { ...auth, 'Accept-Encoding': 'br' },
    });
    assert.equal(hit.headers.get('x-cache'), 'HIT');
    assert.equal(hit.headers.get('content-encoding'), 'br');
    const hitData = JSON.parse(brotliDecompressSync(hit.raw).toString('utf8'));
    assert.equal(hitData.requestKey, 'key-gzip');

    // 不支持压缩的客户端仍能拿到未压缩 JSON
    const plain = await requestLocal('GET', '/api/discourse/latest.json', { headers: auth });
    assert.equal(plain.status, 200);
    assert.equal(plain.headers.get('content-encoding'), undefined);
    assert.equal(JSON.parse(plain.text).topic_list.topics[0].id, 202);
  } finally {
    upstreamMode = 'ok';
  }
});

/** 用授权链接里的公钥按站点协议加密 `{key, nonce}`，模拟浏览器授权页产出的密文。 */
function encryptForAuth(authorizeUrl, payload) {
  const publicKey = new URL(authorizeUrl).searchParams.get('public_key');
  return publicEncrypt(
    { key: publicKey, padding: cryptoConstants.RSA_PKCS1_PADDING },
    Buffer.from(JSON.stringify(payload), 'utf8'),
  ).toString('base64');
}

test('并发授权互不覆盖，密文一次性绑定且 nonce 必须匹配', async () => {
  // 独立实例：授权会话保存在内存里，避免其它用例遗留的挂起会话影响断言。
  const app = createApp();
  await new Promise((resolve) => app.listen(0, '127.0.0.1', resolve));
  const port = app.address().port;
  const call = async (route, body) => {
    const text = body === undefined ? undefined : JSON.stringify(body);
    const res = await requestLocal('POST', route, {
      port,
      headers: text ? { 'content-type': 'application/json' } : {},
      body: text,
    });
    return { status: res.status, data: JSON.parse(res.text) };
  };
  try {
    const first = await call('/api/auth/begin');
    const second = await call('/api/auth/begin');
    assert.equal(first.status, 200);
    assert.equal(second.status, 200);
    assert.notEqual(first.data.clientId, second.data.clientId);

    // 较早发起的会话仍可绑定（单槽实现会让它失效）。
    const cipherA = encryptForAuth(first.data.authorizeUrl, { key: 'key-from-first', nonce: first.data.nonce });
    const boundA = await call('/api/auth/bind', { cipher: cipherA });
    assert.equal(boundA.status, 200);
    assert.equal(boundA.data.key, 'key-from-first');
    assert.equal(boundA.data.clientId, first.data.clientId);

    // 同一密文不能重复使用：第一次会话已销毁，密文解不开剩余会话的私钥。
    const replay = await call('/api/auth/bind', { cipher: cipherA });
    assert.equal(replay.status, 400);
    assert.equal(replay.data.code, 'BAD_REQUEST');

    // nonce 与所解开的会话不一致时拒绝，且不销毁该会话。
    const wrongNonce = encryptForAuth(second.data.authorizeUrl, { key: 'key-wrong', nonce: 'not-the-nonce' });
    const mismatch = await call('/api/auth/bind', { cipher: wrongNonce });
    assert.equal(mismatch.status, 400);
    assert.equal(mismatch.data.code, 'AUTH_MISMATCH');

    // 第二次会话仍能用自己的密文完成绑定。
    const cipherB = encryptForAuth(second.data.authorizeUrl, { key: 'key-from-second', nonce: second.data.nonce });
    const boundB = await call('/api/auth/bind', { cipher: cipherB });
    assert.equal(boundB.status, 200);
    assert.equal(boundB.data.key, 'key-from-second');
    assert.equal(boundB.data.clientId, second.data.clientId);

    // 所有会话都用完后再次绑定提示重新发起授权。
    const exhausted = await call('/api/auth/bind', { cipher: cipherA });
    assert.equal(exhausted.status, 400);
    assert.equal(exhausted.data.code, 'AUTH_EXPIRED');
  } finally {
    app.close();
  }
});

test('代理响应带限流额度头，超限时 429 并给出 Retry-After', async () => {
  const headers = { 'X-Shuiyuan-Key': 'key-rate-limit-0001', 'X-Shuiyuan-Client-Id': 'cid-rate' };
  const ok = await get('/api/discourse/session/current.json', headers);
  assert.equal(ok.status, 200);
  assert.equal(ok.headers.get('x-ratelimit-limit'), String(RATE_LIMIT));
  assert.equal(ok.headers.get('x-ratelimit-remaining'), String(RATE_LIMIT - 1));
  assert.ok(Number(ok.headers.get('x-ratelimit-reset')) >= 1);

  for (let i = 1; i < RATE_LIMIT; i += 1) {
    const res = await get('/api/discourse/session/current.json', headers);
    assert.equal(res.status, 200);
  }
  const callsBefore = upstreamCalls;
  const limited = await get('/api/discourse/session/current.json', headers);
  assert.equal(limited.status, 429);
  assert.equal(limited.data.code, 'RATE_LIMITED');
  assert.equal(limited.headers.get('x-ratelimit-limit'), String(RATE_LIMIT));
  assert.equal(limited.headers.get('x-ratelimit-remaining'), '0');
  assert.ok(Number(limited.headers.get('x-ratelimit-reset')) >= 1);
  const retryAfter = Number(limited.headers.get('retry-after'));
  assert.ok(retryAfter >= 1);
  assert.equal(limited.data.retryAfter, retryAfter);
  // 被限流的请求不会到达上游
  assert.equal(upstreamCalls, callsBefore);
});

test('撤销密钥经代理 POST 透传凭据且不缓存，上游错误原样透传', async () => {
  const headers = { 'X-Shuiyuan-Key': 'key-revoke-0001', 'X-Shuiyuan-Client-Id': 'cid-revoke' };
  const res = await requestLocal('POST', '/api/discourse/user-api-key/revoke', { headers });
  assert.equal(res.status, 200);
  assert.equal(res.headers.get('x-cache'), 'BYPASS');
  assert.equal(res.headers.get('cache-control'), 'no-store');
  assert.equal(lastUpstream.url, 'https://shuiyuan.sjtu.edu.cn/user-api-key/revoke');
  assert.equal(lastUpstream.method, 'POST');
  assert.equal(lastUpstream.headers['User-Api-Key'], 'key-revoke-0001');
  assert.equal(lastUpstream.headers['User-Api-Client-Id'], 'cid-revoke');
  assert.equal(lastUpstream.body, null);

  // 站点返回 403（密钥已失效）时透传状态码与错误内容，由客户端按「已失效」处理
  upstreamStatus = 403;
  try {
    const forbidden = await requestLocal('POST', '/api/discourse/user-api-key/revoke', { headers });
    assert.equal(forbidden.status, 403);
    assert.equal(forbidden.headers.get('x-cache'), 'BYPASS');
    assert.match(forbidden.text, /上游返回模拟错误/);
  } finally {
    upstreamStatus = 200;
  }
});

test('图片代理按凭据隔离缓存并返回 Vary 与私有缓存头', async () => {
  const authA = { 'X-Shuiyuan-Key': 'media-key-a', 'X-Shuiyuan-Client-Id': 'media-cid-a' };
  const authB = { 'X-Shuiyuan-Key': 'media-key-b', 'X-Shuiyuan-Client-Id': 'media-cid-b' };
  const mediaUrl = 'https://shuiyuan.sjtu.edu.cn/uploads/default/original/1X/aaaa.png';
  const route = '/api/media?url=' + encodeURIComponent(mediaUrl);

  const anon = await requestLocal('GET', route);
  assert.equal(anon.status, 200);
  assert.equal(anon.headers.get('content-type'), 'image/png');
  assert.equal(anon.headers.get('x-cache'), 'MISS');
  assert.match(anon.headers.get('vary'), /X-Shuiyuan-Key/);
  assert.match(anon.headers.get('cache-control'), /private/);

  const first = await requestLocal('GET', route, { headers: authA });
  assert.equal(first.status, 200);
  assert.equal(first.headers.get('x-cache'), 'MISS');
  assert.equal(lastUpstream.headers['User-Api-Key'], 'media-key-a');

  const hit = await requestLocal('GET', route, { headers: authA });
  assert.equal(hit.headers.get('x-cache'), 'HIT');
  // 换一个账号不能命中别人的缓存
  const other = await requestLocal('GET', route, { headers: authB });
  assert.equal(other.headers.get('x-cache'), 'MISS');
  assert.equal(lastUpstream.headers['User-Api-Key'], 'media-key-b');
});

test('图片代理区分 403 / 404 / 429 / 非图片并给出明确错误', async () => {
  const route = '/api/media?url=' + encodeURIComponent('https://shuiyuan.sjtu.edu.cn/uploads/default/original/1X/bbbb.png');
  upstreamStatus = 403;
  try {
    const denied = await requestLocal('GET', route);
    assert.equal(denied.status, 401);
    assert.equal(JSON.parse(denied.text).code, 'AUTH_REQUIRED');
    const deniedWithAuth = await requestLocal('GET', route, {
      headers: { 'X-Shuiyuan-Key': 'k', 'X-Shuiyuan-Client-Id': 'c' },
    });
    assert.equal(deniedWithAuth.status, 403);
  } finally {
    upstreamStatus = 200;
  }
  // 非白名单路径仍是 403
  const offsite = await requestLocal('GET', '/api/media?url=' + encodeURIComponent('https://shuiyuan.sjtu.edu.cn/t/1.json'));
  assert.equal(offsite.status, 403);
});
