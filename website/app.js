/* 源流 · Shuiyuan Flow 官网交互脚本（无第三方依赖） */
(function () {
  'use strict';

  var root = document.documentElement;
  var THEME_KEY = 'sy-theme';
  var reduceMotion = !!(window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches);

  /* ---------- 界面舞台数据 ---------- */
  var STAGE = {
    desktop: {
      light: {
        src: 'assets/shots/desktop-feed-light.png',
        w: 1440, h: 900,
        alt: '桌面端浅色界面：发现流（离线演示，内容均为虚构）',
        caption: '桌面端 · 发现流（浅色 · 圣诞节日主题）'
      },
      dark: {
        src: 'assets/shots/desktop-inline-dark.png',
        w: 1440, h: 900,
        alt: '桌面端深色界面：信息流内嵌阅读（离线演示，内容均为虚构）',
        caption: '桌面端 · 信息流内嵌阅读（深色）'
      }
    },
    mobile: {
      light: {
        src: 'assets/shots/mobile-feed-light.png',
        w: 390, h: 844,
        alt: '手机端浅色界面：发现流（离线演示，内容均为虚构）',
        caption: '手机端 · 发现流（浅色 · 圣诞节日主题）'
      },
      dark: {
        src: 'assets/shots/mobile-feed-dark.png',
        w: 390, h: 844,
        alt: '手机端深色界面：发现流（离线演示，内容均为虚构）',
        caption: '手机端 · 发现流（深色）'
      }
    }
  };

  var themeBtn = document.getElementById('themeBtn');
  var pvBtns = Array.prototype.slice.call(document.querySelectorAll('.seg [data-pv]'));
  var tabs = Array.prototype.slice.call(document.querySelectorAll('.tabs [data-device]'));
  var stage = document.getElementById('stage');
  var stageImg = document.getElementById('stageImg');
  var stageOpen = document.getElementById('stageOpen');
  var stageCaption = document.getElementById('stageCaption');

  var state = {
    device: 'desktop',
    pv: root.getAttribute('data-pv') === 'dark' ? 'dark' : 'light'
  };

  function currentShot() {
    return STAGE[state.device][state.pv];
  }

  function syncPvButtons() {
    pvBtns.forEach(function (b) {
      var on = b.getAttribute('data-pv') === state.pv;
      b.classList.toggle('is-active', on);
      b.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
  }

  var swapTimer = null;
  function renderStage(animate) {
    var s = currentShot();
    if (stage) stage.classList.toggle('is-mobile', state.device === 'mobile');
    if (stageCaption) stageCaption.textContent = s.caption;
    if (stageOpen) stageOpen.setAttribute('aria-label', '放大查看：' + s.caption);
    if (!stageImg) return;

    function apply() {
      stageImg.src = s.src;
      stageImg.alt = s.alt;
      stageImg.width = s.w;
      stageImg.height = s.h;
      stageImg.classList.remove('is-swapping');
    }

    if (swapTimer) {
      clearTimeout(swapTimer);
      swapTimer = null;
    }
    if (animate && !reduceMotion) {
      stageImg.classList.add('is-swapping');
      swapTimer = setTimeout(apply, 140);
    } else {
      apply();
    }
  }

  function setTheme(t) {
    root.setAttribute('data-theme', t);
    try { localStorage.setItem(THEME_KEY, t); } catch (e) {}
    state.pv = t;
    root.setAttribute('data-pv', t);
    syncPvButtons();
    renderStage(true);
  }

  if (themeBtn) {
    themeBtn.addEventListener('click', function () {
      setTheme(root.getAttribute('data-theme') === 'dark' ? 'light' : 'dark');
    });
  }

  pvBtns.forEach(function (b) {
    b.addEventListener('click', function () {
      state.pv = b.getAttribute('data-pv') === 'dark' ? 'dark' : 'light';
      root.setAttribute('data-pv', state.pv);
      syncPvButtons();
      renderStage(true);
    });
  });

  tabs.forEach(function (t) {
    t.addEventListener('click', function () {
      state.device = t.getAttribute('data-device') === 'mobile' ? 'mobile' : 'desktop';
      tabs.forEach(function (x) {
        var on = x === t;
        x.classList.toggle('is-active', on);
        x.setAttribute('aria-selected', on ? 'true' : 'false');
      });
      renderStage(true);
    });
  });

  syncPvButtons();
  renderStage(false);

  /* ---------- 移动端菜单 ---------- */
  var menuBtn = document.getElementById('menuBtn');
  var mobileMenu = document.getElementById('mobileMenu');

  function closeMenu() {
    if (!mobileMenu || !menuBtn) return;
    mobileMenu.hidden = true;
    menuBtn.setAttribute('aria-expanded', 'false');
    menuBtn.setAttribute('aria-label', '打开导航菜单');
  }

  if (menuBtn && mobileMenu) {
    menuBtn.addEventListener('click', function () {
      var open = mobileMenu.hidden;
      mobileMenu.hidden = !open;
      menuBtn.setAttribute('aria-expanded', open ? 'true' : 'false');
      menuBtn.setAttribute('aria-label', open ? '关闭导航菜单' : '打开导航菜单');
    });
    mobileMenu.addEventListener('click', function (e) {
      if (e.target && e.target.closest && e.target.closest('a')) closeMenu();
    });
    window.addEventListener('resize', function () {
      if (window.innerWidth > 1020) closeMenu();
    });
  }

  /* ---------- 顶栏滚动状态 ---------- */
  var topbar = document.getElementById('topbar');
  function onScroll() {
    if (topbar) topbar.classList.toggle('is-scrolled', window.scrollY > 6);
  }
  window.addEventListener('scroll', onScroll, { passive: true });
  onScroll();

  /* ---------- 灯箱 ---------- */
  var dialog = document.getElementById('lightbox');
  var lbImg = document.getElementById('lbImg');
  var lbCaption = document.getElementById('lbCaption');
  var lbPrev = document.getElementById('lbPrev');
  var lbNext = document.getElementById('lbNext');
  var lbClose = document.getElementById('lbClose');
  var shots = Array.prototype.slice.call(document.querySelectorAll('.gallery [data-full]'));
  var lbIndex = -2; /* -1 表示舞台截图，不在画廊序列中 */

  function showLightbox(item, idx) {
    if (!dialog) return;
    lbImg.src = item.src;
    lbImg.alt = item.alt || item.caption || '';
    lbCaption.textContent = item.caption || '';
    lbIndex = idx;
    if (!dialog.open) {
      if (typeof dialog.showModal === 'function') dialog.showModal();
      else dialog.setAttribute('open', '');
      document.body.classList.add('no-scroll');
    }
  }

  function galleryItem(i) {
    var el = shots[i];
    var img = el.querySelector('img');
    return {
      src: el.getAttribute('data-full'),
      caption: el.getAttribute('data-caption') || '',
      alt: img ? img.alt : ''
    };
  }

  function step(dir) {
    if (lbIndex === -1 || !shots.length) return;
    if (lbIndex === -2) lbIndex = 0;
    else lbIndex = ((lbIndex + dir) % shots.length + shots.length) % shots.length;
    var it = galleryItem(lbIndex);
    lbImg.src = it.src;
    lbImg.alt = it.alt;
    lbCaption.textContent = it.caption;
  }

  if (dialog) {
    shots.forEach(function (el, i) {
      el.addEventListener('click', function () {
        var img = el.querySelector('img');
        showLightbox({
          src: el.getAttribute('data-full'),
          caption: el.getAttribute('data-caption') || '',
          alt: img ? img.alt : ''
        }, i);
      });
    });

    if (stageOpen) {
      stageOpen.addEventListener('click', function () {
        var s = currentShot();
        showLightbox({ src: s.src, caption: s.caption, alt: s.alt }, -1);
      });
    }

    lbPrev.addEventListener('click', function () { step(-1); });
    lbNext.addEventListener('click', function () { step(1); });
    lbClose.addEventListener('click', function () { dialog.close(); });

    /* 点击遮罩关闭 */
    dialog.addEventListener('click', function (e) {
      if (e.target === dialog) dialog.close();
    });

    dialog.addEventListener('keydown', function (e) {
      if (e.key === 'ArrowLeft') { e.preventDefault(); step(-1); }
      else if (e.key === 'ArrowRight') { e.preventDefault(); step(1); }
    });

    dialog.addEventListener('close', function () {
      document.body.classList.remove('no-scroll');
    });
  }

  window.addEventListener('keydown', function (e) {
    if (e.key === 'Escape' && mobileMenu && !mobileMenu.hidden) closeMenu();
  });

  /* ---------- 复制 SHA-256 ---------- */
  var copyBtn = document.getElementById('copyBtn');

  function legacyCopy(text) {
    var ta = document.createElement('textarea');
    ta.value = text;
    ta.setAttribute('readonly', '');
    ta.style.position = 'fixed';
    ta.style.top = '-1000px';
    ta.style.opacity = '0';
    document.body.appendChild(ta);
    ta.select();
    var ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    document.body.removeChild(ta);
    return ok;
  }

  if (copyBtn) {
    var copyLabel = copyBtn.querySelector('span');
    var copyTimer = null;
    copyBtn.addEventListener('click', function () {
      var text = copyBtn.getAttribute('data-copy') || '';
      function done(ok) {
        copyBtn.classList.toggle('is-done', ok);
        if (copyLabel) copyLabel.textContent = ok ? '已复制' : '复制失败';
        if (copyTimer) clearTimeout(copyTimer);
        copyTimer = setTimeout(function () {
          copyBtn.classList.remove('is-done');
          if (copyLabel) copyLabel.textContent = '复制';
        }, 1800);
      }
      if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text).then(
          function () { done(true); },
          function () { done(legacyCopy(text)); }
        );
      } else {
        done(legacyCopy(text));
      }
    });
  }

  /* ---------- 滚动显现 ---------- */
  var revealEls = Array.prototype.slice.call(document.querySelectorAll('.reveal'));
  if (revealEls.length) {
    if ('IntersectionObserver' in window && !reduceMotion) {
      var io = new IntersectionObserver(function (entries) {
        var n = 0;
        entries.forEach(function (entry) {
          if (!entry.isIntersecting) return;
          var el = entry.target;
          if (el.classList.contains('is-in')) return;
          el.style.setProperty('--rd', Math.min(n, 5) * 55 + 'ms');
          el.classList.add('is-in');
          io.unobserve(el);
          n++;
        });
      }, { rootMargin: '0px 0px -8% 0px', threshold: 0.06 });
      revealEls.forEach(function (el) { io.observe(el); });
    } else {
      revealEls.forEach(function (el) { el.classList.add('is-in'); });
    }
  }
})();
