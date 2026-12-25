import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { createHash, generateKeyPairSync, privateDecrypt, randomBytes, constants } from 'node:crypto';
import { brotliCompressSync, gzipSync, constants as zlibConstants } from 'node:zlib';
import { fileURLToPath } from 'node:url';

const ROOT = path.dirname(fileURLToPath(import.meta.url));
const PORT = Number(process.env.PORT || 4173);
const HOST = process.env.HOST || '0.0.0.0';
const SERVICE_NAME = 'shuiyuan-flow-mobile';
const VERSION = '1.3.0';
const FEATURED_TAG = '精品';
const SHUIYUAN_ORIGIN = 'https://shuiyuan.sjtu.edu.cn';
const SHUIYUAN_HOST = 'shuiyuan.sjtu.edu.cn';
const REQUEST_TIMEOUT_MS = 15_000;
const AUTH_TTL_MS = 10 * 60 * 1000;
/** 同时挂起的授权会话上限：多设备/重试时互不覆盖，绑定成功即销毁。 */
const AUTH_PENDING_LIMIT = 8;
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
  // 只允许同源脚本与资源，杜绝第三方统计脚本与外部注入
  'Content-Security-Policy': "default-src 'self'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src 'self' data: blob:; media-src 'self' blob:; connect-src 'self'; font-src 'self'; object-src 'none'; base-uri 'self'; form-action 'self'; frame-ancestors 'none'",
};

/** 移动网络优化：文本资源超过阈值时按 Accept-Encoding 启用 br/gzip。 */
const COMPRESS_MIN_BYTES = 512;
const BROTLI_OPTIONS = { params: { [zlibConstants.BROTLI_PARAM_QUALITY]: 5 } };
const TEXTUAL_TYPE = /^(text\/|application\/(json|manifest\+json|javascript)|image\/svg\+xml)/;
const STATIC_CACHE_LIMIT = 120;

function pickEncoding(req) {
  const header = String(req.headers['accept-encoding'] || '');
  if (!header) return null;
  const accepts = (name) => {
    const match = header.match(new RegExp(`(?:^|,)\\s*${name}\\s*(?:;\\s*q=([0-9.]+))?`, 'i'));
    if (!match) return false;
    return match[1] === undefined || Number(match[1]) > 0;
  };
  if (accepts('br')) return 'br';
  if (accepts('gzip')) return 'gzip';
  return null;
}

