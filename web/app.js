import {
  ApiError,
  applyContentScale,
  applyTheme,
  avatarUrl,
  bindAuth,
  createReply,
  getThread,
  listTopics,
  loadPosts,
  loadServerConfig,
  mediaUrl,
  revokeCredential,
  serverConfigSnapshot,
  sanitizeCooked,
  setLiked,
  siteStructure,
  startAuth,
  store,
  toast,
  verifyCredential,
} from './api.js';

const SHUIYUAN_ORIGIN = 'https://shuiyuan.sjtu.edu.cn';

const ICONS = {
  water: '<path d="M12 2.5c3.6 4.5 6.5 8.1 6.5 11.6a6.5 6.5 0 1 1-13 0C5.5 10.6 8.4 7 12 2.5Z"/>',
  compass: '<circle cx="12" cy="12" r="9"/><path d="m15.6 8.4-2.1 5.1-5.1 2.1 2.1-5.1 5.1-2.1Z"/>',
  bookmark: '<path d="M6 3.5h12v17l-6-4-6 4v-17Z"/>',
  edit: '<path d="M4 20h4l10.5-10.5a2.1 2.1 0 0 0-3-3L5 17v3Z"/><path d="m13.5 6.5 4 4"/>',
  tune: '<path d="M4 7h16M4 12h16M4 17h16"/><circle cx="9" cy="7" r="2"/><circle cx="15" cy="12" r="2"/><circle cx="10" cy="17" r="2"/>',
  search: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.8-3.8"/>',
  close: '<path d="M6 6l12 12M18 6 6 18"/>',
  back: '<path d="m15 5-7 7 7 7"/>',
  sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2m0 16v2M4.9 4.9l1.4 1.4m11.4 11.4 1.4 1.4M2 12h2m16 0h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
  moon: '<path d="M20 14.5A8.5 8.5 0 0 1 9.5 4 8.5 8.5 0 1 0 20 14.5Z"/>',
  pin: '<path d="M9 3h6l-1 6 3 3v2H7v-2l3-3-1-6Zm3 14v4"/>',
  chat: '<path d="M20 15a3 3 0 0 1-3 3H8l-4 3V6a3 3 0 0 1 3-3h10a3 3 0 0 1 3 3v9Z"/>',
  eye: '<path d="M2 12s3.6-6 10-6 10 6 10 6-3.6 6-10 6-10-6-10-6Z"/><circle cx="12" cy="12" r="2.5"/>',
  heart: '<path d="M12 20s-7.5-4.7-7.5-10a4.2 4.2 0 0 1 7.5-2.6A4.2 4.2 0 0 1 19.5 10c0 5.3-7.5 10-7.5 10Z"/>',
  quote: '<path d="M7 7H4v6h4v4h4v-8H7V7Zm10 0h-3v6h4v4h4v-8h-5V7Z"/>',
  reply: '<path d="M9 10 4 15l5 5"/><path d="M4 15h10a6 6 0 0 0 6-6V5"/>',
  external: '<path d="M14 4h6v6"/><path d="m20 4-9 9"/><path d="M18 14v5H5V6h5"/>',
  plus: '<path d="M12 5v14M5 12h14"/>',
  wifiOff: '<path d="M3 3l18 18"/><path d="M8.5 16.5a5 5 0 0 1 7 0M5 12.9a10 10 0 0 1 4-2.4M19 12.9a10 10 0 0 0-2-1.3M12 20h.01"/>',
  inbox: '<path d="M4 13h4l2 3h4l2-3h4v7H4v-7Z"/><path d="M4 13 6 4h12l2 9"/>',
  link: '<path d="M10 14a4 4 0 0 0 6 .5l2-2a4 4 0 0 0-5.7-5.7L11.5 8"/><path d="M14 10a4 4 0 0 0-6-.5l-2 2a4 4 0 0 0 5.7 5.7L12.5 16"/>',
  check: '<path d="m5 12 4 4L19 6"/>',
  logout: '<path d="M10 4H6a2 2 0 0 0-2 2v12a2 2 0 0 0 2 2h4"/><path d="M16 16l4-4-4-4M20 12H9"/>',
  refresh: '<path d="M20 12a8 8 0 1 1-2.3-5.7"/><path d="M20 4v5h-5"/>',
  bell: '<path d="M18 9a6 6 0 0 0-12 0c0 6-2 7-2 7h16s-2-1-2-7ZM10 20h4"/>',
};

function icon(name, cls = '') {
  return `<svg class="${cls}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[name] || ''}</svg>`;
}

function esc(value) {
  return String(value ?? '').replace(/[&<>"']/g, (c) => ({
    '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;',
  }[c]));
}

function formatCount(value) {
  if (value === null || value === undefined) return '';
  if (value >= 10000) return `${(value / 10000).toFixed(1).replace(/\.0$/, '')} 万`;
  return Number(value).toLocaleString('en-US');
}

function formatDate(iso) {
  if (!iso) return '';
  const date = new Date(iso);
  if (Number.isNaN(date.getTime())) return '';
  const now = new Date();
  const age = now.getTime() - date.getTime();
  if (age >= 0 && age < 2 * 3600_000) {
    const minutes = Math.floor(age / 60000);
    if (minutes < 1) return '刚刚';
    if (minutes < 60) return `${minutes} 分钟前`;
    return `${Math.floor(minutes / 60)} 小时前`;
  }
  const sameDay = (a, b) => a.toDateString() === b.toDateString();
  const time = `${String(date.getHours()).padStart(2, '0')}:${String(date.getMinutes()).padStart(2, '0')}`;
  if (sameDay(date, now)) return `今天 ${time}`;
  const yesterday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - 1);
  if (sameDay(date, yesterday)) return `昨天 ${time}`;
  const monthDay = `${date.getMonth() + 1}月${date.getDate()}日`;
  return date.getFullYear() === now.getFullYear() ? monthDay : `${date.getFullYear()}年${monthDay}`;
}

function tagColor(name) {
  let hash = 0;
  for (let i = 0; i < name.length; i += 1) hash = (hash * 31 + name.charCodeAt(i)) | 0;
  return `hsl(${Math.abs(hash) % 360} 62% 52%)`;
}

const TABS = [
  { key: 'feed', label: '发现', icon: 'compass' },
  { key: 'bookmarks', label: '收藏', icon: 'bookmark' },
  { key: 'drafts', label: '草稿', icon: 'edit' },
  { key: 'settings', label: '设置', icon: 'tune' },
];

const ui = {
  tab: 'feed',
  feed: { kind: 'latest' },
  categoryId: null,
  query: '',
  topics: [],
  moreUrl: null,
  page: 0,
  generation: 0,
  loading: false,
  loadingMore: false,
  error: null,
  errorStale: false,
  structure: { categories: [], tags: [], customEmoji: [] },
  structureReady: false,
  reader: null,
  searchTimer: null,
};

const els = {
  main: document.getElementById('mainScroll'),
  page: document.getElementById('pageHost'),
  topbar: document.getElementById('topbar'),
  tabbar: document.getElementById('tabbar'),
  sideNav: document.getElementById('sideNav'),
  contextRail: document.getElementById('contextRail'),
  reader: document.getElementById('reader'),
  modal: document.getElementById('modalLayer'),
  pull: document.getElementById('pullIndicator'),
  pullText: document.getElementById('pullText'),
};

function saveScroll(key) {
  store.data.scroll[key || ui.tab] = els.main.scrollTop;
  store.save();
}
function restoreScroll(key) {
  els.main.scrollTop = store.data.scroll[key || ui.tab] || 0;
}

function currentCategory(id) {
  return ui.structure.categories.find((c) => c.id === id) || null;
}

function avatarHtml(username, template, size = 36) {
  const url = avatarUrl(template, size * 2);
  if (url) return `<img class="avatar" src="${esc(mediaUrl(url))}" alt="" loading="lazy" referrerPolicy="no-referrer">`;
  const initial = (username || '?').trim().charAt(0).toUpperCase();
  return `<span class="avatar" aria-hidden="true">${esc(initial)}</span>`;
}

