import { DEMO_CATEGORIES, DEMO_TAGS, DEMO_THREADS, DEMO_TOPICS } from './data.js';

const STORE_KEY = 'shuiyuan-flow-mobile-v1';
const SHUIYUAN_ORIGIN = 'https://shuiyuan.sjtu.edu.cn';
const SHUIYUAN_HOST = 'shuiyuan.sjtu.edu.cn';

export const store = {
  data: {
    theme: 'system',
    contentScale: 'standard', // standard | large | xlarge
    credential: null, // { key, clientId, username, boundAt }
    bookmarks: [],
    drafts: [],
    readMarks: {},
    scroll: {},
  },
  load() {
    try {
      const raw = localStorage.getItem(STORE_KEY);
      if (raw) Object.assign(this.data, JSON.parse(raw));
    } catch {
      // 损坏的本地数据不能阻塞启动
    }
    if (!Array.isArray(this.data.bookmarks)) this.data.bookmarks = [];
    if (!Array.isArray(this.data.drafts)) this.data.drafts = [];
    if (!this.data.readMarks || typeof this.data.readMarks !== 'object') this.data.readMarks = {};
    if (!this.data.scroll || typeof this.data.scroll !== 'object') this.data.scroll = {};
    if (!['standard', 'large', 'xlarge'].includes(this.data.contentScale)) this.data.contentScale = 'standard';
    return this.data;
  },
  save() {
    try {
      localStorage.setItem(STORE_KEY, JSON.stringify(this.data));
    } catch {
      // 隐私模式或存储已满时忽略
    }
  },
  get isLive() {
    return Boolean(this.data.credential?.key && this.data.credential?.clientId);
  },
  scope() {
    return this.isLive ? `live-${this.data.credential.username}` : 'demo';
  },
};
store.load();

export function applyTheme() {
  const mode = store.data.theme;
  const dark = mode === 'dark' || (mode === 'system' && matchMedia('(prefers-color-scheme: dark)').matches);
  document.documentElement.classList.toggle('dark', dark);
  const meta = document.querySelector('meta[name="theme-color"]');
  if (meta) meta.content = dark ? '#0e1719' : '#087f83';
}

/** 帖子正文字号倍率：标准 100% / 大 115% / 特大 130%，只作用于阅读器正文。 */
export const CONTENT_SCALES = { standard: 1, large: 1.15, xlarge: 1.3 };

export function applyContentScale() {
  const scale = CONTENT_SCALES[store.data.contentScale] ?? 1;
  document.documentElement.style.setProperty('--content-scale', String(scale));
}

export function toast(message) {
  const el = document.getElementById('toast');
  if (!el) return;
  el.textContent = message;
  el.classList.add('show');
  clearTimeout(toast._timer);
  toast._timer = setTimeout(() => el.classList.remove('show'), 2600);
}

export class ApiError extends Error {
  constructor(message, code = 'UNKNOWN', retryAfter = null) {
    super(message);
    this.name = 'ApiError';
    this.code = code;
    this.retryAfter = retryAfter;
  }
}

/** 启动时发现后端版本、限流与授权能力；失败时退回默认契约，不阻塞离线体验。 */
let serverConfig = {
  service: 'shuiyuan-flow-mobile',
  version: '1.3.0',
  communityOrigin: SHUIYUAN_ORIGIN,
  featuredTag: '精品',
  authEnabled: true,
  cacheEnabled: true,
  rateLimit: { limit: 20, windowSeconds: 60 },
};

export function serverConfigSnapshot() {
  return { ...serverConfig };
}

/** 兼容旧版 iOS Safari / 旧 Android WebView：没有 AbortSignal.timeout 时退回 AbortController。 */
function timeoutSignal(ms) {
  if (typeof AbortSignal !== 'undefined' && typeof AbortSignal.timeout === 'function') {
    return AbortSignal.timeout(ms);
  }
  const controller = new AbortController();
  setTimeout(() => controller.abort(), ms);
  return controller.signal;
}

export async function loadServerConfig() {
  try {
    const res = await fetch('/api/v1/config', { signal: timeoutSignal(6000) });
    if (res.ok) {
      const data = await res.json();
      if (data && typeof data === 'object') serverConfig = { ...serverConfig, ...data };
    }
  } catch {
    // 离线或旧版代理：保留默认契约
  }
  return serverConfigSnapshot();
}

