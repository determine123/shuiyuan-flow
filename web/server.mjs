import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { createHash, generateKeyPairSync, privateDecrypt, randomBytes, constants } from 'node:crypto';
import { fileURLToPath } from 'node:url';

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 4173);
const HOST = process.env.HOST || '0.0.0.0';
const SERVICE_NAME = 'shuiyuan-flow-mobile';
const VERSION = '1.1.0';
const FEATURED_TAG = '精品';
const SHUIYUAN_ORIGIN = 'https://shuiyuan.sjtu.edu.cn';
const SHUIYUAN_HOST = 'shuiyuan.sjtu.edu.cn';
const REQUEST_TIMEOUT_MS = 15_000;
const AUTH_TTL_MS = 10 * 60 * 1000;
const RATE_WINDOW_MS = 60_000;
const RATE_LIMIT = 20;
const JSON_CACHE_TTL_MS = 90_000;
const JSON_CACHE_LIMIT = 80;
const JSON_CACHE_MAX_BYTES = 512 * 1024;
const MEDIA_CACHE_LIMIT = 60;
const MEDIA_CACHE_TTL_MS = 10 * 60 * 1000;
const STARTED_AT = Date.now();

const MIME = {
  '.html': 'text/html; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
  '.mjs': 'text/javascript; charset=utf-8',
  '.json': 'application/json; charset=utf-8',
  '.webmanifest': 'application/manifest+json; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.ico': 'image/x-icon',
  '.txt': 'text/plain; charset=utf-8',
};

const SECURITY_HEADERS = {
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'strict-origin-when-cross-origin',
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=()',
};

/** 仅放行水源社区公开/User API 路径，避免代理被用作通用跳板。 */
const ALLOWED_API = [
  /^\/latest\.json$/,
  /^\/categories\.json$/,
  /^\/site\.json$/,
  /^\/search\.json$/,
  /^\/c\/[^/]+\/[^/]+\.json$/,
  /^\/tag\/[^/]+\.json$/,
  /^\/t\/\d+(?:\/\d+)?\.json$/,
  /^\/t\/\d+\/posts\.json$/,
  /^\/posts\/\d+\.json$/,
  /^\/posts\.json$/,
  /^\/post_actions(?:\/\d+\.json)?$/,
  /^\/session\/current\.json$/,
  /^\/u\/[^/]+\/bookmarks\.json$/,
  /^\/notifications(?:\.json|\/mark-read)$/,
  /^\/bookmarks(?:\/\d+)?$/,
  /^\/topics\/private-messages\/[^/]+\.json$/,
  /^\/uploads\.json$/,
  /^\/user-api-key\/(?:new|revoke)$/,
];

/** 仅这些 GET 响应可缓存；私有状态与所有写操作永不缓存、不跨账号共享。 */
const CACHEABLE_GET = [
  /^\/site\.json$/,
  /^\/latest\.json$/,
  /^\/categories\.json$/,
  /^\/c\/[^/]+\/[^/]+\.json$/,
  /^\/tag\/[^/]+\.json$/,
  /^\/t\/\d+(?:\/\d+)?\.json$/,
  /^\/t\/\d+\/posts\.json$/,
];