function topicCardHtml(topic) {
  const cat = currentCategory(topic.categoryId);
  const catColor = cat ? `#${cat.color}` : '#71888c';
  const catName = cat?.name || (topic.archetype === 'private_message' ? '私信' : '未分类');
  const saved = store.data.bookmarks.some((b) => b.id === topic.id);
  const readAt = store.data.readMarks[topic.id] || 0;
  const last = Date.parse(topic.lastPostedAt || topic.createdAt || '') || 0;
  const unread = topic.id && last > readAt && !topic.bookmarked;
  return `<article class="topic-card ${topic.pinned ? 'pinned' : ''}" data-action="open-topic" data-id="${topic.id}" role="button" tabindex="0">
    ${avatarHtml(topic.authorUsername, topic.authorAvatarTemplate)}
    <div class="topic-main">
      <div class="topic-title-line">
        ${topic.pinned ? '<span class="badge-pin">置顶</span>' : ''}
        <h3 class="topic-title ${unread ? 'unread' : ''}">${esc(topic.title)}</h3>
      </div>
      ${ui.feed.kind === 'search' && topic.excerpt ? `<p class="topic-excerpt">${esc(topic.excerpt.replace(/<[^>]+>/g, ''))}</p>` : ''}
      <div class="topic-meta">
        <span class="cat-tag"><i class="cat-dot" style="background:${esc(catColor)}"></i>${esc(catName)}</span>
        ${topic.authorUsername ? `<span>${esc(topic.authorUsername)}</span>` : ''}
        ${topic.tags.slice(0, 2).map((tag) => `<span class="tag-pill"><i class="cat-dot" style="background:${tagColor(tag)}"></i>${esc(tag)}</span>`).join('')}
        <span class="meta-right">
          <span class="meta-item" title="回复">${icon('chat')}${formatCount(Math.max(topic.postsCount - 1, 0))}</span>
          <span>${formatDate(ui.feed.kind === 'newest' ? topic.createdAt : topic.lastPostedAt || topic.createdAt)}</span>
        </span>
      </div>
    </div>
    <button class="bookmark-mini ${saved ? 'on' : ''}" data-action="toggle-bookmark" data-id="${topic.id}" aria-label="${saved ? '取消收藏' : '收藏话题'}">
      ${icon('bookmark', saved ? 'fill-current' : '')}
    </button>
  </article>`;
}

function emptyHtml(title, desc, actionLabel, action) {
  return `<div class="empty">${icon('inbox')}<h3>${esc(title)}</h3><p>${esc(desc)}</p>${action ? `<button class="btn sm" data-action="${action}">${esc(actionLabel)}</button>` : ''}</div>`;
}

function errorHtml(message, stale = false) {
  return `<div class="error-box">${icon('wifiOff')}<h3>加载遇到问题</h3><p>${esc(message)}</p>${stale ? '<p style="color:var(--ink-3)">下方显示的仍是上一次成功加载的内容</p>' : ''}<button class="btn sm primary" data-action="retry">重试</button></div>`;
}

function renderShell() {
  const live = store.isLive;
  const status = live ? `@${store.data.credential.username}` : '离线体验';
  els.topbar.innerHTML = `
    <div class="brand">
      <div class="brand-mark">${icon('water')}</div>
      <div><div class="brand-title">源流</div><div class="brand-sub">SHUIYUAN FLOW</div></div>
    </div>
    <button class="status-chip ${live ? 'live' : ''}" data-action="goto-settings" title="连接设置">
      <i class="status-dot"></i><span>${esc(status)}</span>
    </button>
    <button class="icon-btn" data-action="toggle-theme" aria-label="切换主题" title="切换主题">${icon(store.data.theme === 'dark' ? 'sun' : 'moon')}</button>
  `;
  const navHtml = TABS.map((t) => `<button class="tab-btn ${ui.tab === t.key ? 'active' : ''}" data-action="switch-tab" data-tab="${t.key}">
    ${icon(t.icon)}<span>${t.label}</span>
  </button>`).join('');
  els.tabbar.innerHTML = navHtml;
  els.sideNav.innerHTML = `<div class="side-brand"><div class="brand-mark">${icon('water')}</div><div><div class="brand-title">源流</div><div class="brand-sub">SHUIYUAN FLOW</div></div></div>${navHtml}`;
}