function encodeBody(buffer, encoding) {
  if (encoding === 'br') return brotliCompressSync(buffer, BROTLI_OPTIONS);
  if (encoding === 'gzip') return gzipSync(buffer, { level: 6 });
  return buffer;
}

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
  /^\/u\/[^/]+\/(?:bookmarks|summary)\.json$/,
  /^\/topics\/created-by\/[^/]+\.json$/,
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
  /** 进行中的授权握手（按开始时间排序，最新在末尾）；私钥只留在内存，过期或绑定即清除。 */
  const pendingAuths = [];
  const rateBuckets = new Map();
  const mediaCache = new Map();
  const jsonCache = new Map();
  const staticCache = new Map();
  const stats = { hits: 0, misses: 0, staleFallbacks: 0, upstreamRequests: 0 };

  function sendBody(req, res, status, buffer, contentType, extraHeaders = {}, { compressible = true } = {}) {
    const headers = { 'Content-Type': contentType, ...extraHeaders };
    let payload = buffer;
    if (compressible && buffer.length >= COMPRESS_MIN_BYTES && req.method !== 'HEAD') {
      headers.Vary = 'Accept-Encoding';
      const encoding = pickEncoding(req);
      if (encoding) {
        payload = encodeBody(buffer, encoding);
        headers['Content-Encoding'] = encoding;
      }
    }
    headers['Content-Length'] = payload.length;
    res.writeHead(status, headers);
    res.end(req.method === 'HEAD' ? undefined : payload);
  }

  function sendJson(req, res, status, data, extraHeaders = {}) {
    const body = Buffer.from(JSON.stringify(data), 'utf8');
    return sendBody(req, res, status, body, 'application/json; charset=utf-8', {
      'Cache-Control': 'no-store',
      ...SECURITY_HEADERS,
      ...extraHeaders,
    });
  }

  function sendError(req, res, status, message, code = 'BAD_REQUEST', extraHeaders = {}) {
    return sendJson(req, res, status, { error: message, code, ...(extraHeaders['Retry-After'] ? { retryAfter: Number(extraHeaders['Retry-After']) } : {}) }, extraHeaders);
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
      return { ok: false, retryAfter, resetSeconds: retryAfter, remaining: 0 };
    }
    times.push(now);
    rateBuckets.set(key, times);
    if (rateBuckets.size > 500) {
      for (const [k, v] of rateBuckets) {
        if (v.every((at) => now - at >= RATE_WINDOW_MS)) rateBuckets.delete(k);
      }
    }
    // 滑动窗口：最早一次请求移出窗口后额度恢复。
    const resetSeconds = Math.max(1, Math.ceil((times[0] + RATE_WINDOW_MS - now) / 1000));
    return { ok: true, remaining: RATE_LIMIT - times.length, resetSeconds };
  }

  /** 面向客户端的额度响应头：已用/剩余/恢复秒数，便于客户端主动降速而不是撞 429。 */
  function rateHeaders(remaining, resetSeconds) {
    return {
      'X-RateLimit-Limit': String(RATE_LIMIT),
      'X-RateLimit-Remaining': String(remaining),
      'X-RateLimit-Reset': String(resetSeconds),
    };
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
      return sendError(req, res, 403, '该接口未列入允许范围。', 'FORBIDDEN');
    }
    const { headers, key, clientId } = upstreamHeaders(req);
    const bucket = checkRate(clientKey(req, key));
    if (!bucket.ok) {
      return sendError(
        req,
        res,
        429,
        `请求过于频繁（每 60 秒最多 ${RATE_LIMIT} 次），请 ${bucket.retryAfter} 秒后重试。`,
        'RATE_LIMITED',
        {
          'Retry-After': String(bucket.retryAfter),
          ...rateHeaders(0, bucket.retryAfter),
        },
      );
    }
    const common = { ...SECURITY_HEADERS, ...rateHeaders(bucket.remaining, bucket.resetSeconds) };
    const method = req.method === 'POST' || req.method === 'PUT' || req.method === 'DELETE' ? req.method : 'GET';
    const canCache = method === 'GET' && CACHEABLE_GET.some((p) => p.test(pathname));
    const ck = canCache ? cacheKey(pathname, search, key, clientId) : null;
    if (ck) {
      const hit = cacheGet(ck);
      if (hit) {
        return sendBody(req, res, 200, hit.body, hit.type, {
          'Cache-Control': 'private, max-age=60',
          'X-Cache': 'HIT',
          ...common,
        });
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
        return sendBody(req, res, 200, stale.body, stale.type, {
          'Cache-Control': 'private, max-age=30',
          'X-Cache': 'STALE',
          ...common,
        });
      }
      return sendError(req, res, 502, '暂时无法连接水源社区，请检查校园网或网络后重试。', 'UPSTREAM_ERROR', common);
    }
    if (upstream.status >= 300 && upstream.status < 400) {
      return sendError(req, res, 502, '水源要求跳转到登录页，请重新授权后重试。', 'AUTH_REQUIRED', common);
    }
    const buffer = Buffer.from(await upstream.arrayBuffer());
    const contentType = upstream.headers.get('content-type') || 'application/json; charset=utf-8';
    if (ck && upstream.ok) cacheSet(ck, buffer, contentType);
    return sendBody(req, res, upstream.status, buffer, contentType, {
      'Cache-Control': 'no-store',
      'X-Cache': ck && upstream.ok ? 'MISS' : 'BYPASS',
      ...common,
    }, { compressible: upstream.ok && TEXTUAL_TYPE.test(contentType) });
  }

  /** 图片缓存按「URL + 凭据身份」隔离：需登录才能看的图片绝不跨账号共享。 */
  function mediaCacheKey(url, key, clientId) {
    if (!key || !clientId) return `${url}#anon`;
    const identity = createHash('sha256').update(`${key}|${clientId}`).digest('hex').slice(0, 12);
    return `${url}#${identity}`;
  }

  function sendMedia(req, res, status, buffer, type, cacheState, extra = {}) {
    res.writeHead(status, {
      'Content-Type': type,
      'Cache-Control': 'private, max-age=600',
      Vary: 'X-Shuiyuan-Key, X-Shuiyuan-Client-Id',
      'X-Cache': cacheState,
      ...SECURITY_HEADERS,
      ...extra,
    });
    res.end(buffer);
  }

  async function proxyMedia(req, res, urlParam) {
    let target;
    try {
      target = new URL(urlParam);
    } catch {
      return sendError(req, res, 400, '图片地址无效。', 'BAD_REQUEST');
    }
    if (target.origin !== SHUIYUAN_ORIGIN || !/^\/(uploads|images|user_avatar|assets)\//.test(target.pathname)) {
      return sendError(req, res, 403, '仅支持加载水源社区内的图片。', 'FORBIDDEN');
    }
    const url = target.toString();
    const rawKey = String(req.headers['x-shuiyuan-key'] || '').trim();
    const rawClientId = String(req.headers['x-shuiyuan-client-id'] || '').trim();
    const cacheKey = mediaCacheKey(url, rawKey, rawClientId);
    const cached = mediaCache.get(cacheKey);
    if (cached && Date.now() - cached.at < MEDIA_CACHE_TTL_MS) {
      mediaCache.delete(cacheKey);
      mediaCache.set(cacheKey, cached);
      sendMedia(req, res, 200, cached.buffer, cached.type, 'HIT');
      return;
    }
    const { headers, key, clientId } = upstreamHeaders(req);
    const authorized = Boolean(key && clientId);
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
      return sendError(req, res, 502, '图片加载失败，请检查校园网或网络后重试。', 'UPSTREAM_ERROR');
    }
    if (upstream.status === 429) {
      return sendError(req, res, 429, '图片加载过于频繁，请稍后重试。', 'RATE_LIMITED', { 'Retry-After': '60' });
    }
    if (upstream.status === 401 || upstream.status === 403) {
      return sendError(
        req,
        res,
        authorized ? 403 : 401,
        authorized ? '当前账号无权查看这张图片。' : '图片需要登录后才能查看，请重新授权。',
        'AUTH_REQUIRED',
      );
    }
    if (upstream.status === 404) {
      return sendError(req, res, 404, '图片不存在或已被删除。', 'NOT_FOUND');
    }
    if (!upstream.ok) {
      return sendError(req, res, upstream.status >= 500 ? 502 : upstream.status, '图片加载失败。', upstream.status >= 500 ? 'UPSTREAM_ERROR' : 'UPSTREAM_STATUS');
    }
    const buffer = Buffer.from(await upstream.arrayBuffer());
    if (buffer.length === 0) {
      return sendError(req, res, 502, '图片内容为空。', 'UPSTREAM_ERROR');
    }
    const contentType = upstream.headers.get('content-type') || 'image/png';
    if (!/^image\//.test(contentType)) {
      return sendError(req, res, 415, '目标不是图片资源。', 'UNSUPPORTED_MEDIA');
    }
    if (mediaCache.size >= MEDIA_CACHE_LIMIT) mediaCache.delete(mediaCache.keys().next().value);
    mediaCache.set(cacheKey, { buffer, type: contentType, at: Date.now() });
    sendMedia(req, res, 200, buffer, contentType, 'MISS');
  }

  function prunePendingAuths() {
    const now = Date.now();
    for (let i = pendingAuths.length - 1; i >= 0; i -= 1) {
      if (now - pendingAuths[i].at > AUTH_TTL_MS) pendingAuths.splice(i, 1);
    }
  }

  async function handleAuth(req, res, action) {
    if (req.method !== 'POST') return sendError(req, res, 405, '不支持的方法。', 'METHOD_NOT_ALLOWED');
    prunePendingAuths();
    if (action === 'begin') {
      const { publicKey, privateKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
      const clientId = randomBytes(16).toString('hex');
      const nonce = randomBytes(16).toString('hex');
      const auth = {
        privPem: privateKey.export({ type: 'pkcs8', format: 'pem' }).toString(),
        clientId,
        nonce,
        at: Date.now(),
      };
      // 并发授权互不覆盖：超过上限时丢弃最早的会话。
      while (pendingAuths.length >= AUTH_PENDING_LIMIT) pendingAuths.shift();
      pendingAuths.push(auth);
      const authorizeUrl = `${SHUIYUAN_ORIGIN}/user-api-key/new?${new URLSearchParams({
        scopes: 'read,write',
        application_name: '源流 Shuiyuan Flow',
        client_id: clientId,
        nonce,
        public_key: publicKey.export({ type: 'spki', format: 'pem' }).toString().trim(),
      })}`;
      return sendJson(req, res, 200, { authorizeUrl, clientId, nonce, expiresAt: auth.at + AUTH_TTL_MS });
    }
    if (action === 'bind') {
      if (!pendingAuths.length) {
        return sendError(req, res, 400, '授权已过期或已完成，请重新点击「登录并授权」。', 'AUTH_EXPIRED');
      }
      let payload;
      try {
        payload = JSON.parse(await readBody(req));
      } catch {
        return sendError(req, res, 400, '请求格式无效。', 'BAD_REQUEST');
      }
      const cipher = String(payload?.cipher || '').replace(/\s+/g, '');
      if (!cipher) return sendError(req, res, 400, '请先粘贴授权密文。', 'BAD_REQUEST');
      // 客户端只回传密文，不知道是哪次会话：用最近的挂起私钥逐一尝试（上限 8 把）。
      // 注意 OpenSSL 3 对 PKCS#1 v1.5 解密采用隐式拒绝：wrong key 不一定抛错，
      // 而是返回随机字节，因此必须解密后校验 JSON 结构与 nonce 才算命中。
      let auth = null;
      let parsed = null;
      let mismatch = false;
      for (let i = pendingAuths.length - 1; i >= 0; i -= 1) {
        let candidate;
        try {
          const text = privateDecrypt(
            { key: pendingAuths[i].privPem, padding: constants.RSA_PKCS1_PADDING },
            Buffer.from(cipher, 'base64'),
          ).toString('utf8');
          candidate = JSON.parse(text);
        } catch {
          continue;
        }
        if (!candidate || typeof candidate !== 'object' ||
            typeof candidate.key !== 'string' || !candidate.key) continue;
        if (candidate.nonce !== pendingAuths[i].nonce) {
          mismatch = true;
          continue;
        }
        auth = pendingAuths[i];
        parsed = candidate;
        break;
      }
      if (!auth) {
        return mismatch
          ? sendError(req, res, 400, '密文与本次授权不匹配，请重新点击「登录并授权」。', 'AUTH_MISMATCH')
          : sendError(req, res, 400, '密文解密失败：请确认整段复制完整，或重新发起授权。', 'BAD_REQUEST');
      }
      const result = { key: parsed.key, clientId: auth.clientId };
      // 绑定成功即销毁对应会话，同一密文不能重复使用。
      pendingAuths.splice(pendingAuths.indexOf(auth), 1);
      return sendJson(req, res, 200, result);
    }
    return sendError(req, res, 404, '未知的授权操作。', 'NOT_FOUND');
  }

  /** 静态资源内存缓存：按 mtime/size 失效，预生成 br/gzip 变体，配合弱 ETag 支持 304。 */
  function loadStatic(file) {
    const stat = fs.statSync(file);
    let entry = staticCache.get(file);
    if (!entry || entry.mtimeMs !== stat.mtimeMs || entry.size !== stat.size) {
      const raw = fs.readFileSync(file);
      entry = {
        mtimeMs: stat.mtimeMs,
        size: stat.size,
        raw,
        br: null,
        gzip: null,
        etag: `W/"${stat.size.toString(16)}-${Math.floor(stat.mtimeMs).toString(16)}"`,
      };
      if (staticCache.size >= STATIC_CACHE_LIMIT) staticCache.delete(staticCache.keys().next().value);
      staticCache.set(file, entry);
    }
    return entry;
  }

  function serveStatic(req, res, pathname) {
    if (req.method !== 'GET' && req.method !== 'HEAD') {
      return sendError(req, res, 405, '不支持的方法。', 'METHOD_NOT_ALLOWED', { Allow: 'GET, HEAD' });
    }
    let rel = pathname === '/' ? '/index.html' : pathname;
    if (rel.includes('\0')) return sendError(req, res, 400, '无效路径。', 'BAD_REQUEST');
    const abs = path.resolve(ROOT, `.${rel}`);
    if (!abs.startsWith(ROOT + path.sep) && abs !== ROOT) {
      return sendError(req, res, 403, '禁止访问。', 'FORBIDDEN');
    }
    let file = abs;
    if (!fs.existsSync(file) || fs.statSync(file).isDirectory()) {
      file = path.join(ROOT, 'index.html');
    }
    const ext = path.extname(file).toLowerCase();
    const type = MIME[ext] || 'application/octet-stream';
    const textual = TEXTUAL_TYPE.test(type);
    const entry = loadStatic(file);
    const baseHeaders = {
      'Content-Type': type,
      'Cache-Control': ext === '.html' || ext === '.js' || ext === '.css' ? 'no-cache' : 'public, max-age=3600',
      ETag: entry.etag,
      ...(textual ? { Vary: 'Accept-Encoding' } : {}),
      ...SECURITY_HEADERS,
    };
    if (req.headers['if-none-match'] === entry.etag) {
      res.writeHead(304, baseHeaders);
      return res.end();
    }
    let payload = entry.raw;
    let encoding = null;
    if (textual && entry.raw.length >= COMPRESS_MIN_BYTES) {
      encoding = pickEncoding(req);
      if (encoding === 'br') {
        if (!entry.br) entry.br = brotliCompressSync(entry.raw, BROTLI_OPTIONS);
        payload = entry.br;
      } else if (encoding === 'gzip') {
        if (!entry.gzip) entry.gzip = gzipSync(entry.raw, { level: 6 });
        payload = entry.gzip;
      } else {
        encoding = null;
      }
    }
    const headers = { ...baseHeaders };
    if (encoding) headers['Content-Encoding'] = encoding;
    headers['Content-Length'] = payload.length;
    res.writeHead(200, headers);
    res.end(req.method === 'HEAD' ? undefined : payload);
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
        return sendJson(req, res, 200, { ok: true, service: SERVICE_NAME });
      }
      if (pathname === '/api/v1/health') {
        return sendJson(req, res, 200, {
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
        return sendJson(req, res, 200, {
          service: SERVICE_NAME,
          version: VERSION,
          communityOrigin: SHUIYUAN_ORIGIN,
          featuredTag: FEATURED_TAG,
          authEnabled: true,
          cacheEnabled: true,
          rateLimit: { limit: RATE_LIMIT, windowSeconds: RATE_WINDOW_MS / 1000 },
        });
      }
      if (pathname.startsWith('/api/')) return sendError(req, res, 404, '接口不存在。', 'NOT_FOUND');
      return serveStatic(req, res, pathname);
    } catch (error) {
      console.error('[shuiyuan-flow]', error);
      if (!res.headersSent) sendError(req, res, 500, '服务暂时不可用，请稍后重试。', 'INTERNAL_ERROR');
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