function createApp() {
  let pendingAuth = null;
  const rateBuckets = new Map();
  const mediaCache = new Map();
  const jsonCache = new Map();
  const stats = { hits: 0, misses: 0, staleFallbacks: 0, upstreamRequests: 0 };

  function sendJson(res, status, data, extraHeaders = {}) {
    const body = Buffer.from(JSON.stringify(data), 'utf8');
    res.writeHead(status, {
      'Content-Type': 'application/json; charset=utf-8',
      'Content-Length': body.length,
      'Cache-Control': 'no-store',
      ...SECURITY_HEADERS,
      ...extraHeaders,
    });
    res.end(body);
  }

  function sendError(res, status, message, code = 'BAD_REQUEST', extraHeaders = {}) {
    return sendJson(res, status, { error: message, code, ...(extraHeaders['Retry-After'] ? { retryAfter: Number(extraHeaders['Retry-After']) } : {}) }, extraHeaders);
  }

  function readBody(req, limit = 64 * 1024) {
    return new Promise((resolve, reject) => {
      const chunks = [];
      let size = 0;
      req.on('data', (chunk) => {
        size += chunk.length;
        if (size > limit) {
          reject(new Error('请求体过大'));
          req.destroy();
          return;
        }
        chunks.push(chunk);
      });
      req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
      req.on('error', reject);
    });
  }

  function clientKey(req, apiKey) {
    const ip = req.socket.remoteAddress || 'local';
    return apiKey ? `${ip}:${apiKey.slice(0, 24)}` : ip;
  }

  function checkRate(key) {
    const now = Date.now();
    const times = (rateBuckets.get(key) || []).filter((at) => now - at < RATE_WINDOW_MS);
    if (times.length >= RATE_LIMIT) {
      const retryAfter = Math.max(1, Math.ceil((times[0] + RATE_WINDOW_MS - now) / 1000));
      rateBuckets.set(key, times);
      return { ok: false, retryAfter, remaining: 0 };
    }
    times.push(now);
    rateBuckets.set(key, times);
    if (rateBuckets.size > 500) {
      for (const [k, v] of rateBuckets) {
        if (v.every((at) => now - at >= RATE_WINDOW_MS)) rateBuckets.delete(k);
      }
    }
    return { ok: true, remaining: RATE_LIMIT - times.length };
  }

  function upstreamHeaders(req) {
    const key = String(req.headers['x-shuiyuan-key'] || '').trim();
    const clientId = String(req.headers['x-shuiyuan-client-id'] || '').trim();
    const headers = {
      Accept: 'application/json',
      'User-Agent': 'ShuiyuanFlow-Mobile/1.1',
    };
    if (key) headers['User-Api-Key'] = key;
    if (clientId) headers['User-Api-Client-Id'] = clientId;
    if (req.headers['content-type']) headers['Content-Type'] = req.headers['content-type'];
    return { headers, key, clientId };
  }

  function cacheKey(pathname, search, key, clientId) {
    const identity = key && clientId
      ? createHash('sha256').update(`${key}|${clientId}`).digest('hex').slice(0, 12)
      : 'anon';
    return `${pathname}${search ? `?${search}` : ''}#${identity}`;
  }

  function cacheGet(k) {
    const entry = jsonCache.get(k);
    if (!entry) return null;
    if (Date.now() - entry.at < JSON_CACHE_TTL_MS) {
      stats.hits += 1;
      // LRU 刷新
      jsonCache.delete(k);
      jsonCache.set(k, entry);
      return { body: entry.body, type: entry.type, fresh: true };
    }
    // 过期条目保留为「陈旧值」，仅在上游失败时回退；正常成功时会被新值覆盖
    return null;
  }

  function cacheSet(k, body, type) {
    if (body.length > JSON_CACHE_MAX_BYTES) return;
    if (jsonCache.size >= JSON_CACHE_LIMIT) jsonCache.delete(jsonCache.keys().next().value);
    jsonCache.set(k, { body, type, at: Date.now() });
  }

  function staleGet(k) {
    const entry = jsonCache.get(k);
    return entry ? { body: entry.body, type: entry.type } : null;
  }

  async function proxyDiscourse(req, res, rawPath) {
    const pathname = decodeURIComponent(rawPath.split('?')[0]);
    const search = rawPath.includes('?') ? rawPath.slice(rawPath.indexOf('?') + 1) : '';
    if (!ALLOWED_API.some((pattern) => pattern.test(pathname))) {
      return sendError(res, 403, '该接口未列入允许范围。', 'FORBIDDEN');
    }
    const { headers, key, clientId } = upstreamHeaders(req);
    const bucket = checkRate(clientKey(req, key));
    if (!bucket.ok) {
      return sendError(
        res,
        429,
        `请求过于频繁（每 60 秒最多 ${RATE_LIMIT} 次），请 ${bucket.retryAfter} 秒后重试。`,
        'RATE_LIMITED',
        { 'Retry-After': String(bucket.retryAfter) },
      );
    }
    const common = { ...SECURITY_HEADERS, 'X-RateLimit-Remaining': String(bucket.remaining) };
    const method = req.method === 'POST' || req.method === 'PUT' || req.method === 'DELETE' ? req.method : 'GET';
    const canCache = method === 'GET' && CACHEABLE_GET.some((p) => p.test(pathname));
    const ck = canCache ? cacheKey(pathname, search, key, clientId) : null;
    if (ck) {
      const hit = cacheGet(ck);
      if (hit) {
        res.writeHead(200, {
          'Content-Type': hit.type,
          'Cache-Control': 'private, max-age=60',
          'X-Cache': 'HIT',
          ...common,
        });
        return res.end(hit.body);
      }
      stats.misses += 1;
    }
    let body;
    if (method !== 'GET') {
      const text = await readBody(req);
      body = text || undefined;
    }
    const target = `${SHUIYUAN_ORIGIN}${pathname}${search ? `?${search}` : ''}`;
    let upstream;
    try {
      stats.upstreamRequests += 1;
      upstream = await fetch(target, {
        method,
        headers,
        body,
        redirect: 'manual',
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      });
    } catch {
      const stale = ck ? staleGet(ck) : null;
      if (stale) {
        stats.staleFallbacks += 1;
        res.writeHead(200, {
          'Content-Type': stale.type,
          'Cache-Control': 'private, max-age=30',
          'X-Cache': 'STALE',
          ...common,
        });
        return res.end(stale.body);
      }
      return sendError(res, 502, '暂时无法连接水源社区，请检查校园网或网络后重试。', 'UPSTREAM_ERROR', common);
    }
    if (upstream.status >= 300 && upstream.status < 400) {
      return sendError(res, 502, '水源要求跳转到登录页，请重新授权后重试。', 'AUTH_REQUIRED', common);
    }
    const buffer = Buffer.from(await upstream.arrayBuffer());
    const contentType = upstream.headers.get('content-type') || 'application/json; charset=utf-8';
    if (ck && upstream.ok) cacheSet(ck, buffer, contentType);
    res.writeHead(upstream.status, {
      'Content-Type': contentType,
      'Cache-Control': 'no-store',
      'X-Cache': ck && upstream.ok ? 'MISS' : 'BYPASS',
      ...common,
    });
    res.end(buffer);
  }

  async function proxyMedia(req, res, urlParam) {
    let target;
    try {
      target = new URL(urlParam);
    } catch {
      return sendError(res, 400, '图片地址无效。', 'BAD_REQUEST');
    }
    if (target.origin !== SHUIYUAN_ORIGIN || !/^\/(uploads|images|user_avatar|assets)\//.test(target.pathname)) {
      return sendError(res, 403, '仅支持加载水源社区内的图片。', 'FORBIDDEN');
    }
    const url = target.toString();
    const cached = mediaCache.get(url);
    if (cached && Date.now() - cached.at < MEDIA_CACHE_TTL_MS) {
    res.writeHead(200, {
      'Content-Type': cached.type,
      'Cache-Control': 'public, max-age=600',
      'X-Cache': 'HIT',
      ...SECURITY_HEADERS,
    });
    res.end(cached.buffer);
    return;
    }
    const { headers } = upstreamHeaders(req);
    delete headers.Accept;
    headers.Accept = 'image/avif,image/webp,image/*,*/*;q=0.8';
    let upstream;
    try {
      stats.upstreamRequests += 1;
      upstream = await fetch(url, {
        headers,
        redirect: 'manual',
        signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
      });
    } catch {
      return sendError(res, 502, '图片加载失败。', 'UPSTREAM_ERROR');
    }
    if (!upstream.ok) {
      return sendError(res, upstream.status, '图片需要登录后才能访问。', 'AUTH_REQUIRED');
    }
    const buffer = Buffer.from(await upstream.arrayBuffer());
    const contentType = upstream.headers.get('content-type') || 'image/png';
    if (!/^image\//.test(contentType)) {
      return sendError(res, 415, '目标不是图片资源。', 'UNSUPPORTED_MEDIA');
    }
    if (mediaCache.size >= MEDIA_CACHE_LIMIT) mediaCache.delete(mediaCache.keys().next().value);
    mediaCache.set(url, { buffer, type: contentType, at: Date.now() });
    res.writeHead(200, {
      'Content-Type': contentType,
      'Cache-Control': 'public, max-age=600',
      'X-Cache': 'MISS',
      ...SECURITY_HEADERS,
    });
    res.end(buffer);
  }

  async function handleAuth(req, res, action) {
    if (req.method !== 'POST') return sendError(res, 405, '不支持的方法。', 'METHOD_NOT_ALLOWED');
    if (pendingAuth && Date.now() - pendingAuth.at > AUTH_TTL_MS) pendingAuth = null;
    if (action === 'begin') {
      const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
      const clientId = randomBytes(16).toString('hex');
      const nonce = randomBytes(16).toString('hex');
      pendingAuth = {
        privPem: privateKey.export({ type: 'pkcs8', format: 'pem' }).toString(),
        clientId,
        nonce,
        at: Date.now(),
      };
      const authorizeUrl = `${SHUIYUAN_ORIGIN}/user-api-key/new?${new URLSearchParams({
        scopes: 'read,write',
        application_name: '源流 Shuiyuan Flow',
        client_id: clientId,
        nonce,
        public_key: publicKey.export({ type: 'spki', format: 'pem' }).toString().trim(),
      })}`;
      return sendJson(res, 200, { authorizeUrl, clientId, nonce, expiresAt: pendingAuth.at + AUTH_TTL_MS });
    }
    if (action === 'bind') {
      const auth = pendingAuth;
      if (!auth) {
        return sendError(res, 400, '授权已过期或已完成，请重新点击「登录并授权」。', 'AUTH_EXPIRED');
      }
      let payload;
      try {
        payload = JSON.parse(await readBody(req));
      } catch {
        return sendError(res, 400, '请求格式无效。', 'BAD_REQUEST');
      }
      const cipher = String(payload?.cipher || '').replace(/\s+/g, '');
      if (!cipher) return sendError(res, 400, '请先粘贴授权密文。', 'BAD_REQUEST');
      let decrypted;
      try {
        decrypted = privateDecrypt(
          { key: auth.privPem, padding: constants.RSA_PKCS1_PADDING },
          Buffer.from(cipher, 'base64'),
        ).toString('utf8');
      } catch {
        return sendError(res, 400, '密文解密失败：请确认整段复制完整，或重新发起授权。', 'BAD_REQUEST');
      }
      let parsed;
      try {
        parsed = JSON.parse(decrypted);
      } catch {
        return sendError(res, 400, '密文内容无法识别，请重新发起授权。', 'BAD_REQUEST');
      }
      if (!parsed?.key || typeof parsed.key !== 'string') {
        return sendError(res, 400, '授权密文缺少密钥，请重新发起授权。', 'BAD_REQUEST');
      }
      if (parsed.nonce !== auth.nonce) {
        return sendError(res, 400, '密文与本次授权不匹配，请重新点击「登录并授权」。', 'AUTH_MISMATCH');
      }
      const result = { key: parsed.key, clientId: auth.clientId };
      pendingAuth = null;
      return sendJson(res, 200, result);
    }
    return sendError(res, 404, '未知的授权操作。', 'NOT_FOUND');
  }

  function serveStatic(req, res, pathname) {
    let rel = pathname === '/' ? '/index.html' : pathname;
    if (rel.includes('\0')) return sendError(res, 400, '无效路径。', 'BAD_REQUEST');
    const abs = path.resolve(ROOT, `.${rel}`);
    if (!abs.startsWith(ROOT + path.sep) && abs !== ROOT) {
      return sendError(res, 403, '禁止访问。', 'FORBIDDEN');
    }
    let file = abs;
    if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
      file = path.join(ROOT, 'index.html');
    }
    const ext = path.extname(file).toLowerCase();
    const body = fs.readFileSync(file);
    res.writeHead(200, {
      'Content-Type': MIME[ext] || 'application/octet-stream',
      'Content-Length': body.length,
      'Cache-Control': ext === '.html' || ext === '.js' || ext === '.css' ? 'no-cache' : 'public, max-age=3600',
      ...SECURITY_HEADERS,
    });
    res.end(body);
  }

  const server = http.createServer(async (req, res) => {
    try {
      const url = new URL(req.url || '/', `http://${req.headers.host || 'localhost'}`);
      const pathname = url.pathname;
      if (pathname.startsWith('/api/discourse/')) {
        return await proxyDiscourse(req, res, pathname.slice('/api/discourse'.length) + url.search);
      }
      if (pathname === '/api/media') {
        return await proxyMedia(req, res, url.searchParams.get('url') || '');
      }
      if (pathname.startsWith('/api/auth/')) {
        return await handleAuth(req, res, pathname.slice('/api/auth/'.length));
      }
      if (pathname === '/api/health') {
        return sendJson(res, 200, { ok: true, service: SERVICE_NAME });
      }
      if (pathname === '/api/v1/health') {
        return sendJson(res, 200, {
          ok: true,
          service: SERVICE_NAME,
          version: VERSION,
          uptimeSeconds: Math.floor((Date.now() - STARTED_AT) / 1000),
          rateLimit: { limit: RATE_LIMIT, windowSeconds: RATE_WINDOW_MS / 1000 },
          cache: {
            jsonEntries: jsonCache.size,
            mediaEntries: mediaCache.size,
            hits: stats.hits,
            misses: stats.misses,
            staleFallbacks: stats.staleFallbacks,
            upstreamRequests: stats.upstreamRequests,
          },
        });
      }
      if (pathname === '/api/v1/config') {
        return sendJson(res, 200, {
          service: SERVICE_NAME,
          version: VERSION,
          communityOrigin: SHUIYUAN_ORIGIN,
          featuredTag: FEATURED_TAG,
          authEnabled: true,
          cacheEnabled: true,
          rateLimit: { limit: RATE_LIMIT, windowSeconds: RATE_WINDOW_MS / 1000 },
        });
      }
      if (pathname.startsWith('/api/')) return sendError(res, 404, '接口不存在。', 'NOT_FOUND');
      return serveStatic(req, res, pathname);
    } catch (error) {
      console.error('[shuiyuan-flow]', error);
      if (!res.headersSent) sendError(res, 500, '服务暂时不可用，请稍后重试。', 'INTERNAL_ERROR');
    }
  });

  return server;
}

const isMain = process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const server = createApp();
  server.listen(PORT, HOST, () => {
    console.log(`源流 · 手机端已启动: http://${HOST}:${PORT}`);
  });
}

export { createApp, VERSION, SERVICE_NAME, SHUIYUAN_ORIGIN, FEATURED_TAG, RATE_LIMIT };