async function fetchJson(url, options = {}) {
  let response;
  try {
    response = await fetch(url, { ...options, signal: timeoutSignal(18000) });
  } catch {
    throw new ApiError('无法连接服务，请检查网络后重试。', 'NETWORK_ERROR');
  }
  const text = await response.text().catch(() => '');
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    throw new ApiError('接口返回了无法识别的内容，请稍后重试。', 'INVALID_RESPONSE');
  }
  if (!response.ok) {
    const detail = Array.isArray(data?.errors)
      ? data.errors.join('；')
      : data?.error || `HTTP ${response.status}`;
    const code = data?.code || (response.status === 429 ? 'RATE_LIMITED' : `HTTP_${response.status}`);
    const retryAfter = data?.retryAfter ?? (Number(response.headers.get('Retry-After')) || null);
    if (response.status === 401 || response.status === 403) {
      throw new ApiError(`水源拒绝了此操作：${detail}。请检查授权或重新绑定。`, code, retryAfter);
    }
    if (response.status === 429) {
      throw new ApiError(detail || '请求过于频繁，请稍后再试。', code, retryAfter);
    }
    throw new ApiError(detail, code, retryAfter);
  }
  return data;
}

/** 真实社区请求：凭据仅保存在浏览器本地，服务端无状态转发、不落盘。 */
async function discourse(path, method = 'GET', body) {
  const cred = store.data.credential;
  if (!cred) throw new ApiError('尚未绑定水源账号。');
  const headers = {
    'X-Shuiyuan-Key': cred.key,
    'X-Shuiyuan-Client-Id': cred.clientId,
  };
  if (body !== undefined) headers['Content-Type'] = 'application/json';
  return fetchJson(`/api/discourse${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
}

export function avatarUrl(template, size = 96) {
  if (!template) return null;
  const filled = template.replace('{size}', String(size));
  if (filled.startsWith('/')) return `${SHUIYUAN_ORIGIN}${filled}`;
  return filled;
}

export function mediaUrl(url) {
  if (!url) return '';
  if (url.startsWith('/api/media?')) return url;
  try {
    const parsed = new URL(url, SHUIYUAN_ORIGIN);
    if (parsed.hostname !== SHUIYUAN_HOST) return parsed.toString();
    return `/api/media?url=${encodeURIComponent(parsed.toString())}`;
  } catch {
    return '';
  }
}

function rawTagsToNames(tags) {
  return (tags || [])
    .map((tag) => (typeof tag === 'string' ? tag : tag?.name || ''))
    .filter(Boolean);
}

function mapTopic(raw, users = new Map()) {
  const op = raw.posters?.find((p) => String(p.description || '').includes('Original Poster')) ?? raw.posters?.[0];
  const author = op?.user_id != null ? users.get(op.user_id) : null;
  return {
    id: raw.id,
    title: raw.title || raw.fancy_title || '(无标题)',
    excerpt: raw.excerpt || null,
    categoryId: raw.category_id ?? null,
    tags: rawTagsToNames(raw.tags),
    postsCount: raw.posts_count ?? 0,
    views: raw.views ?? null,
    likeCount: raw.like_count ?? null,
    createdAt: raw.created_at || '',
    lastPostedAt: raw.last_posted_at || null,
    pinned: Boolean(raw.pinned),
    closed: Boolean(raw.closed),
    bookmarked: Boolean(raw.bookmarked),
    archetype: raw.archetype || 'regular',
    authorUsername: author?.username || raw.last_poster_username || null,
    authorAvatarTemplate: author?.avatar_template || null,
  };
}

function usersMap(payload) {
  const map = new Map();
  for (const user of payload?.users || []) {
    if (user?.id != null) map.set(user.id, user);
  }
  return map;
}

function mapPost(raw) {
  const like = (raw.actions_summary || []).find((a) => a.id === 2);
  return {
    id: raw.id,
    postNumber: raw.post_number,
    username: raw.username || '匿名',
    name: raw.name || null,
    avatarTemplate: raw.avatar_template || null,
    createdAt: raw.created_at || '',
    cooked: raw.cooked || '',
    replyToPostNumber: raw.reply_to_post_number ?? null,
    likeCount: like?.count ?? null,
    liked: Boolean(like?.acted),
    yours: Boolean(raw.yours),
  };
}

function mapTopicList(payload) {
  const list = payload?.topic_list || {};
  const users = usersMap(payload);
  return {
    topics: (list.topics || []).map((raw) => mapTopic(raw, users)),
    moreUrl: list.more_topics_url || null,
  };
}

let structureCache = null;
let structureAt = 0;

export async function siteStructure() {
  if (!store.isLive) {
    return { categories: DEMO_CATEGORIES, tags: DEMO_TAGS, customEmoji: [] };
  }
  if (structureCache && Date.now() - structureAt < 10 * 60_000) return structureCache;
  const site = await discourse('/site.json');
  const categories = (site.categories || [])
    .filter((c) => c.slug !== 'uncategorized')
    .map((c) => ({
      id: c.id,
      name: c.name,
      slug: c.slug,
      color: typeof c.color === 'string' ? c.color : '808281',
      parentId: c.parent_category_id ?? null,
      topicCount: c.topic_count ?? null,
    }));
  const tags = (site.top_tags || []).map((t) => ({
    name: typeof t.name === 'string' ? t.name : String(t.id ?? ''),
    topicCount: t.topic_count ?? null,
  })).filter((t) => t.name);
  const customEmoji = (site.custom_emoji || []).map((e) => ({ name: e.name, url: e.url }))
    .filter((e) => e.name && e.url);
  structureCache = { categories, tags, customEmoji };
  structureAt = Date.now();
  return structureCache;
}

export async function verifyCredential(key, clientId) {
  const res = await fetch('/api/discourse/session/current.json', {
    headers: { 'X-Shuiyuan-Key': key, 'X-Shuiyuan-Client-Id': clientId },
    signal: timeoutSignal(15000),
  });
  const data = await res.json().catch(() => null);
  if (!res.ok) throw new ApiError(data?.errors?.join('；') || `密钥验证失败（HTTP ${res.status}）`);
  const username = data?.current_user?.username;
  if (!username) throw new ApiError('水源没有返回账号信息，请重新授权。');
  return { username, unreadNotifications: data.current_user.unread_notifications ?? 0 };
}

export async function startAuth() {
  return fetchJson('/api/auth/begin', { method: 'POST' });
}

export async function bindAuth(cipher) {
  return fetchJson('/api/auth/bind', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ cipher }),
  });
}

/**
 * 撤销 User API Key（POST /user-api-key/revoke，经同源代理转发）。
 * 403 / 404 视为密钥已失效，可安全清除本地凭据；网络错误、429 等其它失败抛出，
 * 由调用方保留本机凭据供稍后重试，避免留下无法撤销的休眠密钥。
 */
export async function revokeCredential(key, clientId) {
  let res;
  try {
    res = await fetch('/api/discourse/user-api-key/revoke', {
      method: 'POST',
      headers: { 'X-Shuiyuan-Key': key, 'X-Shuiyuan-Client-Id': clientId },
      signal: timeoutSignal(15000),
    });
  } catch {
    throw new ApiError('无法连接服务，请检查网络后重试；本机凭据已保留。', 'NETWORK_ERROR');
  }
  if (res.ok || res.status === 403 || res.status === 404) return;
  const data = await res.json().catch(() => null);
  const retryAfter = data?.retryAfter ?? (Number(res.headers.get('Retry-After')) || null);
  throw new ApiError(
    data?.error || `撤销授权失败（HTTP ${res.status}），本机凭据已保留，请稍后重试。`,
    data?.code || 'REVOKE_FAILED',
    retryAfter,
  );
}

const FEATURED_TAG = serverConfigSnapshot().featuredTag || '精品';

export async function listTopics({ feed = { kind: 'latest' }, moreUrl = null, page = 0 } = {}) {
  if (!store.isLive) {
    const pageSize = 6;
    let items = DEMO_TOPICS;
    if (feed.kind === 'newest') {
      items = [...items].sort((a, b) => Date.parse(b.createdAt) - Date.parse(a.createdAt));
    }
    if (feed.kind === 'category') items = items.filter((t) => t.categoryId === feed.categoryId);
    if (feed.kind === 'search') {
      const q = feed.query.trim().toLowerCase();
      items = items.filter((t) =>
        t.title.toLowerCase().includes(q) ||
        (t.excerpt || '').toLowerCase().includes(q) ||
        t.tags.some((tag) => tag.toLowerCase().includes(q)));
    }
    const slice = items.slice(page * pageSize, (page + 1) * pageSize);
    return {
      topics: slice,
      moreUrl: (page + 1) * pageSize < items.length ? `demo:${page + 1}` : null,
    };
  }
  if (feed.kind === 'search') {
    const q = encodeURIComponent(feed.query.trim());
    return mapTopicList(await discourse(`/search.json?q=${q}&page=${page + 1}`));
  }
  if (feed.kind === 'newest') {
    const url = new URL(moreUrl || '/latest.json', SHUIYUAN_ORIGIN);
    if (url.origin !== SHUIYUAN_ORIGIN || !['/latest', '/latest.json'].includes(url.pathname)) {
      throw new ApiError('新帖分页地址无效。');
    }
    url.searchParams.set('order', 'created');
    url.searchParams.set('ascending', 'false');
    const result = mapTopicList(await discourse('/latest.json' + url.search));
    if (result.moreUrl === moreUrl) result.moreUrl = null;
    return result;
  }
  if (moreUrl) {
    const parsed = new URL(moreUrl, SHUIYUAN_ORIGIN);
    if (parsed.origin !== SHUIYUAN_ORIGIN) throw new ApiError('分页地址无效。');
    return mapTopicList(await discourse(`${parsed.pathname.replace(/\.json$/, '')}.json${parsed.search}`));
  }
  if (feed.kind === 'featured') {
    return mapTopicList(await discourse(`/tag/${encodeURIComponent(FEATURED_TAG)}.json`));
  }
  if (feed.kind === 'tag') {
    return mapTopicList(await discourse(`/tag/${encodeURIComponent(feed.tag)}.json`));
  }
  if (feed.kind === 'category') {
    const structure = await siteStructure();
    const cat = structure.categories.find((c) => c.id === feed.categoryId);
    if (!cat) throw new ApiError('该分类不存在，请刷新后重试。');
    return mapTopicList(await discourse(`/c/${encodeURIComponent(cat.slug)}/${cat.id}.json`));
  }
  return mapTopicList(await discourse('/latest.json'));
}

export async function getThread(topicId, postNumber = null) {
  if (!store.isLive) {
    const thread = DEMO_THREADS[Number(topicId)];
    if (!thread) throw new ApiError('没有找到该话题。');
    // 深拷贝演示数据；不用 structuredClone，兼容旧版移动浏览器
    return JSON.parse(JSON.stringify(thread));
  }
  const path = postNumber ? `/t/${topicId}/${postNumber}.json` : `/t/${topicId}.json`;
  const raw = await discourse(path);
  return {
    id: raw.id,
    title: raw.title || raw.fancy_title || '(无标题)',
    categoryId: raw.category_id ?? null,
    tags: rawTagsToNames(raw.tags),
    postsCount: raw.posts_count ?? 0,
    highestPostNumber: raw.highest_post_number ?? raw.posts_count ?? 0,
    likeCount: raw.like_count ?? null,
    views: raw.views ?? null,
    createdAt: raw.created_at || '',
    lastPostedAt: raw.last_posted_at || null,
    closed: Boolean(raw.closed),
    archetype: raw.archetype || 'regular',
    bookmarked: Boolean(raw.bookmarked),
    stream: raw.post_stream?.stream || [],
    posts: (raw.post_stream?.posts || []).map(mapPost),
  };
}

/** 单次最多 100 个 post id：实测 200 个会被学校网关拦截。 */
export async function loadPosts(topicId, postIds) {
  if (!store.isLive) return [];
  const ids = postIds.slice(0, 100);
  const query = ids.map((id) => `post_ids[]=${id}`).join('&');
  const raw = await discourse(`/t/${topicId}/posts.json?${query}`);
  return (raw.post_stream?.posts || []).map(mapPost);
}

export async function createReply({ topicId = null, title = '', categoryId = null, raw, replyToPostNumber = null }) {
  if (!store.isLive) throw new ApiError('演示模式不向社区发帖，内容已保存在本地草稿。');
  const body = topicId
    ? { topic_id: topicId, raw, ...(replyToPostNumber ? { reply_to_post_number: replyToPostNumber } : {}) }
    : { title, category: String(categoryId), raw };
  return mapPost(await discourse('/posts.json', 'POST', body));
}

export async function setLiked(postId, liked) {
  if (!store.isLive) throw new ApiError('演示模式不发送点赞。');
  if (liked) {
    await discourse('/post_actions.json', 'POST', { id: postId, post_action_type_id: 2 });
  } else {
    await discourse(`/post_actions/${postId}.json?post_action_type_id=2`, 'DELETE');
  }
}

export async function listNotifications() {
  if (!store.isLive) return [];
  const raw = await discourse('/notifications.json?recent=true');
  return raw.notifications || [];
}

const ALLOWED_TAGS = new Set([
  'p', 'br', 'div', 'span', 'a', 'img', 'video', 'audio', 'source', 'ul', 'ol', 'li',
  'blockquote', 'aside', 'details', 'summary', 'pre', 'code', 'h1', 'h2', 'h3', 'h4',
  'h5', 'h6', 'hr', 'table', 'thead', 'tbody', 'tr', 'th', 'td', 'small', 'strong',
  'em', 'b', 'i', 'u', 's', 'sup', 'sub', 'section', 'figure', 'figcaption', 'dl',
  'dt', 'dd', 'center', 'mark', 'kbd', 'mark', 'ul',
]);
const ALLOWED_ATTRS = new Set([
  'href', 'src', 'alt', 'title', 'class', 'loading', 'controls', 'poster', 'width',
  'height', 'colspan', 'rowspan', 'start', 'data-topic', 'data-zoom',
]);
const DROP_SUBTREES = new Set(['script', 'style', 'iframe', 'object', 'embed', 'form', 'svg', 'canvas']);

export function sanitizeCooked(html, customEmoji = []) {
  const doc = new DOMParser().parseFromString(html || '', 'text/html');
  const emojiMap = new Map(customEmoji.map((e) => [e.name, e.url]));
  const walk = (node) => {
    for (const child of Array.from(node.children)) {
      const tag = child.tagName.toLowerCase();
      if (DROP_SUBTREES.has(tag)) {
        child.remove();
        continue;
      }
      if (!ALLOWED_TAGS.has(tag)) {
        // 未知容器解包，保留其文本与合法子节点
        child.replaceWith(...Array.from(child.childNodes));
        continue;
      }
      for (const attr of Array.from(child.attributes)) {
        if (!ALLOWED_ATTRS.has(attr.name) || /^on/i.test(attr.name)) {
          child.removeAttribute(attr.name);
        }
      }
      for (const attr of Array.from(child.attributes)) {
        const value = attr.value.trim();
        if ((attr.name === 'href' || attr.name === 'src') && /^(javascript|data|vbscript):/i.test(value)) {
          child.removeAttribute(attr.name);
        }
      }
      if (tag === 'a') {
        const href = child.getAttribute('href') || '';
        const topicMatch = href.match(/^https?:\/\/shuiyuan\.sjtu\.edu\.cn\/t\/(?:[^/]+\/)?(\d+)/);
        if (topicMatch) child.dataset.topic = topicMatch[1];
        if (href.startsWith('/t/')) {
          const m = href.match(/^\/t\/(?:[^/]+\/)?(\d+)/);
          if (m) child.dataset.topic = m[1];
        }
        if (child.querySelector('img') && href) child.dataset.zoom = mediaUrl(href);
      }
      if (tag === 'img') {
        child.loading = 'lazy';
        child.referrerPolicy = 'no-referrer';
        const src = child.getAttribute('src');
        if (src) child.setAttribute('src', mediaUrl(src));
      }
      if (tag === 'source' || tag === 'video' || tag === 'audio') {
        const src = child.getAttribute('src');
        if (src) child.setAttribute('src', mediaUrl(src));
      }
      walk(child);
    }
    const replaceEmoji = (textNode) => {
      if (!emojiMap.size || !textNode.nodeValue.includes(':')) return;
      const parts = textNode.nodeValue.split(/(:[a-zA-Z0-9_+-]+:)/g);
      if (parts.length < 2) return;
      const frag = doc.createDocumentFragment();
      for (const part of parts) {
        const name = part.slice(1, -1);
        if (part.startsWith(':') && part.endsWith(':') && emojiMap.has(name)) {
          const img = doc.createElement('img');
          img.className = 'emoji';
          img.alt = part;
          img.src = mediaUrl(emojiMap.get(name));
          frag.appendChild(img);
        } else {
          frag.appendChild(doc.createTextNode(part));
        }
      }
      textNode.replaceWith(frag);
    };
    for (const child of Array.from(node.childNodes)) {
      if (child.nodeType === 3) replaceEmoji(child);
    }
  };
  walk(doc.body);
  // 引用摘要里站点会把 HTML 转义成文字并截断，去掉残片，换成指向原楼层的链接
  for (const quote of doc.querySelectorAll('aside.quote')) {
    quote.querySelector('.quote-controls')?.remove();
    const source = quote.querySelector('.title a[href]')?.getAttribute('href');
    const block = quote.querySelector('blockquote');
    const walker = doc.createTreeWalker(block || quote, NodeFilter.SHOW_TEXT);
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const start = node.data.search(/<[a-z][a-z0-9]*\s+[a-z-]+=/i);
      if (start < 0) continue;
      node.data = node.data.slice(0, start).trimEnd();
      const link = doc.createElement('a');
      link.textContent = '引用内容未完整显示，查看原楼层';
      if (source) link.href = source;
      node.after(link);
      break;
    }
  }
  for (const img of doc.querySelectorAll('img')) {
    if (!img.getAttribute('src')) {
      const fallback = doc.createElement('span');
      fallback.className = 'img-fallback';
      fallback.textContent = img.alt || '图片不可用';
      img.replaceWith(fallback);
    }
  }
  return doc.body.innerHTML;
}
