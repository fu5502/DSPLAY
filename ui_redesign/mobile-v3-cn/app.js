/* ==========================================================================
   TTPlay Mobile UI Redesign (v3 CN) — State, Router & Workbench Controller
   ========================================================================== */
(function () {
  const P = window.TTMobileProto;
  const ico = P.ico;
  const esc = P.helpers.esc;

  const state = {
    pageId: 'home',
    history: [],
    theme: 'dark',       // dark | oled | light
    viewMode: 'single',  // single | compare | gallery
    navFilter: '',
    sheet: null,
    toastMsg: '',

    // Interactive app state
    loggedIn: true,
    syncing: false,
    authMode: 'login',
    showPwd: false,
    showUnmatchedBanner: true,
    categoryName: '电影',
    categoryView: 'grid',
    sortBy: '最近添加',
    filterStatus: '全部',
    filterSource: '全部',
    filterActive: false,
    matchedIds: {},
    matchingItemId: null,
    libVis: {},
    selectedMovieId: 'm1',
    selectedVersionIdx: 0,
    movieWatched: false,
    currentSeason: 1,
    currentEpNum: 3,
    epViewMode: 'grid',
    hideSpoilers: false,
    actorFilter: '全部',
    musicLyrics: false,
    musicPaused: false,

    // Player
    danmakuOn: true,
    playerPaused: false,
    playerSpeed: '1.0x',
    playerZoom: '适应屏幕',
    playerAudio: 0,
    playerSub: 1,
    playerSheet: '',
    sheetDanmakuTab: 'display',
    sheetAutoNext: true,

    // Live / IPTV
    activeServerId: 'srv-emby',
    activeServerLib: '4K 原盘电影',
    serverTab: '全部',
    addServerBrand: 'Emby',
    iptvSubView: 'channels',
    iptvGroup: '全部',
    iptvQuery: '',
    activeChannelId: 'c1',
    activeLineIdx: 0,
    liveDrawerOpen: false,

    // Search / Downloads / Mounts / Remote / Settings
    searchQuery: '山野',
    searchType: '全部',
    dlTab: 'queue',
    pausedDl: {},
    wifiOnlyDl: true,
    mountView: 'list',
    addingMountName: '',
    addingMountIcon: '',
    scraperTested: false,
    scraperLang: '简体中文 (zh-CN)',
    remoteTab: 'control',
    remotePaused: false,
    touchpadMode: false,
    subSettingTab: 'subtitle',
    subSize: 38,
    subColor: '#ffffff',
    subBgAlpha: 40,
    subBold: true,
    subPos: '底部'
  };

  let toastTimer = null;

  function showToast(msg) {
    state.toastMsg = msg;
    renderPhoneOnly();
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () {
      state.toastMsg = '';
      const el = document.getElementById('phone-toast-el');
      if (el) el.remove();
    }, 2200);
  }

  function getPageMeta(id) {
    return P.PAGES.find(function (p) { return p.id === id; }) || P.PAGES[0];
  }

  function navigateTo(pageId, opts) {
    opts = opts || {};
    if (!P.screens[pageId]) return;
    if (state.pageId !== pageId && !opts.noHistory) {
      state.history.push(state.pageId);
    }
    state.pageId = pageId;
    state.sheet = null;
    state.playerSheet = '';
    if (state.viewMode === 'gallery' && opts.exitGallery) {
      state.viewMode = 'single';
    }
    renderAll();
  }

  function navigateBack() {
    if (state.playerSheet) {
      state.playerSheet = '';
      renderPhoneOnly();
      return;
    }
    if (state.sheet) {
      state.sheet = null;
      renderPhoneOnly();
      return;
    }
    if (state.history.length > 0) {
      state.pageId = state.history.pop();
    } else {
      state.pageId = 'home';
    }
    renderAll();
  }

  function renderDock(activeTab) {
    if (!activeTab) return '';
    const tabs = [
      { id: 'discover', page: 'home', icon: 'library', label: '媒体库' },
      { id: 'servers', page: 'servers', icon: 'server', label: '服务器' },
      { id: 'iptv', page: 'iptv', icon: 'tv', label: '直播' },
      { id: 'search', page: 'search', icon: 'search', label: '搜索' },
      { id: 'settings', page: 'settings', icon: 'settings', label: '设置' }
    ];
    return (
      '<div class="dock-wrap">' +
        '<div class="dock-bar">' +
          tabs.map(function (t) {
            const active = t.id === activeTab;
            return '<button class="dock-tab' + (active ? ' active' : '') + '" data-action="switchTab" data-page="' + t.page + '">' + ico(t.icon, 20) + '<span>' + t.label + '</span></button>';
          }).join('') +
        '</div>' +
      '</div>'
    );
  }

  function renderSheet(st) {
    if (!st.sheet) return '';
    const builders = Object.assign({}, P.coreSheets, P.secondarySheets);
    const fn = builders[st.sheet];
    if (!fn) return '';
    const res = fn(st);
    return (
      '<div class="sheet-backdrop" data-action="backdropClose">' +
        '<div class="bottom-sheet" data-stop="1">' +
          '<div class="sheet-handle"></div>' +
          '<div class="sheet-hdr">' +
            '<strong style="font-size:15px;">' + esc(res.title) + '</strong>' +
            '<button class="icon-btn" style="width:28px;height:28px;" data-action="closeSheet">' + ico('close', 15) + '</button>' +
          '</div>' +
          '<div class="sheet-body">' + res.html + '</div>' +
        '</div>' +
      '</div>'
    );
  }

  function buildPhoneMarkup(pageId, interactive) {
    const meta = getPageMeta(pageId);
    const isLand = meta.orientation === 'landscape';
    const hasDock = Boolean(meta.activeTab);
    const isHero = pageId === 'movie-detail' || pageId === 'series-detail' || pageId === 'collection' || pageId === 'auth-entry' || pageId === 'music-now';
    const vpCls = isLand ? 'fullbleed' : (hasDock ? 'has-dock' : 'no-dock');
    const bodyHtml = P.screens[pageId] ? P.screens[pageId](state) : '';

    return (
      '<div class="phone-frame' + (isLand ? ' landscape' : '') + '" data-theme="' + state.theme + '">' +
        '<div class="phone-screen">' +
          '<div class="dynamic-island"></div>' +
          '<div class="ios-status-bar' + (isHero ? ' overlay' : '') + '">' +
            '<span>20:26</span>' +
            '<div class="ios-status-icons">' +
              '<span>5G</span>' +
              '<div class="ios-battery"><div class="ios-battery-fill"></div></div>' +
            '</div>' +
          '</div>' +
          '<div class="app-viewport ' + vpCls + '" id="' + (interactive ? 'main-app-viewport' : '') + '">' +
            bodyHtml +
          '</div>' +
          (hasDock ? renderDock(meta.activeTab) : '') +
          (interactive ? renderSheet(state) : '') +
          (interactive && state.toastMsg ? '<div class="phone-toast" id="phone-toast-el">' + esc(state.toastMsg) + '</div>' : '') +
          '<div class="ios-home-indicator"></div>' +
        '</div>' +
      '</div>'
    );
  }

  function renderSidebar() {
    const groups = [];
    const groupMap = {};
    const q = state.navFilter.trim().toLowerCase();

    P.PAGES.forEach(function (p, idx) {
      if (q && !(p.shortTitle + p.title + p.groupName + p.codeFile).toLowerCase().includes(q)) return;
      if (!groupMap[p.group]) {
        groupMap[p.group] = { name: p.groupName, items: [] };
        groups.push(groupMap[p.group]);
      }
      groupMap[p.group].items.push({ page: p, num: idx + 1 });
    });

    const html = groups.map(function (g) {
      return (
        '<div class="wb-nav-group">' +
          '<div class="wb-nav-group-hdr"><span>' + esc(g.name) + '</span><span>' + g.items.length + '</span></div>' +
          g.items.map(function (entry) {
            const p = entry.page;
            const active = p.id === state.pageId;
            return (
              '<button class="wb-nav-item' + (active ? ' active' : '') + '" data-action="navPage" data-page="' + p.id + '">' +
                '<span class="wb-nav-num">' + entry.num + '</span>' +
                '<span style="flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + esc(p.shortTitle) + '</span>' +
                (p.orientation === 'landscape' ? '<span class="wb-nav-tag">横屏</span>' : '') +
              '</button>'
            );
          }).join('') +
        '</div>'
      );
    }).join('');

    document.getElementById('wb-nav-list').innerHTML = html || '<div style="padding:18px;font-size:12px;color:var(--wb-muted);text-align:center;">未找到匹配页面</div>';
  }

  function renderInspector() {
    const idx = P.PAGES.findIndex(function (p) { return p.id === state.pageId; });
    const meta = getPageMeta(state.pageId);
    const body = document.getElementById('wb-insp-body');
    body.innerHTML =
      '<div class="wb-insp-badges">' +
        '<span class="wb-badge accent">第 ' + (idx + 1) + ' / ' + P.PAGES.length + ' 页</span>' +
        '<span class="wb-badge good">' + ico('check', 12) + ' 逻辑完全不变</span>' +
        (meta.orientation === 'landscape' ? '<span class="wb-badge">横屏播放态</span>' : '') +
      '</div>' +
      '<h2 class="wb-insp-title">' + esc(meta.title) + '</h2>' +
      '<div class="wb-insp-file">' + esc(meta.codeFile) + '</div>' +
      '<div style="font-size:12px;color:#aeb6c4;margin-bottom:14px;line-height:1.5;"><strong>保留逻辑：</strong>' + esc(meta.logicNote) + '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>现版手机端痛点</h4>' +
        '<ul class="wb-insp-list pain">' + meta.painPoints.map(function (t) { return '<li>' + esc(t) + '</li>'; }).join('') + '</ul>' +
      '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>中式易用性优化方案</h4>' +
        '<ul class="wb-insp-list improve">' + meta.improvements.map(function (t) { return '<li>' + esc(t) + '</li>'; }).join('') + '</ul>' +
      '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>本页可交互体验</h4>' +
        '<ul class="wb-insp-list try">' + meta.interactions.map(function (t) { return '<li>' + esc(t) + '</li>'; }).join('') + '</ul>' +
      '</div>';

    document.getElementById('wb-prev-btn').disabled = idx <= 0;
    document.getElementById('wb-next-btn').disabled = idx >= P.PAGES.length - 1;
    document.getElementById('wb-crumb').innerHTML =
      '<span class="muted">' + esc(meta.groupName) + '</span>' +
      '<span class="muted">/</span>' +
      '<span class="cur">' + esc(meta.shortTitle) + '</span>';
  }

  function applyPhoneScale() {
    const canvas = document.getElementById('wb-canvas');
    if (!canvas) return;
    const scalers = canvas.querySelectorAll('.phone-scaler');
    scalers.forEach(function (scaler) {
      const frame = scaler.querySelector('.phone-frame');
      if (!frame) return;
      const isLand = frame.classList.contains('landscape');
      const natW = isLand ? 852 : 393;
      const natH = isLand ? 393 : 852;
      const availW = Math.max(320, canvas.clientWidth - (state.viewMode === 'compare' && !isLand ? 440 : 48));
      const availH = Math.max(320, canvas.clientHeight - 64);
      const scale = Math.min(1, availW / natW, availH / natH);
      scaler.style.transform = 'scale(' + scale.toFixed(3) + ')';
      scaler.style.width = Math.round(natW * scale) + 'px';
      scaler.style.height = Math.round(natH * scale) + 'px';
    });
  }

  function renderStage() {
    const canvas = document.getElementById('wb-canvas');
    const meta = getPageMeta(state.pageId);
    const isLand = meta.orientation === 'landscape';
    canvas.className = 'wb-canvas';

    if (state.viewMode === 'single') {
      canvas.innerHTML = '<div class="phone-scaler">' + buildPhoneMarkup(state.pageId, true) + '</div>';
      applyPhoneScale();
    } else if (state.viewMode === 'compare') {
      canvas.classList.add('compare-mode');
      if (isLand) canvas.classList.add('landscape-compare');
      canvas.innerHTML =
        '<div class="compare-col">' +
          '<span class="compare-label">现版实机截图</span>' +
          '<div class="before-device' + (isLand ? ' landscape' : '') + '">' +
            '<img src="' + esc(meta.beforeImg) + '" alt="现版实机截图">' +
          '</div>' +
        '</div>' +
        '<div class="compare-col">' +
          '<span class="compare-label new">新版中式优化（可交互）</span>' +
          '<div class="phone-scaler">' + buildPhoneMarkup(state.pageId, true) + '</div>' +
        '</div>';
      applyPhoneScale();
    } else {
      canvas.classList.add('gallery-mode');
      const groups = [];
      const map = {};
      P.PAGES.forEach(function (p, idx) {
        if (!map[p.group]) {
          map[p.group] = { name: p.groupName, items: [] };
          groups.push(map[p.group]);
        }
        map[p.group].items.push({ page: p, num: idx + 1 });
      });

      canvas.innerHTML = '<div class="gallery-wrap">' +
        groups.map(function (g) {
          return (
            '<div class="gallery-section">' +
              '<h3 class="gallery-section-title">' + esc(g.name) + '</h3>' +
              '<div class="gallery-grid">' +
                g.items.map(function (entry) {
                  const p = entry.page;
                  const land = p.orientation === 'landscape';
                  return (
                    '<div role="button" tabindex="0" class="gallery-card' + (p.id === state.pageId ? ' active' : '') + '" data-action="navPage" data-page="' + p.id + '" data-exit-gallery="1">' +
                      '<div class="gallery-thumb-stage' + (land ? ' landscape' : '') + '">' +
                        '<div class="gallery-scale-box">' + buildPhoneMarkup(p.id, false) + '</div>' +
                      '</div>' +
                      '<div>' +
                        '<div class="gallery-card-meta"><span class="gallery-card-title">' + entry.num + '. ' + esc(p.shortTitle) + '</span>' + (land ? '<span class="wb-nav-tag">横屏</span>' : '') + '</div>' +
                        '<div class="gallery-card-sub">' + esc(p.improvements[0]) + '</div>' +
                      '</div>' +
                    '</div>'
                  );
                }).join('') +
              '</div>' +
            '</div>'
          );
        }).join('') +
      '</div>';
    }
  }

  function renderPhoneOnly() {
    if (state.viewMode === 'gallery') {
      renderStage();
      return;
    }
    const scaler = document.querySelector('#wb-canvas .phone-scaler');
    if (scaler) {
      const vp = document.getElementById('main-app-viewport');
      const prevTop = vp ? vp.scrollTop : 0;
      scaler.innerHTML = buildPhoneMarkup(state.pageId, true);
      applyPhoneScale();
      const newVp = document.getElementById('main-app-viewport');
      if (newVp && prevTop) newVp.scrollTop = prevTop;
    } else {
      renderStage();
    }
  }

  function syncToolbarSegs() {
    document.querySelectorAll('[data-theme-btn]').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-theme-btn') === state.theme);
    });
    document.querySelectorAll('[data-view-btn]').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-view-btn') === state.viewMode);
    });
  }

  function renderAll() {
    syncToolbarSegs();
    renderSidebar();
    renderInspector();
    renderStage();
  }

  // Global Event Delegation
  document.addEventListener('click', function (e) {
    const el = e.target.closest('[data-action]');
    if (!el) return;
    if (el.getAttribute('data-action') === 'backdropClose' && e.target !== el) return;

    const act = el.getAttribute('data-action');

    if (act === 'gotoStop') {
      e.stopPropagation();
      navigateTo(el.getAttribute('data-page'));
      return;
    }
    if (act === 'goto' || act === 'navPage') {
      navigateTo(el.getAttribute('data-page'), {
        noHistory: act === 'navPage',
        exitGallery: el.getAttribute('data-exit-gallery') === '1'
      });
      return;
    }
    if (act === 'switchTab') {
      state.history = [];
      navigateTo(el.getAttribute('data-page'), { noHistory: true });
      return;
    }
    if (act === 'back') {
      navigateBack();
      return;
    }
    if (act === 'enterLocal') {
      state.loggedIn = false;
      navigateTo('home');
      showToast('已进入本地免登录媒体库');
      return;
    }
    if (act === 'doLogin') {
      state.loggedIn = true;
      navigateTo('home');
      showToast('登录成功，已同步云端片库与观看记录');
      return;
    }
    if (act === 'toggleLogin') {
      state.loggedIn = !state.loggedIn;
      state.sheet = null;
      renderPhoneOnly();
      showToast(state.loggedIn ? '已登录小林 (lin)' : '已切换为本地免登录模式');
      return;
    }
    if (act === 'triggerSync') {
      state.syncing = true;
      state.sheet = null;
      renderPhoneOnly();
      setTimeout(function () {
        state.syncing = false;
        showToast('云端片库增量同步完成');
      }, 900);
      return;
    }
    if (act === 'openMedia') {
      state.selectedMovieId = el.getAttribute('data-id') || 'm1';
      navigateTo(el.getAttribute('data-page') || 'movie-detail');
      return;
    }
    if (act === 'openCategory') {
      state.categoryName = el.getAttribute('data-cat') || '电影';
      navigateTo('category');
      return;
    }
    if (act === 'toggleCategoryView') {
      state.categoryView = state.categoryView === 'grid' ? 'list' : 'grid';
      renderPhoneOnly();
      return;
    }
    if (act === 'openSheet') {
      state.sheet = el.getAttribute('data-sheet');
      renderPhoneOnly();
      return;
    }
    if (act === 'closeSheet' || act === 'backdropClose') {
      state.sheet = null;
      renderPhoneOnly();
      return;
    }
    if (act === 'toast') {
      showToast(el.getAttribute('data-msg') || '操作成功');
      return;
    }
    if (act === 'toggle') {
      const k = el.getAttribute('data-key');
      state[k] = !state[k];
      renderPhoneOnly();
      return;
    }
    if (act === 'setState') {
      const k = el.getAttribute('data-key');
      let v = el.getAttribute('data-val');
      if (/^\d+$/.test(v) && (k === 'currentSeason' || k === 'subSize' || k === 'subBgAlpha' || k === 'playerAudio' || k === 'playerSub' || k === 'selectedVersionIdx')) {
        v = Number(v);
      } else if (v === '1') {
        v = true;
      } else if (v === '' && (k === 'touchpadMode')) {
        v = false;
      }
      state[k] = v;
      renderPhoneOnly();
      return;
    }
    if (act === 'setTheme') {
      state.theme = el.getAttribute('data-theme');
      renderAll();
      return;
    }
    if (act === 'approveQr') {
      state.sheet = null;
      showToast('已授权「客厅电视」登录，电视端正在同步');
      return;
    }
    if (act === 'openMatchSheet') {
      state.matchingItemId = el.getAttribute('data-id');
      state.sheet = 'matchPick';
      renderPhoneOnly();
      return;
    }
    if (act === 'confirmMatch') {
      state.matchedIds[el.getAttribute('data-uid')] = true;
      state.sheet = null;
      renderPhoneOnly();
      showToast('已绑定为《' + el.getAttribute('data-title') + '》');
      return;
    }
    if (act === 'resetMatched') {
      state.matchedIds = {};
      renderPhoneOnly();
      return;
    }
    if (act === 'toggleLibVis') {
      const k = el.getAttribute('data-key');
      state.libVis[k] = state.libVis[k] === false;
      renderPhoneOnly();
      return;
    }
    if (act === 'pickVersion') {
      state.selectedVersionIdx = Number(el.getAttribute('data-idx') || 0);
      state.sheet = null;
      renderPhoneOnly();
      showToast('已切换播放片源');
      return;
    }
    if (act === 'pickEpisode') {
      state.currentEpNum = Number(el.getAttribute('data-ep') || 1);
      renderPhoneOnly();
      showToast('已定位到第 ' + state.currentEpNum + ' 集');
      return;
    }
    if (act === 'pickEpisodeInPlayer') {
      state.currentEpNum = Number(el.getAttribute('data-ep') || 1);
      state.playerDrawer = '';
      renderPhoneOnly();
      showToast('正在播放第 ' + state.currentEpNum + ' 集');
      return;
    }
    if (act === 'openPlayerSheet') {
      const s = el.getAttribute('data-sheet');
      state.playerSheet = state.playerSheet === s ? '' : s;
      renderPhoneOnly();
      return;
    }
    if (act === 'closePlayerSheet' || (act === 'closePlayerSheetBackdrop' && e.target === el)) {
      state.playerSheet = '';
      renderPhoneOnly();
      return;
    }
    if (act === 'cyclePlayerSpeed') {
      const sp = ['0.75x', '1.0x', '1.25x', '1.5x', '2.0x'];
      state.playerSpeed = sp[(sp.indexOf(state.playerSpeed) + 1) % sp.length];
      renderPhoneOnly();
      return;
    }
    if (act === 'cyclePlayerZoom') {
      const zs = ['适应屏幕', '铺满屏幕', '16:9'];
      state.playerZoom = zs[(zs.indexOf(state.playerZoom) + 1) % zs.length];
      renderPhoneOnly();
      return;
    }
    if (act === 'pickLiveLineInPlayer') {
      state.activeLineIdx = Number(el.getAttribute('data-idx') || 0);
      state.playerSheet = '';
      renderPhoneOnly();
      showToast('已切换直播线路');
      return;
    }
    if (act === 'openServer') {
      const srv = P.SERVERS.find(function (s) { return s.id === el.getAttribute('data-id'); }) || P.SERVERS[0];
      state.activeServerId = srv.id;
      state.activeServerLib = srv.libraries[0].name;
      navigateTo('server-browse');
      return;
    }
    if (act === 'openServerLib') {
      e.stopPropagation();
      state.activeServerId = el.getAttribute('data-srv');
      state.activeServerLib = el.getAttribute('data-lib');
      navigateTo('server-browse');
      return;
    }
    if (act === 'pickServerLib') {
      state.activeServerLib = el.getAttribute('data-lib');
      state.sheet = null;
      renderPhoneOnly();
      return;
    }
    if (act === 'playLive') {
      state.activeChannelId = el.getAttribute('data-id');
      navigateTo('live-player');
      return;
    }
    if (act === 'openLiveLines') {
      e.stopPropagation();
      state.activeChannelId = el.getAttribute('data-id');
      state.sheet = 'liveLines';
      renderPhoneOnly();
      return;
    }
    if (act === 'pickLiveLineAndPlay') {
      state.activeLineIdx = Number(el.getAttribute('data-idx') || 0);
      state.sheet = null;
      navigateTo('live-player');
      return;
    }
    if (act === 'toggleFavChannel') {
      e.stopPropagation();
      const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === el.getAttribute('data-id'); });
      if (ch) {
        ch.fav = !ch.fav;
        renderPhoneOnly();
        showToast(ch.fav ? '已收藏 ' + ch.name : '已取消收藏');
      }
      return;
    }
    if (act === 'pickLiveChannel') {
      state.activeChannelId = el.getAttribute('data-id');
      state.playerSheet = '';
      renderPhoneOnly();
      showToast('已切换频道');
      return;
    }
    if (act === 'cycleLiveLine') {
      const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];
      state.activeLineIdx = (state.activeLineIdx + 1) % ch.lines.length;
      renderPhoneOnly();
      showToast('已切换线路：' + ch.lines[state.activeLineIdx]);
      return;
    }
    if (act === 'clearIptvSearch') {
      state.iptvQuery = '';
      renderPhoneOnly();
      return;
    }
    if (act === 'resetIptvFilter') {
      state.iptvQuery = '';
      state.iptvGroup = '全部';
      renderPhoneOnly();
      return;
    }
    if (act === 'fillSearch') {
      state.searchQuery = el.getAttribute('data-q') || '';
      renderPhoneOnly();
      return;
    }
    if (act === 'clearSearch') {
      state.searchQuery = '';
      renderPhoneOnly();
      return;
    }
    if (act === 'toggleDlPause') {
      const id = el.getAttribute('data-id');
      state.pausedDl[id] = !state.pausedDl[id];
      renderPhoneOnly();
      return;
    }
    if (act === 'pickAddMount') {
      state.addingMountName = el.getAttribute('data-name');
      state.addingMountIcon = el.getAttribute('data-icon');
      renderPhoneOnly();
      return;
    }
    if (act === 'cycleScraperLang') {
      const langs = ['简体中文 (zh-CN)', '繁體中文 (zh-TW)', '日本語 (ja-JP)', 'English (en-US)'];
      const next = (langs.indexOf(state.scraperLang) + 1) % langs.length;
      state.scraperLang = langs[next];
      renderPhoneOnly();
      return;
    }
    if (act === 'openSubSetting') {
      state.subSettingTab = el.getAttribute('data-sub') || 'subtitle';
      navigateTo('sub-settings');
      return;
    }
  });

  // Live input bindings inside phone
  document.addEventListener('input', function (e) {
    const act = e.target.getAttribute('data-action');
    if (act === 'searchInput') {
      state.searchQuery = e.target.value;
      const pos = e.target.selectionStart;
      renderPhoneOnly();
      const inp = document.querySelector('#wb-canvas [data-action="searchInput"]');
      if (inp) {
        inp.focus();
        inp.setSelectionRange(pos, pos);
      }
    } else if (act === 'iptvSearch') {
      state.iptvQuery = e.target.value;
      const pos = e.target.selectionStart;
      renderPhoneOnly();
      const inp = document.querySelector('#wb-canvas [data-action="iptvSearch"]');
      if (inp) {
        inp.focus();
        inp.setSelectionRange(pos, pos);
      }
    }
  });

  // Workbench Controls
  document.addEventListener('DOMContentLoaded', function () {
    document.querySelectorAll('[data-theme-btn]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.theme = btn.getAttribute('data-theme-btn');
        renderAll();
      });
    });

    document.querySelectorAll('[data-view-btn]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.viewMode = btn.getAttribute('data-view-btn');
        renderAll();
      });
    });

    document.getElementById('wb-nav-filter').addEventListener('input', function (e) {
      state.navFilter = e.target.value;
      renderSidebar();
    });

    document.getElementById('wb-prev-btn').addEventListener('click', function () {
      const idx = P.PAGES.findIndex(function (p) { return p.id === state.pageId; });
      if (idx > 0) navigateTo(P.PAGES[idx - 1].id, { noHistory: true });
    });

    document.getElementById('wb-next-btn').addEventListener('click', function () {
      const idx = P.PAGES.findIndex(function (p) { return p.id === state.pageId; });
      if (idx < P.PAGES.length - 1) navigateTo(P.PAGES[idx + 1].id, { noHistory: true });
    });

    document.addEventListener('keydown', function (e) {
      if (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA') return;
      const idx = P.PAGES.findIndex(function (p) { return p.id === state.pageId; });
      if (e.key === 'ArrowLeft' && idx > 0) navigateTo(P.PAGES[idx - 1].id, { noHistory: true });
      if (e.key === 'ArrowRight' && idx < P.PAGES.length - 1) navigateTo(P.PAGES[idx + 1].id, { noHistory: true });
    });

    window.addEventListener('resize', applyPhoneScale);
    renderAll();
  });
})();