function renderRail() {
  const cats = ui.structure.categories.slice(0, 10);
  els.contextRail.innerHTML = `
    <p class="rail-title">分区导航</p>
    <div class="rail-list">
      <button class="chip ${ui.categoryId === null && ui.feed.kind === 'latest' ? 'active' : ''}" data-action="select-category" data-id="">全部</button>
      ${cats.map((c) => `<button class="chip ${ui.categoryId === c.id ? 'active' : ''}" data-action="select-category" data-id="${c.id}"><i class="dot" style="background:#${esc(c.color)}"></i>${esc(c.name)}</button>`).join('')}
    </div>
    <p class="rail-title">热门标签</p>
    <div class="rail-list">${ui.structure.tags.slice(0, 12).map((t) => `<button class="chip" data-action="select-tag" data-tag="${esc(t.name)}"># ${esc(t.name)}</button>`).join('')}</div>
    <p class="rail-title">关于源流</p>
    <p class="rail-note">参考 Dela 的水源社区协议与 shuiyuan-flow 的跨平台阅读设计，手机浏览器即可使用。凭据仅保存在本机，代理不缓存帖子与密钥。</p>
  `;
}

function chipsHtml() {
  return [
    `<button class="chip ${ui.categoryId === null && ui.feed.kind === 'latest' ? 'active' : ''}" data-action="select-category" data-id="">全部话题</button>`,
    `<button class="chip ${ui.feed.kind === 'newest' ? 'active' : ''}" data-action="select-newest">最新发布</button>`,
    `<button class="chip ${ui.feed.kind === 'featured' ? 'active' : ''}" data-action="select-featured">精品</button>`,
    ...ui.structure.categories.map((c) => `<button class="chip ${ui.categoryId === c.id ? 'active' : ''}" data-action="select-category" data-id="${c.id}"><i class="dot" style="background:#${esc(c.color)}"></i>${esc(c.name)}</button>`),
  ].join('');
}

function feedToolsHtml() {
  return `<div class="feed-tools">
    <div class="search-box">${icon('search')}
      <input id="searchInput" type="search" placeholder="搜索话题、标签与答案" value="${esc(ui.query)}" autocomplete="off" autocorrect="off" spellcheck="false" enterkeyhint="search" aria-label="搜索话题">
      <button class="search-clear" data-action="clear-search" aria-label="清空搜索" ${ui.query ? '' : 'hidden'}>${icon('close')}</button>
    </div>
    <div class="chip-row">${chipsHtml()}</div>
  </div>`;
}

async function loadFeed({ more = false, silent = false } = {}) {
  if (ui.loading || ui.loadingMore) return;
  if (more && !ui.moreUrl) return;
  const token = ++ui.generation;
  ui.error = null;
  ui.errorStale = false;
  if (more) ui.loadingMore = true;
  else ui.loading = true;
  if (!silent) renderFeedList();
  try {
    const result = await listTopics({
      feed: ui.feed,
      moreUrl: more ? ui.moreUrl : null,
      page: more ? ui.page + 1 : 0,
    });
    if (token !== ui.generation) return;
    ui.topics = more
      ? [...ui.topics, ...result.topics.filter((t) => !ui.topics.some((old) => old.id === t.id))]
      : result.topics;
    ui.moreUrl = result.moreUrl;
    ui.page = more ? ui.page + 1 : 0;
  } catch (error) {
    if (token !== ui.generation) return;
    ui.error = error.message || String(error);
    // 新查询失败时清空旧结果，避免把上一次搜索的内容误认为本次结果
    if (!more || ui.topics.length === 0) {
      ui.topics = [];
      ui.moreUrl = null;
    } else {
      ui.errorStale = true;
    }
  } finally {
    if (token === ui.generation) {
      ui.loading = false;
      ui.loadingMore = false;
      renderFeedList();
    }
  }
}

/** 只刷新列表区域：搜索框与分类标签保持不动，输入时不会丢焦点、不会收起手机键盘。 */
function renderFeedList() {
  const host = document.getElementById('feedBody');
  if (host) host.innerHTML = feedListHtml();
}

function feedListHtml() {
  if (ui.topics.length === 0 && !ui.error && (ui.loading || !ui.structureReady)) {
    return `<div class="loading-row"><span class="spinner"></span>${ui.structureReady ? '正在加载话题…' : '正在准备…'}</div>`;
  }
  const hero = !store.isLive && !ui.query && ui.categoryId === null && ui.feed.kind === 'latest'
    ? `<div class="hero">
        <h2>让交流，自然发生。</h2>
        <p>当前为虚构演示内容。可在「设置」中连接你的水源账号，直接在手机上阅读真实社区。</p>
        <div class="hero-actions">
          <button class="btn primary sm" data-action="goto-settings">${icon('link')}连接水源社区</button>
          <button class="btn ghost sm" data-action="compose">${icon('edit')}写点什么</button>
        </div>
      </div>`
    : '';
  const error = ui.error ? errorHtml(ui.error, ui.errorStale) : '';
  const list = ui.topics.map(topicCardHtml).join('');
  const empty = !ui.loading && !ui.error && ui.topics.length === 0
    ? emptyHtml('没有找到相关话题', '试试其他关键词或切换分类。', '查看全部话题', 'reset-feed')
    : '';
  const more = ui.moreUrl && ui.topics.length > 0
    ? `<button class="load-more" data-action="load-more">${ui.loadingMore ? '<span class="spinner"></span>正在加载…' : '加载更多话题'}</button>`
    : '';
  return `${hero}${error}${list}${empty}${more}`;
}

function feedBodyHtml() {
  return `${feedToolsHtml()}<div id="feedBody">${feedListHtml()}</div>`;
}

/** 同步搜索框、清空按钮与分类标签的选中态（不重建输入框本身）。 */
function syncFeedTools() {
  const input = document.getElementById('searchInput');
  if (input) {
    if (input.value !== ui.query) input.value = ui.query;
    const clear = document.querySelector('.search-clear');
    if (clear) clear.hidden = !ui.query;
  }
  const chips = document.querySelector('.chip-row');
  if (chips) chips.innerHTML = chipsHtml();
}

/** 从任意入口切换/重置 Feed 条件：必要时先切回发现页，再同步工具条。 */
function applyFeedChange({ top = true } = {}) {
  ui.generation++;
  ui.loading = ui.loadingMore = false;
  ui.topics = [];
  ui.moreUrl = null;
  ui.page = 0;
  if (ui.tab !== 'feed') {
    saveScroll(ui.tab);
    ui.tab = 'feed';
    renderMain();
  } else {
    syncFeedTools();
  }
  if (top) els.main.scrollTop = 0;
}

function bookmarksHtml() {
  const items = store.data.bookmarks;
  if (!items.length) return emptyHtml('还没有收藏', '在话题列表或阅读页点收藏，稍后就能在这里继续读。', '去发现话题', 'switch-tab-feed');
  return `<div class="section-head"><h2>我的收藏</h2><small>${items.length} 条 · 保存在本机</small></div>${items.map(topicCardHtml).join('')}`;
}

function draftsHtml() {
  const items = store.data.drafts;
  return `<div class="section-head"><h2>本地草稿</h2><small>${items.length} 篇</small></div>
    <button class="btn primary" style="width:100%;margin-bottom:12px" data-action="compose">${icon('plus')}写点什么</button>
    ${items.length === 0 ? emptyHtml('暂无草稿', '写帖子或回复时会自动保存到本机，重启后仍可继续编辑。') : items.map((d) => `
      <div class="panel-card" data-action="edit-draft" data-id="${esc(d.id)}" role="button" tabindex="0">
        <h3>${esc(d.title || (d.topicId ? `回复话题 #${d.topicId}` : '未命名草稿'))}</h3>
        <p>${esc((d.body || '').slice(0, 120))}${(d.body || '').length > 120 ? '…' : ''}</p>
        <div class="topic-meta"><span>${formatDate(d.updatedAt)}</span><span class="meta-right"><button class="btn sm ghost" data-action="delete-draft" data-id="${esc(d.id)}">删除</button></span></div>
      </div>`).join('')}`;
}

function settingsHtml() {
  const cred = store.data.credential;
  return `<div class="section-head"><h2>设置</h2></div>
    <div class="panel-card">
      <h3>${cred ? `已连接 · @${esc(cred.username)}` : '离线体验模式'}</h3>
      <p>${cred
        ? '授权密钥仅保存在当前设备浏览器，服务端只做无状态转发。'
        : '当前展示虚构演示内容。连接水源账号后，即可在手机上阅读与互动。'}</p>
      <div class="hero-actions">
        ${cred
          ? `<button class="btn ghost sm" data-action="open-auth">${icon('refresh')}重新授权</button>
             <button class="btn ghost sm" data-action="disconnect">${icon('logout')}断开连接</button>`
          : `<button class="btn primary sm" data-action="open-auth">${icon('link')}登录并授权</button>`}
        <button class="btn ghost sm" data-action="open-settings-live">手动填入密钥</button>
      </div>
    </div>
    <div class="panel-card">
      <div class="setting-row"><div class="grow"><b>外观主题</b><small>跟随系统或手动选择</small></div>
        <div class="segmented">
          ${[['system', '跟随'], ['light', '浅色'], ['dark', '深色']].map(([k, label]) =>
            `<button class="${store.data.theme === k ? 'active' : ''}" data-action="set-theme" data-theme="${k}">${label}</button>`).join('')}
        </div>
      </div>
      <div class="setting-row"><div class="grow"><b>内容字号</b><small>只调整帖子正文，标准 / 大 / 特大</small></div>
        <div class="segmented">
          ${[['standard', '标准'], ['large', '大'], ['xlarge', '特大']].map(([k, label]) =>
            `<button class="${store.data.contentScale === k ? 'active' : ''}" data-action="set-content-scale" data-scale="${k}">${label}</button>`).join('')}
        </div>
      </div>
      <div class="setting-row"><div class="grow"><b>阅读位置</b><small>切换标签或返回时自动保留</small></div>${icon('check')}</div>
      <div class="setting-row"><div class="grow"><b>草稿与收藏</b><small>保存在当前设备，不上传</small></div>${icon('check')}</div>
    </div>
    <div class="panel-card">
      <h3>服务与协议</h3>
      <div class="setting-row"><div class="grow"><b>同源代理</b><small>版本 ${esc(serverConfigSnapshot().version)} · 额度 ${serverConfigSnapshot().rateLimit?.limit ?? 20} 次/60 秒</small></div>${icon('check')}</div>
      <div class="setting-row"><div class="grow"><b>安全缓存</b><small>公开 GET 短期内存缓存，私有接口不缓存</small></div>${icon('check')}</div>
    </div>
    <div class="panel-card">
      <h3>隐私与许可</h3>
      <p>不收集密码，不记录浏览轨迹，代理服务不落盘保存密钥与帖子。真实社区接入需遵守水源社区协议与站方许可；账号密钥由用户在站点授权页自行生成。</p>
      <div class="callout">本应用为社区非官方客户端，与上海交通大学及水源站方无隶属关系。</div>
    </div>
  `;
}

function renderMain(preserveScroll = false) {
  const scroll = preserveScroll ? els.main.scrollTop : null;
  els.page.innerHTML = `<div class="page">${
    ui.tab === 'feed' ? feedBodyHtml()
      : ui.tab === 'bookmarks' ? bookmarksHtml()
      : ui.tab === 'drafts' ? draftsHtml()
      : settingsHtml()
  }</div>`;
  if (scroll !== null) els.main.scrollTop = scroll;
  renderShell();
  if (ui.tab === 'feed') bindSearchInput();
}

function bindSearchInput() {
  const input = document.getElementById('searchInput');
  if (!input) return;
  let composing = false;
  const applySearch = (immediate = false) => {
    clearTimeout(ui.searchTimer);
    const run = () => {
      const nextQuery = input.value.trim();
      ui.query = nextQuery;
      ui.categoryId = null;
      ui.feed = ui.query ? { kind: 'search', query: ui.query } : { kind: 'latest' };
      syncFeedTools();
      loadFeed();
    };
    if (immediate) run();
    else ui.searchTimer = setTimeout(run, 320);
  };
  // 中文/日文输入法组合输入期间不触发搜索，等上屏后再请求
  input.addEventListener('compositionstart', () => { composing = true; });
  input.addEventListener('compositionend', () => {
    composing = false;
    applySearch();
  });
  input.addEventListener('input', () => {
    const clear = document.querySelector('.search-clear');
    if (clear) clear.hidden = !input.value;
    if (composing) return;
    if (!input.value.trim()) {
      applySearch(true);
      return;
    }
    applySearch();
  });
  input.addEventListener('keydown', (event) => {
    if (event.key === 'Enter' && !event.isComposing) {
      event.preventDefault();
      input.blur();
      applySearch(true);
    }
  });
}

async function initStructure() {
  try {
    ui.structure = await siteStructure();
    renderRail();
  } catch (error) {
    toast(error.message || '站点分类加载失败');
  } finally {
    ui.structureReady = true;
  }
  if (ui.tab === 'feed') syncFeedTools();
}

function switchTab(tab) {
  if (ui.tab === tab) {
    els.main.scrollTo({ top: 0, behavior: 'smooth' });
    return;
  }
  saveScroll(ui.tab);
  ui.tab = tab;
  renderMain();
  restoreScroll(ui.tab);
}

/* ---------------- 阅读器 ---------------- */

function postHtml(post, thread) {
  const saved = store.data.drafts.some((d) => d.id === `reply-${thread.id}-${post.postNumber}`);
  return `<article class="post-card" data-post-number="${post.postNumber}" id="post-${post.id}">
    <div class="post-head">
      ${avatarHtml(post.username, post.avatarTemplate, 36)}
      <div class="post-author"><b>${esc(post.name || post.username)}</b><small>${formatDate(post.createdAt)}</small></div>
      <span class="floor-num">#${post.postNumber}</span>
    </div>
    <div class="cooked">${sanitizeCooked(post.cooked, ui.structure.customEmoji)}</div>
    <footer class="post-actions">
      <button class="post-action ${post.liked ? 'liked' : ''}" data-action="like-post" data-id="${post.id}" title="${post.liked ? '已喜爱（取消需到水源网页端）' : '喜爱'}">
        ${icon('heart', post.liked ? 'fill-current' : '')}${post.likeCount ? formatCount(post.likeCount) : ''}
      </button>
      <button class="post-action" data-action="quote-post" data-id="${post.id}" data-floor="${post.postNumber}" data-username="${esc(post.username)}" title="引用">${icon('quote')}</button>
      <button class="post-action" data-action="reply-post" data-floor="${post.postNumber}" title="回复">${icon('reply')}回复</button>
      ${saved ? `<button class="post-action" data-action="resume-reply" data-floor="${post.postNumber}">草稿</button>` : ''}
    </footer>
  </article>`;
}

function renderReader(preserveScroll = false) {
  const r = ui.reader;
  if (!r) {
    els.reader.hidden = true;
    els.reader.innerHTML = '';
    return;
  }
  els.reader.hidden = false;
  const thread = r.thread;
  const scrollTop = preserveScroll ? els.reader.querySelector('.reader-scroll')?.scrollTop : null;
  const cat = currentCategory(thread?.categoryId);
  const saved = store.data.bookmarks.some((b) => b.id === r.topicId);
  if (!thread) {
    els.reader.innerHTML = `<header class="reader-header"><button class="icon-btn" data-action="close-reader">${icon('back')}</button><div class="reader-title">正在加载…</div></header>
      <div class="reader-scroll"><div class="reader-inner"><div class="loading-row"><span class="spinner"></span>正在打开话题…</div></div></div>`;
    return;
  }
  const stream = thread.stream || [];
  const loadedNumbers = thread.posts.map((p) => p.postNumber);
  const firstLoaded = Math.min(...loadedNumbers);
  const lastLoaded = Math.max(...loadedNumbers);
  const hasBefore = stream.length > 0 && stream.indexOf(thread.posts[0]?.id) > 0;
  const hasAfter = stream.length > 0 && stream.indexOf(thread.posts[thread.posts.length - 1]?.id) < stream.length - 1;
  els.reader.innerHTML = `
    <header class="reader-header">
      <button class="icon-btn" data-action="close-reader" aria-label="返回">${icon('back')}</button>
      <div class="reader-title">${esc(thread.title)}</div>
      <button class="icon-btn ${saved ? 'accent' : ''}" data-action="toggle-bookmark" data-id="${thread.id}" aria-label="收藏">${icon('bookmark', saved ? 'fill-current' : '')}</button>
      <button class="icon-btn" data-action="open-original" data-id="${thread.id}" aria-label="在水源打开原帖" title="在水源打开原帖">${icon('external')}</button>
    </header>
    <div class="reader-scroll" id="readerScroll">
      <div class="reader-inner">
        <div class="thread-head">
          <div class="topic-meta" style="margin:0">
            ${cat ? `<span class="cat-tag"><i class="cat-dot" style="background:#${esc(cat.color)}"></i>${esc(cat.name)}</span>` : ''}
            ${thread.tags.slice(0, 4).map((tag) => `<span class="tag-pill"># ${esc(tag)}</span>`).join('')}
          </div>
          <h1>${esc(thread.title)}</h1>
          <div class="thread-stats">
            <span>${formatCount(thread.postsCount)} 楼</span><span>${formatCount(thread.views)} 浏览</span>
            <span>${formatCount(thread.likeCount)} 喜爱</span><span>${formatDate(thread.createdAt)}</span>
          </div>
        </div>
        ${r.error ? errorHtml(r.error) : ''}
        ${hasBefore ? `<button class="load-more" data-action="load-before">↑ 加载更早楼层</button>` : ''}
        ${thread.posts.map((p) => postHtml(p, thread)).join('')}
        ${hasAfter ? `<button class="load-more" data-action="load-after">↓ 加载更多楼层</button>` : ''}
        ${!thread.posts.length ? emptyHtml('暂无楼层', '该话题还没有可显示的楼层。') : ''}
      </div>
    </div>
    <footer class="reader-footer">
      <button class="floor-capsule" data-action="jump-floor">${thread.posts.length ? `第 <b>${firstLoaded}–${lastLoaded}</b> / ${stream.length || thread.highestPostNumber} 楼 · 点此跳楼` : '楼层导航'}</button>
      <button class="btn primary sm" data-action="reply-topic">${icon('edit')}回复</button>
    </footer>
  `;
  if (scrollTop !== null) els.reader.querySelector('.reader-scroll').scrollTop = scrollTop;
  const scroller = els.reader.querySelector('.reader-scroll');
  scroller.addEventListener('scroll', () => {
    store.data.scroll[`topic-${r.topicId}`] = scroller.scrollTop;
    store.save();
    highlightCurrentFloor();
  }, { passive: true });
  highlightCurrentFloor();
}

function highlightCurrentFloor() {
  const r = ui.reader;
  const scroller = els.reader.querySelector('.reader-scroll');
  if (!r?.thread || !scroller) return;
  const elements = [...scroller.querySelectorAll('[data-post-number]')];
  if (!elements.length) return;
  const top = scroller.getBoundingClientRect().top;
  const atEnd = scroller.scrollTop + scroller.clientHeight >= scroller.scrollHeight - 4;
  const current = atEnd ? elements[elements.length - 1] : elements.find((el) => el.getBoundingClientRect().bottom > top + 2);
  const floor = current ? Number(current.dataset.postNumber) : null;
  const capsule = els.reader.querySelector('.floor-capsule');
  if (capsule && floor) {
    const total = r.thread.stream?.length || r.thread.highestPostNumber || r.thread.postsCount;
    capsule.innerHTML = `当前 <b>#${floor}</b> / ${formatCount(total)} 楼 · 点此跳楼`;
  }
}

/* 历史记录：让手机返回键 / 浏览器后退先关闭弹层与阅读器，而不是直接退出应用 */
let readerHistoryBase = null;

/** 记录打开浮层前的历史状态，并剥掉浮层标记，避免残留的 reader/modal 状态被当作基态反复写回。 */
function baseHistoryState() {
  const { sy: _sy, topicId: _topicId, ...rest } = history.state || {};
  return rest;
}

async function openTopic(topicId, postNumber = null) {
  saveScroll();
  const id = Number(topicId);
  if (!ui.reader) {
    readerHistoryBase = baseHistoryState();
    history.pushState({ ...readerHistoryBase, sy: 'reader', topicId: id }, '');
  } else {
    history.replaceState({ ...(history.state || {}), sy: 'reader', topicId: id }, '');
  }
  ui.reader = { topicId: id, thread: null, error: null };
  renderReader();
  try {
    const thread = await getThread(topicId, postNumber);
    if (!ui.reader || ui.reader.topicId !== id) return;
    ui.reader.thread = thread;
    store.data.readMarks[topicId] = Date.now();
    store.save();
    renderReader();
    const target = postNumber ? els.reader.querySelector(`[data-post-number="${postNumber}"]`) : null;
    if (target) {
      target.scrollIntoView({ block: 'start' });
      target.classList.add('highlight');
      setTimeout(() => target.classList.remove('highlight'), 1600);
    } else {
      els.reader.querySelector('.reader-scroll').scrollTop = store.data.scroll[`topic-${topicId}`] || 0;
    }
  } catch (error) {
    if (ui.reader) {
      ui.reader.error = error.message || String(error);
      if (!ui.reader.thread) ui.reader.thread = { title: '加载失败', posts: [], stream: [], highestPostNumber: 0, postsCount: 0 };
      renderReader();
    }
  }
}

/** 只关闭界面，不操作历史记录（返回键触发时由浏览器自己回退）。 */
function closeReaderNow() {
  saveScroll();
  ui.reader = null;
  renderReader();
  restoreScroll(ui.tab);
}

function closeReader() {
  if (!ui.reader) return;
  const wasReaderState = history.state?.sy === 'reader';
  const base = readerHistoryBase || {};
  closeReaderNow();
  readerHistoryBase = null;
  if (wasReaderState) history.replaceState(base, '');
}

async function loadMoreFloors(direction) {
  const r = ui.reader;
  if (!r?.thread) return;
  const { stream, posts } = r.thread;
  if (!stream?.length) return;
  const ids = stream.map(Number);
  const loadedIds = new Set(posts.map((p) => p.id));
  const firstIndex = ids.indexOf(posts[0]?.id);
  const lastIndex = ids.indexOf(posts[posts.length - 1]?.id);
  const slice = direction === 'before'
    ? ids.slice(Math.max(0, firstIndex - 20), firstIndex)
    : ids.slice(lastIndex + 1, lastIndex + 21);
  if (!slice.length) return;
  const scroller = els.reader.querySelector('.reader-scroll');
  const anchorTop = scroller.querySelector('[data-post-number]')?.getBoundingClientRect().top;
  const prevScroll = scroller.scrollTop;
  try {
    const more = await loadPosts(r.topicId, slice);
    const merged = new Map(posts.map((p) => [p.id, p]));
    for (const p of more) merged.set(p.id, p);
    r.thread.posts = [...merged.values()].sort((a, b) => a.postNumber - b.postNumber);
    renderReader(true);
    if (direction === 'before' && anchorTop !== undefined) {
      const first = scroller.querySelector('[data-post-number]');
      if (first) scroller.scrollTop = prevScroll + (first.getBoundingClientRect().top - anchorTop);
    } else if (direction === 'after') {
      scroller.scrollTop = prevScroll;
    }
  } catch (error) {
    r.error = error.message || String(error);
    renderReader(true);
  }
}

/* ---------------- 弹层（与浏览器历史栈联动，返回键先关弹层） ---------------- */

let modalHistoryBase = null;

function openModal(html) {
  if (history.state?.sy !== 'modal') {
    modalHistoryBase = baseHistoryState();
    history.pushState({ ...modalHistoryBase, sy: 'modal' }, '');
  }
  els.modal.innerHTML = `<div class="modal" role="dialog" aria-modal="true">${html}</div>`;
  els.modal.hidden = false;
  els.modal.onclick = (event) => {
    if (event.target === els.modal) closeModal();
  };
}

/** 只关闭界面，不操作历史记录（返回键触发时由浏览器自己回退）。 */
function closeModalNow() {
  els.modal.hidden = true;
  els.modal.innerHTML = '';
  els.modal.onclick = null;
}

function closeModal() {
  if (els.modal.hidden) return;
  const wasModalState = history.state?.sy === 'modal';
  const base = modalHistoryBase || {};
  closeModalNow();
  modalHistoryBase = null;
  if (wasModalState) history.replaceState(base, '');
}

window.addEventListener('popstate', (event) => {
  const state = event.state || {};
  if (state.sy !== 'modal' && !els.modal.hidden) {
    closeModalNow();
    modalHistoryBase = null;
  }
  if (state.sy !== 'reader' && ui.reader) {
    readerHistoryBase = null;
    closeReaderNow();
  }
});

function showConfirm(title, message, onConfirm, confirmLabel = '确认') {
  openModal(`<div class="modal-head"><h2>${esc(title)}</h2><button class="icon-btn" data-action="close-modal">${icon('close')}</button></div>
    <p style="margin:0;color:var(--ink-2);font-size:14px;line-height:1.7">${esc(message)}</p>
    <div class="modal-actions"><button class="btn ghost" data-action="close-modal">取消</button>
    <button class="btn primary" data-action="confirm-modal">${esc(confirmLabel)}</button></div>`);
  els.modal.querySelector('[data-action="confirm-modal"]').onclick = () => {
    closeModal();
    onConfirm();
  };
}

/** 同帖多图灯箱：记录当前图片列表与下标，上一张 / 下一张复用同一个弹层。 */
let lightboxState = null;

function openLightboxGallery(items, index = 0) {
  if (!items.length) return;
  lightboxState = { items, index: Math.min(Math.max(index, 0), items.length - 1) };
  renderLightbox();
}

function renderLightbox() {
  if (!lightboxState) return;
  const { items, index } = lightboxState;
  const item = items[index];
  const multi = items.length > 1;
  openModal(`<div class="modal-head"><h2 style="font-size:14px">${esc(item.alt || '查看图片')}</h2><button class="icon-btn" data-action="close-modal">${icon('close')}</button></div>
    <div class="lightbox-stage"><img class="lightbox-img" src="${esc(item.url)}" alt="${esc(item.alt)}"></div>
    ${multi ? `<div class="lightbox-nav">
      <button class="btn ghost sm" data-action="lightbox-prev">上一张</button>
      <span class="lightbox-count">${index + 1} / ${items.length}</span>
      <button class="btn ghost sm" data-action="lightbox-next">下一张</button>
    </div>` : ''}`);
}

function openAuthModal() {
  openModal(`<div class="modal-head"><h2>连接水源社区</h2><button class="icon-btn" data-action="close-modal">${icon('close')}</button></div>
    <div class="callout">与 Dela 一致，使用 Discourse User API Key 授权：不收集 jAccount 密码，密钥只保存在本机浏览器。</div>
    <div id="authBox">
      <p style="font-size:13.5px;color:var(--ink-2);line-height:1.7">点击「登录并授权」会打开水源授权页。完成 jAccount 登录后，复制页面上显示的授权密文，粘贴回下方即可完成绑定。</p>
      <button class="btn primary" style="width:100%" data-action="start-auth">${icon('link')}登录并授权</button>
      <div id="authLink" style="margin-top:10px"></div>
      <div class="field" style="margin-top:14px"><label for="cipherInput">授权密文</label>
        <textarea id="cipherInput" placeholder="将从水源授权页复制的整段密文粘贴到这里"></textarea>
        <div class="field-hint">授权链接与密文必须在同一次授权流程内使用，10 分钟内有效。</div>
      </div>
      <button class="btn primary" style="width:100%" data-action="submit-cipher">完成绑定</button>
      <div style="text-align:center;margin-top:14px"><button class="btn ghost sm" data-action="open-manual-auth">已有密钥？手动填写</button></div>
    </div>`);
}

function openManualAuthModal() {
  openModal(`<div class="modal-head"><h2>手动填入 User API Key</h2><button class="icon-btn" data-action="close-modal">${icon('close')}</button></div>
    <div class="field"><label for="keyInput">User API Key</label><input id="keyInput" type="password" autocomplete="off" placeholder="用户级 API Key"></div>
    <div class="field"><label for="clientIdInput">Client ID</label><input id="clientIdInput" autocomplete="off" placeholder="与密钥对应的 Client ID"></div>
    <p class="field-hint">仅适用于你已在站点授权页自行生成密钥的情况。密钥不会上传或落盘。</p>
    <div class="modal-actions"><button class="btn ghost" data-action="close-modal">取消</button>
      <button class="btn primary" data-action="submit-manual">验证并连接</button></div>`);
}

function openComposer(draftId = null, prefill = {}) {
  const existing = store.data.drafts.find((d) =>
    draftId
      ? d.id === draftId
      : prefill.topicId && d.id === `reply-${prefill.topicId}-${prefill.replyTo || 0}`,
  );
  const draft = existing || {
    id: prefill.topicId
      ? `reply-${prefill.topicId}-${prefill.replyTo || 0}`
      : `draft-${Date.now()}`,
    title: prefill.title || '',
    body: prefill.body || '',
    categoryId: ui.structure.categories[0]?.id ?? null,
    topicId: prefill.topicId || null,
    replyTo: prefill.replyTo || null,
    updatedAt: Date.now(),
  };
  const isReply = Boolean(draft.topicId);
  openModal(`<div class="modal-head"><h2>${isReply ? `回复 · 第 ${draft.replyTo || ''} 楼` : '写点什么'}</h2>
      <button class="icon-btn" data-action="close-modal">${icon('close')}</button></div>
    <form id="composerForm" data-draft-id="${esc(draft.id)}">
      ${isReply ? '' : `<div class="field"><label for="composerTitle">标题</label><input id="composerTitle" value="${esc(draft.title)}" placeholder="给话题起个标题"></div>
      <div class="field"><label for="composerCategory">分类</label><select id="composerCategory">
        ${ui.structure.categories.map((c) => `<option value="${c.id}" ${c.id === draft.categoryId ? 'selected' : ''}>${esc(c.name)}</option>`).join('')}
      </select></div>`}
      <div class="field"><label for="composerBody">正文（支持 Markdown）</label>
        <textarea id="composerBody" style="min-height:180px" placeholder="写下你的想法…">${esc(draft.body)}</textarea>
        <div class="field-hint">内容会自动保存到本机草稿，可随时关闭继续编辑。</div></div>
      <div class="modal-actions">
        <button class="btn ghost" type="button" data-action="save-draft-close">保存草稿</button>
        <button class="btn primary" type="submit">${store.isLive ? '发布' : '仅保存草稿'}</button>
      </div>
    </form>`);
  const form = document.getElementById('composerForm');
  const readDraft = () => ({
    id: draft.id,
    title: document.getElementById('composerTitle')?.value || '',
    body: document.getElementById('composerBody')?.value || '',
    categoryId: Number(document.getElementById('composerCategory')?.value) || draft.categoryId,
    topicId: draft.topicId || null,
    replyTo: draft.replyTo || null,
    updatedAt: Date.now(),
  });
  let timer;
  const autoSave = () => {
    clearTimeout(timer);
    timer = setTimeout(() => {
      const next = readDraft();
      if (!next.title && !next.body.trim()) return;
      store.data.drafts = [...store.data.drafts.filter((d) => d.id !== next.id), next];
      store.save();
      if (ui.tab === 'drafts') renderMain(true);
    }, 700);
  };
  form.addEventListener('input', autoSave);
  form.addEventListener('submit', async (event) => {
    event.preventDefault();
    const next = readDraft();
    if (!next.body.trim()) return toast('正文不能为空');
    if (!store.isLive) {
      saveDraftNow(next);
      toast('演示模式已保存到本地草稿');
      closeModal();
      return;
    }
    if (!next.topicId && !next.title.trim()) return toast('请填写标题');
    const btn = form.querySelector('button[type="submit"]');
    btn.disabled = true;
    btn.innerHTML = '<span class="spinner"></span>发布中…';
    try {
      await createReply({
        topicId: next.topicId,
        title: next.title,
        categoryId: next.categoryId,
        raw: next.body,
        replyToPostNumber: next.replyTo,
      });
      store.data.drafts = store.data.drafts.filter((d) => d.id !== next.id);
      store.save();
      toast('发布成功');
      closeModal();
      if (next.topicId && ui.reader) openTopic(next.topicId);
      else loadFeed();
    } catch (error) {
      saveDraftNow(next);
      toast(error.message || '发布失败，已保存为草稿');
      btn.disabled = false;
      btn.textContent = '发布';
    }
  });
  form.querySelector('[data-action="save-draft-close"]').onclick = () => {
    const next = readDraft();
    if (next.title || next.body.trim()) saveDraftNow(next);
    closeModal();
    if (ui.tab === 'drafts') renderMain();
  };
}

function saveDraftNow(draft) {
  store.data.drafts = [...store.data.drafts.filter((d) => d.id !== draft.id), draft];
  store.save();
}

function toggleBookmark(topic) {
  const list = store.data.bookmarks;
  const exists = list.some((b) => b.id === topic.id);
  store.data.bookmarks = exists ? list.filter((b) => b.id !== topic.id) : [topic, ...list];
  store.save();
  toast(exists ? '已取消收藏' : '已加入收藏');
  if (ui.reader) renderReader(true);
  else renderMain(true);
}

/* ---------------- 事件分发 ---------------- */

document.getElementById('app').addEventListener('click', async (event) => {
  const target = event.target.closest('[data-action]');
  if (!target) return;
  const action = target.dataset.action;
  const id = target.dataset.id;
  if (['toggle-bookmark', 'delete-draft'].includes(action)) event.stopPropagation();

  switch (action) {
    case 'switch-tab':
      switchTab(target.dataset.tab);
      break;
    case 'switch-tab-feed':
      switchTab('feed');
      break;
    case 'goto-settings':
      switchTab('settings');
      break;
    case 'toggle-theme': {
      const order = ['system', 'light', 'dark'];
      store.data.theme = order[(order.indexOf(store.data.theme) + 1) % order.length];
      store.save();
      applyTheme();
      renderShell();
      toast(`主题：${{ system: '跟随系统', light: '浅色', dark: '深色' }[store.data.theme]}`);
      break;
    }
    case 'set-theme':
      store.data.theme = target.dataset.theme;
      store.save();
      applyTheme();
      renderMain(true);
      break;
    case 'set-content-scale':
      store.data.contentScale = target.dataset.scale;
      store.save();
      applyContentScale();
      renderMain(true);
      toast(`内容字号：${{ standard: '标准', large: '大', xlarge: '特大' }[store.data.contentScale]}`);
      break;
    case 'select-category':
      ui.categoryId = id ? Number(id) : null;
      ui.query = '';
      ui.feed = ui.categoryId ? { kind: 'category', categoryId: ui.categoryId } : { kind: 'latest' };
      applyFeedChange();
      loadFeed();
      break;
    case 'select-newest':
      ui.categoryId = null;
      ui.query = '';
      ui.feed = { kind: 'newest' };
      applyFeedChange();
      loadFeed();
      break;
    case 'select-featured':
      ui.categoryId = null;
      ui.query = '';
      ui.feed = { kind: 'featured' };
      applyFeedChange();
      loadFeed();
      break;
    case 'select-tag':
      ui.categoryId = null;
      ui.query = '';
      ui.feed = { kind: 'tag', tag: target.dataset.tag };
      applyFeedChange();
      loadFeed();
      break;
    case 'clear-search':
      ui.query = '';
      ui.categoryId = null;
      ui.feed = { kind: 'latest' };
      applyFeedChange();
      loadFeed();
      break;
    case 'reset-feed':
      ui.query = '';
      ui.categoryId = null;
      ui.feed = { kind: 'latest' };
      applyFeedChange();
      loadFeed();
      break;
    case 'retry':
    case 'load-more':
      loadFeed({ more: action === 'load-more' });
      break;
    case 'compose':
      openComposer();
      break;
    case 'edit-draft':
      openComposer(id);
      break;
    case 'delete-draft':
      store.data.drafts = store.data.drafts.filter((d) => d.id !== id);
      store.save();
      renderMain(true);
      toast('草稿已删除');
      break;
    case 'open-topic':
      openTopic(id);
      break;
    case 'toggle-bookmark': {
      const topic = ui.reader?.thread
        ? {
            id: ui.reader.thread.id,
            title: ui.reader.thread.title,
            categoryId: ui.reader.thread.categoryId,
            tags: ui.reader.thread.tags,
            postsCount: ui.reader.thread.postsCount,
            createdAt: ui.reader.thread.createdAt,
            lastPostedAt: ui.reader.thread.lastPostedAt,
          }
        : ui.topics.find((t) => t.id === Number(id)) || store.data.bookmarks.find((b) => b.id === Number(id));
      if (topic) toggleBookmark(topic);
      break;
    }
    case 'close-reader':
      closeReader();
      break;
    case 'lightbox-prev':
    case 'lightbox-next': {
      if (!lightboxState) break;
      const total = lightboxState.items.length;
      if (total < 2) break;
      const step = action === 'lightbox-next' ? 1 : -1;
      lightboxState.index = (lightboxState.index + step + total) % total;
      renderLightbox();
      break;
    }
    case 'close-modal':
      closeModal();
      break;
    case 'open-original':
      showConfirm('打开原帖', '将在浏览器打开水源社区原帖链接。', () => {
        window.open(`${SHUIYUAN_ORIGIN}/t/topic/${id}`, '_blank', 'noopener');
      }, '打开');
      break;
    case 'load-before':
      loadMoreFloors('before');
      break;
    case 'load-after':
      loadMoreFloors('after');
      break;
    case 'jump-floor': {
      const thread = ui.reader?.thread;
      if (!thread) break;
      const total = thread.highestPostNumber || thread.postsCount || 0;
      showConfirm('跳转到楼层', `输入楼号（1 – ${total}）。若目标楼层尚未加载，会先请求对应楼层段。`, () => {
        const input = document.getElementById('jumpFloorInput');
        const floor = Number(input?.value);
        if (!Number.isInteger(floor) || floor < 1) return toast('请输入有效楼号');
        const loaded = thread.posts.find((p) => p.postNumber === floor);
        if (loaded) {
          const el = els.reader.querySelector(`[data-post-number="${floor}"]`);
          el?.scrollIntoView({ block: 'start', behavior: 'smooth' });
          el?.classList.add('highlight');
          setTimeout(() => el?.classList.remove('highlight'), 1500);
        } else if (store.isLive) {
          openTopic(thread.id, floor);
        } else {
          toast('演示模式仅包含已加载楼层');
        }
      }, '跳转');
      const modalBody = els.modal.querySelector('p');
      if (modalBody) modalBody.insertAdjacentHTML('afterend', '<div class="field" style="margin-top:12px"><input id="jumpFloorInput" type="number" min="1" inputmode="numeric" placeholder="例如 12"></div>');
      break;
    }
    case 'like-post':
      if (!store.isLive) return toast('演示模式不发送点赞，连接水源后可用');
      if (target.classList.contains('liked')) return toast('已喜爱；站点限制取消点赞需到网页端');
      try {
        await setLiked(Number(id), true);
        toast('已喜爱');
        if (ui.reader?.thread) {
          const post = ui.reader.thread.posts.find((p) => p.id === Number(id));
          if (post) {
            post.liked = true;
            post.likeCount = (post.likeCount || 0) + 1;
            renderReader(true);
          }
        }
      } catch (error) {
        toast(error.message || '操作失败');
      }
      break;
    case 'reply-topic':
      openComposer(null, { topicId: ui.reader?.topicId });
      break;
    case 'reply-post':
    case 'quote-post': {
      const floor = Number(target.dataset.floor);
      const username = target.dataset.username || '';
      const prefix = action === 'quote-post'
        ? `[quote="${username},post:${floor}"]\n引用 @${username} 第 ${floor} 楼\n[/quote]\n\n`
        : `@${username} `;
      openComposer(null, {
        topicId: ui.reader?.topicId,
        replyTo: floor,
        body: prefix,
      });
      break;
    }
    case 'resume-reply':
      openComposer(`reply-${ui.reader?.topicId}-${target.dataset.floor}`, {
        topicId: ui.reader?.topicId,
        replyTo: Number(target.dataset.floor),
      });
      break;
    case 'open-auth':
      openAuthModal();
      break;
    case 'open-manual-auth':
      openManualAuthModal();
      break;
    case 'start-auth': {
      const btn = target;
      btn.disabled = true;
      btn.innerHTML = '<span class="spinner"></span>正在生成授权请求…';
      try {
        const auth = await startAuth();
        document.getElementById('authLink').innerHTML = `
          <div class="callout" style="margin:0">
            <b>第 1 步</b>：<button class="btn sm primary" id="openAuthPage" style="margin:4px 0">打开水源授权页</button>
            （若手机未自动跳转，请用浏览器打开下方链接并完成 jAccount 登录）
            <div style="word-break:break-all;font-size:11px;margin-top:6px;color:var(--ink-3)">${esc(auth.authorizeUrl)}</div>
          </div>`;
        document.getElementById('openAuthPage').onclick = () => {
          window.open(auth.authorizeUrl, '_blank', 'noopener');
        };
        window.open(auth.authorizeUrl, '_blank', 'noopener');
        toast('已打开授权页，完成后复制密文粘贴到下方');
      } catch (error) {
        toast(error.message || '发起授权失败');
      } finally {
        btn.disabled = false;
        btn.textContent = '重新生成授权链接';
      }
      break;
    }
    case 'submit-cipher': {
      const cipher = document.getElementById('cipherInput')?.value || '';
      if (!cipher.trim()) return toast('请先粘贴授权密文');
      try {
        const { key, clientId } = await bindAuth(cipher.trim());
        await finishConnection(key, clientId);
      } catch (error) {
        toast(error.message || '绑定失败');
      }
      break;
    }
    case 'submit-manual': {
      const key = document.getElementById('keyInput')?.value.trim();
      const clientId = document.getElementById('clientIdInput')?.value.trim();
      if (!key || !clientId) return toast('请填写密钥与 Client ID');
      try {
        await finishConnection(key, clientId);
      } catch (error) {
        toast(error.message || '验证失败');
      }
      break;
    }
    case 'disconnect':
      showConfirm('断开水源连接', '将向水源撤销本机保存的授权密钥（POST /user-api-key/revoke）并清除本地凭据，然后回到离线演示模式。撤销失败时会保留本机凭据，方便稍后重试。', async () => {
        const cred = store.data.credential;
        if (cred?.key && cred?.clientId) {
          try {
            await revokeCredential(cred.key, cred.clientId);
          } catch (error) {
            // 撤销失败：保留本机凭据，允许稍后再次尝试，避免留下无法撤销的休眠密钥。
            toast(error.message || '撤销授权失败，本机凭据已保留，请稍后重试');
            return;
          }
        }
        store.data.credential = null;
        store.save();
        ui.topics = [];
        ui.moreUrl = null;
        ui.structure = { categories: [], tags: [], customEmoji: [] };
        closeReader();
        renderMain();
        await initStructure();
        loadFeed();
        toast('已撤销授权并断开，回到离线体验');
      }, '撤销并断开');
      break;
    default:
      break;
  }
});

async function finishConnection(key, clientId) {
  const info = await verifyCredential(key, clientId);
  store.data.credential = { key, clientId, username: info.username, boundAt: new Date().toISOString() };
  store.save();
  closeModal();
  ui.topics = [];
  ui.moreUrl = null;
  ui.query = '';
  ui.feed = { kind: 'latest' };
  ui.categoryId = null;
  ui.tab = 'feed';
  await initStructure();
  renderMain();
  loadFeed();
  toast(`已连接 @${info.username}`);
}

// 阅读器内部点击（图片灯箱 / 站内话题跳转 / 外部链接确认）
els.reader.addEventListener('click', (event) => {
  const zoom = event.target.closest('[data-zoom]');
  if (zoom && !event.target.closest('[data-action]')) {
    event.preventDefault();
    const post = zoom.closest('.post-card') || els.reader;
    const nodes = Array.from(post.querySelectorAll('[data-zoom]'));
    const items = nodes.map((el) => ({
      url: el.dataset.zoom,
      alt: el.querySelector('img')?.alt || '',
    }));
    const clicked = { url: zoom.dataset.zoom, alt: zoom.querySelector('img')?.alt || '' };
    if (!items.length) items.push(clicked);
    openLightboxGallery(items, Math.max(0, items.findIndex((it) => it.url === clicked.url)));
    return;
  }
  const link = event.target.closest('a[href]');
  if (!link || event.target.closest('[data-action]')) return;
  event.preventDefault();
  const href = link.getAttribute('href') || '';
  if (link.dataset.topic) return openTopic(Number(link.dataset.topic));
  if (href.startsWith('#post-')) {
    const el = els.reader.querySelector(href);
    el?.scrollIntoView({ block: 'start', behavior: 'smooth' });
    el?.classList.add('highlight');
    setTimeout(() => el?.classList.remove('highlight'), 1500);
    return;
  }
  showConfirm('打开外部链接', href, () => window.open(href, '_blank', 'noopener'), '打开');
});

document.addEventListener('keydown', (event) => {
  if (event.key === 'Escape') {
    if (!els.modal.hidden) closeModal();
    else if (ui.reader) closeReader();
  }
});

// 主列表滚动到底部自动加载 + 下拉刷新（带可见指示器，替代浏览器原生刷新）
const PULL_THRESHOLD = 60;
let touchStartY = 0;
let pullDistance = 0;
let refreshing = false;

function setPull({ visible, label, ready = false, spinning = false } = {}) {
  if (!els.pull) return;
  els.pull.classList.toggle('visible', visible);
  els.pull.classList.toggle('ready', ready);
  els.pull.classList.toggle('spinning', spinning);
  if (label && els.pullText) els.pullText.textContent = label;
}

function resetPull() {
  pullDistance = 0;
  if (!refreshing) setPull({ visible: false, label: '下拉刷新' });
}

async function refreshFeed() {
  if (refreshing || ui.loading) return;
  refreshing = true;
  setPull({ visible: true, label: '正在刷新…', spinning: true });
  try {
    await loadFeed();
    if (!ui.error) toast('已刷新');
  } finally {
    refreshing = false;
    resetPull();
  }
}

els.main.addEventListener('touchstart', (event) => {
  if (event.touches.length !== 1) return;
  touchStartY = event.touches[0].clientY;
  pullDistance = 0;
}, { passive: true });
els.main.addEventListener('touchmove', (event) => {
  if (event.touches.length !== 1 || refreshing) return;
  if (ui.tab !== 'feed' || els.main.scrollTop > 0 || !els.modal.hidden) {
    if (pullDistance > 0) resetPull();
    return;
  }
  const delta = event.touches[0].clientY - touchStartY;
  if (delta <= 0) {
    if (pullDistance > 0) resetPull();
    return;
  }
  // 阻尼：手指移动距离的 0.55 倍，最多 88px
  pullDistance = Math.min(delta * 0.55, 88);
  if (pullDistance > 6) {
    const ready = pullDistance >= PULL_THRESHOLD;
    setPull({ visible: true, label: ready ? '松开刷新' : '下拉刷新', ready });
  }
}, { passive: true });
els.main.addEventListener('touchend', () => {
  const shouldRefresh = pullDistance >= PULL_THRESHOLD && ui.tab === 'feed' && els.main.scrollTop <= 0 && !refreshing && !ui.loading;
  pullDistance = 0;
  if (shouldRefresh) refreshFeed();
  else if (!refreshing) setPull({ visible: false, label: '下拉刷新' });
});
els.main.addEventListener('touchcancel', () => {
  pullDistance = 0;
  if (!refreshing) setPull({ visible: false, label: '下拉刷新' });
});
els.main.addEventListener('scroll', () => {
  if (ui.tab !== 'feed' || !ui.moreUrl || ui.loading || ui.loadingMore) return;
  const remaining = els.main.scrollHeight - els.main.scrollTop - els.main.clientHeight;
  if (remaining < 260) loadFeed({ more: true });
}, { passive: true });

// 让应用壳跟随 visualViewport：软键盘弹出或地址栏伸缩时，底栏/输入框/弹层始终可见
function syncViewport() {
  const vv = window.visualViewport;
  const root = document.documentElement;
  if (!vv) {
    root.style.setProperty('--app-height', `${Math.round(window.innerHeight)}px`);
    root.style.setProperty('--app-top', '0px');
    return;
  }
  if (vv.scale && vv.scale > 1.01) return; // 双指缩放时不重排
  root.style.setProperty('--app-height', `${Math.round(vv.height)}px`);
  root.style.setProperty('--app-top', `${Math.round(vv.offsetTop)}px`);
}
window.addEventListener('resize', syncViewport);
window.addEventListener('orientationchange', () => setTimeout(syncViewport, 120));
if (window.visualViewport) {
  window.visualViewport.addEventListener('resize', syncViewport);
  window.visualViewport.addEventListener('scroll', syncViewport);
}
syncViewport();

// 切到后台或关闭页面前保存当前滚动位置
window.addEventListener('pagehide', () => saveScroll());
document.addEventListener('visibilitychange', () => {
  if (document.visibilityState === 'hidden') saveScroll();
});

// 离线 PWA 壳缓存
if ('serviceWorker' in navigator) {
  navigator.serviceWorker.register('/sw.js').catch(() => {});
}

applyTheme();
applyContentScale();
const colorSchemeQuery = matchMedia('(prefers-color-scheme: dark)');
if (colorSchemeQuery.addEventListener) {
  colorSchemeQuery.addEventListener('change', () => {
    if (store.data.theme === 'system') applyTheme();
  });
}
renderMain();
loadServerConfig().then(() => { if (ui.tab === 'settings') renderMain(true); });
initStructure().then(() => loadFeed());
