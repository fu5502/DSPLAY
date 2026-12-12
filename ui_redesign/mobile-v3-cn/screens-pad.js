/* ==========================================================================
   DSplay Pad UI Redesign (v3 CN) — Touch-Desktop Adaptive Shell & 10 Key Screens
   ========================================================================== */
(function () {
  const P = window.TTMobileProto;
  const ico = P.ico;
  const ART = P.ART;
  const BRAND = P.BRAND;

  function esc(str) {
    return String(str == null ? '' : str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  function renderSwitch(on, action, key) {
    return (
      '<button class="ios-switch' + (on ? ' on' : '') + '" data-action="' + action + '" data-key="' + esc(key) + '" aria-pressed="' + (on ? 'true' : 'false') + '">' +
        '<span class="ios-switch-knob"></span>' +
      '</button>'
    );
  }

  function renderPadPosterCard(item, opts) {
    opts = opts || {};
    const isSeries = item.kind && item.kind !== '电影' && item.kind !== '纪录片';
    const tlBadge = opts.showSource ? item.source : (item.spec && item.spec.includes('4K') ? '4K' : '');
    const trBadge = isSeries && item.updatedEpisodes
      ? '更新至' + item.updatedEpisodes + '集'
      : (item.douban ? '豆 ' + item.douban : '');
    const progHtml = item.progress > 0
      ? '<div class="poster-prog"><i style="width:' + item.progress + '%"></i></div>'
      : '';
    const gotoPage = isSeries ? 'p-series' : 'p-movie';
    return (
      '<div role="button" tabindex="0" class="poster-card pad-poster" data-action="openMedia" data-id="' + esc(item.id) + '" data-page="' + gotoPage + '">' +
        '<div class="poster-art">' +
          '<img src="' + esc(item.poster) + '" alt="' + esc(item.title) + '">' +
          (tlBadge ? '<span class="poster-badge-tl">' + esc(tlBadge) + '</span>' : '') +
          (trBadge ? '<span class="poster-badge-tr">' + esc(trBadge) + '</span>' : '') +
          progHtml +
        '</div>' +
        '<div class="poster-title">' + esc(item.title) + '</div>' +
        '<div class="poster-meta"><span>' + esc(item.year) + (opts.subExtra ? ' · ' + esc(opts.subExtra) : '') + '</span><span>' + esc(item.kind || '') + '</span></div>' +
      '</div>'
    );
  }

  function padSyncState(state) {
    if (state.syncing) {
      return { label: '同步中…', sub: '正在对齐云端数据…', cls: 'syncing' };
    }
    if (state.loggedIn) {
      return { label: '云端已对齐', sub: '上次同步 16:17', cls: 'online' };
    }
    return { label: '本地库模式', sub: '未登录 · 点击登录', cls: 'offline' };
  }

  function renderPadShell(state, meta, bodyHtml, orient) {
    if (meta.id === 'p-player') {
      return '<div class="pad-fullbleed">' + bodyHtml + '</div>';
    }

    const sync = padSyncState(state);
    const collapsed = !!state.padRailCollapsed;
    const isSubPage = meta.id === 'p-movie' || meta.id === 'p-series' || meta.id === 'p-library';
    const crumbParent = meta.id === 'p-library' ? '影视库' : (meta.id === 'p-movie' || meta.id === 'p-series' ? '影视库' : '');
    const titleHtml = isSubPage && crumbParent
      ? '<span class="pad-crumb">' + crumbParent + '</span><span class="pad-sep">/</span><strong class="pad-bar-title">' + esc(meta.shortTitle.replace(/^Pad\s*/, '')) + '</strong>'
      : '<strong class="pad-bar-title">' + esc(meta.shortTitle.replace(/^Pad\s*/, '')) + '</strong>';

    const centerSearchHtml = meta.id !== 'p-search'
      ? '<button class="pad-search-pill" data-action="goto" data-page="p-search">' +
          ico('search', 14) +
          '<span>搜索片名、演员或片源…</span>' +
          '<kbd>⌘K</kbd>' +
        '</button>'
      : '<div></div>';

    const topRightHtml =
      '<div class="pad-bar-right">' +
        '<button class="pad-icon-btn' + (state.syncing ? ' is-syncing' : '') + '" title="刷新同步" data-action="triggerSync">' + ico('refresh', 16) + '</button>' +
        '<button class="pad-icon-btn" title="远端设备控制" data-action="toast" data-msg="已连接 2 台局域网可投屏设备">' + ico('devices', 16) + '</button>' +
        '<button class="pad-icon-btn' + (meta.id === 'p-mounts' ? ' active' : '') + '" title="直达存储挂载" data-action="goto" data-page="p-mounts">' + ico('hardDrive', 16) + '</button>' +
        (orient === 'portrait'
          ? '<button class="pad-top-avatar" title="账号与同步" data-action="openSheet" data-sheet="syncInfo"><img src="' + BRAND.defaultAvatar + '" alt="默认头像"><i class="pad-user-dot ' + sync.cls + '"></i></button>'
          : '<button class="pad-icon-btn" title="扫一扫授权大屏" data-action="toast" data-msg="可在手机或 Pad 端扫码授权电视登录">' + ico('scan', 16) + '</button>') +
      '</div>';

    if (orient === 'portrait') {
      const dockTabs = [
        { id: 'discover', page: 'p-home', icon: 'library', label: '影视库' },
        { id: 'iptv', page: 'p-iptv', icon: 'tv', label: '直播' },
        { id: 'search', page: 'p-search', icon: 'search', label: '搜索' },
        { id: 'mounts', page: 'p-mounts', icon: 'hardDrive', label: '挂载' },
        { id: 'settings', page: 'p-settings', icon: 'settings', label: '设置' }
      ];
      return (
        '<div class="pad-shell portrait">' +
          '<header class="pad-topbar portrait">' +
            '<div class="pad-bar-left">' +
              (isSubPage
                ? '<button class="pad-icon-btn" data-action="back" title="返回">' + ico('back', 16) + '</button>'
                : '<img class="pad-brand-mini" src="' + BRAND.dsplay + '" alt="DSplay">') +
              titleHtml +
            '</div>' +
            '<div class="pad-bar-center">' + centerSearchHtml + '</div>' +
            topRightHtml +
          '</header>' +
          '<div class="pad-scroll-body" id="pad-scroll-body">' + bodyHtml + '</div>' +
          '<div class="pad-dock-wrap">' +
            '<div class="pad-dock">' +
              dockTabs.map(function (t) {
                const on = meta.activeTab === t.id;
                return '<button class="pad-dock-tab' + (on ? ' active' : '') + '" data-action="switchTab" data-page="' + t.page + '">' + ico(t.icon, 19) + '<span>' + t.label + '</span></button>';
              }).join('') +
            '</div>' +
          '</div>' +
        '</div>'
      );
    }

    const railNav = [
      { id: 'p-home', tab: 'discover', icon: 'home', label: '首页' },
      { id: 'p-library', tab: 'library', icon: 'library', label: '影视库', hasSubs: true },
      { id: 'p-iptv', tab: 'iptv', icon: 'tv', label: '直播 TV' },
      { id: 'p-search', tab: 'search', icon: 'search', label: '聚合搜索' },
      { id: 'p-downloads', tab: 'downloads', icon: 'download', label: '离线下载' },
      { id: 'p-mounts', tab: 'mounts', icon: 'hardDrive', label: '存储挂载' },
      { id: 'p-settings', tab: 'settings', icon: 'settings', label: '系统设置' }
    ];
    const cats = ['电影', '电视剧', '动漫', '综艺'];

    return (
      '<div class="pad-shell landscape' + (collapsed ? ' collapsed' : '') + '">' +
        '<aside class="pad-rail">' +
          '<div class="pad-rail-head">' +
            '<div class="pad-brand">' +
              '<img src="' + BRAND.dsplay + '" alt="DSplay">' +
              '<span class="pad-rail-lbl">DSplay Pad</span>' +
            '</div>' +
            '<button class="pad-icon-btn sm" title="' + (collapsed ? '展开侧栏' : '收起侧栏') + '" data-action="togglePadRail">' + ico('sidebarToggle', 15) + '</button>' +
          '</div>' +
          '<nav class="pad-rail-nav">' +
            railNav.map(function (n) {
              const active = meta.id === n.id || (n.id === 'p-library' && meta.id === 'p-library');
              const subHtml = n.hasSubs && !collapsed
                ? '<div class="pad-rail-sub">' +
                    cats.map(function (cat) {
                      const onCat = meta.id === 'p-library' && state.categoryName === cat;
                      return '<button class="pad-rail-subitem' + (onCat ? ' active' : '') + '" data-action="openPadCategory" data-cat="' + cat + '">' + cat + '</button>';
                    }).join('') +
                  '</div>'
                : '';
              return (
                '<button class="pad-rail-item' + (active ? ' active' : '') + '" data-action="goto" data-page="' + n.id + '" title="' + n.label + '">' +
                  ico(n.icon, 18) +
                  '<span class="pad-rail-lbl">' + n.label + '</span>' +
                '</button>' +
                subHtml
              );
            }).join('') +
          '</nav>' +
          '<div class="pad-rail-foot">' +
            '<button class="pad-user-card" data-action="openSheet" data-sheet="syncInfo" title="' + (state.loggedIn ? '小林 (lin)' : '本机影视库') + ' · ' + sync.label + '">' +
              '<span class="pad-user-avatar">' +
                '<img src="' + BRAND.defaultAvatar + '" alt="默认头像">' +
                '<i class="pad-user-dot ' + sync.cls + '"></i>' +
              '</span>' +
              '<span class="pad-user-meta">' +
                '<span class="pad-user-top">' +
                  '<strong>' + (state.loggedIn ? '小林 (lin)' : '本机影视库') + '</strong>' +
                  '<span class="pad-user-pill ' + sync.cls + '"><i></i><span>' + sync.label + '</span></span>' +
                '</span>' +
                '<small>' + sync.sub + '</small>' +
              '</span>' +
            '</button>' +
          '</div>' +
        '</aside>' +
        '<div class="pad-main">' +
          '<header class="pad-topbar">' +
            '<div class="pad-bar-left">' +
              (isSubPage ? '<button class="pad-icon-btn sm" data-action="back" title="返回">' + ico('back', 15) + '</button>' : '') +
              titleHtml +
            '</div>' +
            '<div class="pad-bar-center">' + centerSearchHtml + '</div>' +
            topRightHtml +
          '</header>' +
          '<div class="pad-scroll-body" id="pad-scroll-body">' + bodyHtml + '</div>' +
        '</div>' +
      '</div>'
    );
  }

  const PS = {};

  // 1. p-home
  PS['p-home'] = function (state, orient) {
    const hero = P.SERIES[0];
    const cw = [P.MOVIES[0], P.SERIES[0], P.MOVIES[2], P.MOVIES[3]];
    const colsClass = orient === 'portrait' ? 'cols-4' : 'cols-5';
    return (
      '<div class="pad-page">' +
        '<div class="pad-hero-banner" data-action="openMedia" data-id="' + hero.id + '" data-page="p-series">' +
          '<img src="' + ART.train + '" alt="">' +
          '<div class="pad-hero-scrim"></div>' +
          '<div class="pad-hero-content">' +
            '<div class="pad-hero-tags">' +
              '<span class="spec-tag accent">正在热播 · 豆瓣 9.1</span>' +
              '<span class="spec-tag">夸克网盘 · 4K 杜比视界</span>' +
              '<span class="spec-tag">更新至 16 / 24 集</span>' +
            '</div>' +
            '<h1>' + esc(hero.title) + '</h1>' +
            '<p>' + esc(hero.desc) + '</p>' +
            '<div class="pad-hero-actions">' +
              '<button class="btn-primary pad-btn-inline" data-action="gotoStop" data-page="p-player">' + ico('play', 16) + '<span>继续播放 S1E03 · 剩 18 分钟</span></button>' +
              '<button class="btn-secondary pad-btn-inline" data-action="openMedia" data-id="' + hero.id + '" data-page="p-series">' + ico('info', 16) + '<span>剧集详情与选集</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        (state.showUnmatchedBanner
          ? '<div class="amber-banner" style="margin:0 0 18px;" data-action="toast" data-msg="共有 3 个网盘文件待手动绑定剧名">' +
              '<div class="amber-banner-left">' +
                '<span style="color:var(--warn);">' + ico('warn', 18) + '</span>' +
                '<div><div class="amber-banner-title">有 3 个网盘文件未自动刮削匹配</div><div class="amber-banner-sub">点击手动指定剧名，补充海报与评分</div></div>' +
              '</div>' +
              '<button class="tool-pill" data-action="toast" data-msg="已打开待匹配文件列表">去纠偏</button>' +
            '</div>'
          : '') +
        '<div class="pad-sec-hdr">' +
          '<h3>继续观看</h3>' +
          '<button class="pad-sec-link" data-action="goto" data-page="p-library">查看全部影视 ' + ico('chevron', 13) + '</button>' +
        '</div>' +
        '<div class="pad-cw-row">' +
          cw.map(function (it) {
            const pct = it.progress || 42;
            const target = it.kind === '电影' ? 'p-movie' : 'p-series';
            return (
              '<div role="button" tabindex="0" class="pad-cw-card" data-action="openMedia" data-id="' + esc(it.id) + '" data-page="' + target + '">' +
                '<div class="pad-cw-thumb">' +
                  '<img src="' + esc(it.backdrop || it.poster) + '" alt="">' +
                  '<span class="poster-badge-tl">' + esc(it.source) + '</span>' +
                  '<span class="pad-cw-play">' + ico('play', 14) + '</span>' +
                  '<div class="poster-prog"><i style="width:' + pct + '%"></i></div>' +
                '</div>' +
                '<div class="pad-cw-info">' +
                  '<strong>' + esc(it.title) + '</strong>' +
                  '<span>' + (it.kind === '电影' ? '已播 ' + pct + '% · ' + it.duration : 'S1E03 · 剩 18 分钟') + '</span>' +
                '</div>' +
              '</div>'
            );
          }).join('') +
        '</div>' +
        '<div class="pad-sec-hdr">' +
          '<h3>电影精选 · 高清片库</h3>' +
          '<button class="pad-sec-link" data-action="openPadCategory" data-cat="电影">全部电影 ' + ico('chevron', 13) + '</button>' +
        '</div>' +
        '<div class="pad-poster-grid ' + colsClass + '">' +
          P.MOVIES.slice(0, orient === 'portrait' ? 4 : 5).map(function (m) {
            return renderPadPosterCard(m, { showSource: true });
          }).join('') +
        '</div>' +
        '<div class="pad-sec-hdr">' +
          '<h3>热播剧集 · 追更</h3>' +
          '<button class="pad-sec-link" data-action="openPadCategory" data-cat="电视剧">全部剧集 ' + ico('chevron', 13) + '</button>' +
        '</div>' +
        '<div class="pad-poster-grid ' + colsClass + '">' +
          P.SERIES.map(function (s) {
            return renderPadPosterCard(s, { showSource: true });
          }).join('') +
        '</div>' +
      '</div>'
    );
  };

  // 2. p-library
  PS['p-library'] = function (state, orient) {
    const cats = ['电影', '电视剧', '动漫', '综艺'];
    const allItems = state.categoryName === '电视剧' ? P.SERIES : P.MOVIES.concat(P.SERIES);
    const colsClass = orient === 'portrait' ? 'cols-4' : 'cols-5';
    return (
      '<div class="pad-page">' +
        '<div class="pad-toolbar">' +
          '<div class="pad-chip-row">' +
            cats.map(function (c) {
              return '<button class="chip' + (state.categoryName === c ? ' active' : '') + '" data-action="openPadCategory" data-cat="' + c + '">' + c + '</button>';
            }).join('') +
          '</div>' +
          '<div class="pad-chip-row">' +
            '<span class="pad-count-tag">共 ' + (allItems.length * 18) + ' 部 · ' + esc(state.sortBy) + '</span>' +
            '<button class="tool-pill' + (state.filterActive ? ' active' : '') + '" data-action="openSheet" data-sheet="browseFilter">' + ico('tune', 13) + '<span>复合筛选</span></button>' +
            '<button class="tool-pill" data-action="toggleCategoryView">' + ico(state.categoryView === 'grid' ? 'list' : 'grid', 13) + '<span>' + (state.categoryView === 'grid' ? '列表视图' : '海报墙') + '</span></button>' +
          '</div>' +
        '</div>' +
        (state.categoryView === 'list'
          ? '<div class="pad-list-grid">' +
              allItems.map(function (item) {
                const page = item.kind === '电影' ? 'p-movie' : 'p-series';
                return (
                  '<div role="button" tabindex="0" class="card-box pad-list-card" data-action="openMedia" data-id="' + esc(item.id) + '" data-page="' + page + '">' +
                    '<img src="' + esc(item.poster) + '" alt="">' +
                    '<div class="pad-list-body">' +
                      '<strong>' + esc(item.title) + '</strong>' +
                      '<div class="pad-list-meta">' + esc(item.year) + ' · ' + esc(item.genre || item.kind) + ' · 豆瓣 ' + esc(item.douban) + '</div>' +
                      '<p>' + esc(item.desc) + '</p>' +
                    '</div>' +
                  '</div>'
                );
              }).join('') +
            '</div>'
          : '<div class="pad-poster-grid ' + colsClass + '">' +
              allItems.map(function (it) { return renderPadPosterCard(it, { showSource: true }); }).join('') +
            '</div>') +
      '</div>'
    );
  };

  // 3. p-movie
  PS['p-movie'] = function (state, orient) {
    const m = P.MOVIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.MOVIES[0];
    const vers = m.versions || [{ id: 'v1', name: m.source + ' · ' + m.spec, detail: '4K HEVC', tag: '当前版本' }];
    const activeVer = vers[state.selectedVersionIdx % vers.length];
    return (
      '<div class="pad-detail-hero">' +
        '<img class="pad-detail-bg" src="' + esc(m.backdrop || m.poster) + '" alt="">' +
        '<div class="pad-detail-scrim"></div>' +
        '<div class="pad-detail-inner">' +
          '<img class="pad-detail-poster" src="' + esc(m.poster) + '" alt="">' +
          '<div class="pad-detail-meta">' +
            '<h1>' + esc(m.title) + '</h1>' +
            '<div class="pad-detail-tags">' +
              '<span class="spec-tag accent">' + esc(m.year) + '</span>' +
              '<span class="spec-tag">' + esc(m.duration) + '</span>' +
              '<span class="spec-tag">豆瓣 ' + esc(m.douban) + ' · TMDB ' + esc(m.tmdb) + '</span>' +
              '<span class="spec-tag">' + esc(m.genre) + '</span>' +
            '</div>' +
            '<p class="pad-detail-desc">' + esc(m.desc) + '</p>' +
            '<div class="pad-detail-actions">' +
              '<button class="btn-primary pad-btn-inline" data-action="goto" data-page="p-player">' + ico('play', 16) + '<span>' + (m.progress > 0 ? '继续播放 (' + m.progress + '%)' : '立即播放') + '</span></button>' +
              '<button class="btn-secondary pad-btn-inline" data-action="toast" data-msg="已加入 Pad 离线缓存队列">' + ico('download', 16) + '<span>缓存到本地</span></button>' +
              '<button class="btn-secondary pad-btn-inline" data-action="toggle" data-key="movieWatched">' + ico('check', 16) + '<span>' + (state.movieWatched ? '已看' : '标为已看') + '</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="pad-page">' +
        '<div class="pad-sec-hdr"><h3>片源版本直选（' + vers.length + ' 个可用）</h3><span class="pad-count-tag">当前：' + esc(activeVer.name) + '</span></div>' +
        '<div class="pad-ver-grid">' +
          vers.map(function (v, idx) {
            const on = (state.selectedVersionIdx % vers.length) === idx;
            return (
              '<button class="pad-ver-card' + (on ? ' active' : '') + '" data-action="pickVersion" data-idx="' + idx + '">' +
                '<div class="pad-ver-top"><strong>' + esc(v.name) + '</strong><span class="spec-tag' + (on ? ' accent' : '') + '">' + (on ? '已选中' : esc(v.tag)) + '</span></div>' +
                '<div class="pad-ver-sub">' + esc(v.detail) + '</div>' +
              '</button>'
            );
          }).join('') +
        '</div>' +
        '<div class="pad-sec-hdr"><h3>同片库相关推荐</h3></div>' +
        '<div class="pad-poster-grid ' + (orient === 'portrait' ? 'cols-4' : 'cols-5') + '">' +
          P.MOVIES.filter(function (x) { return x.id !== m.id; }).slice(0, orient === 'portrait' ? 4 : 5).map(function (x) {
            return renderPadPosterCard(x, { showSource: true });
          }).join('') +
        '</div>' +
      '</div>'
    );
  };

  // 4. p-series
  PS['p-series'] = function (state, orient) {
    const s = P.SERIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.SERIES[0];
    const season = state.currentSeason || 1;
    const eps = season === 2 ? s.episodes.slice(0, 4) : s.episodes;
    const epMode = state.epViewMode || 'card';
    const cardCols = orient === 'portrait' ? 'cols-3' : 'cols-4';
    const numCols = orient === 'portrait' ? 'cols-4' : 'cols-6';

    return (
      '<div class="pad-detail-hero">' +
        '<img class="pad-detail-bg" src="' + esc(s.backdrop || s.poster) + '" alt="">' +
        '<div class="pad-detail-scrim"></div>' +
        '<div class="pad-detail-inner">' +
          '<img class="pad-detail-poster" src="' + esc(s.poster) + '" alt="">' +
          '<div class="pad-detail-meta">' +
            '<h1>' + esc(s.title) + '</h1>' +
            '<div class="pad-detail-tags">' +
              '<span class="spec-tag accent">' + esc(s.year) + '</span>' +
              '<span class="spec-tag">更新至 ' + s.updatedEpisodes + ' / ' + s.totalEpisodes + ' 集</span>' +
              '<span class="spec-tag">豆瓣 ' + esc(s.douban) + '</span>' +
              '<span class="spec-tag">' + esc(s.source) + '</span>' +
            '</div>' +
            '<p class="pad-detail-desc">' + esc(s.desc) + '</p>' +
            '<div class="pad-detail-actions">' +
              '<button class="btn-primary pad-btn-inline" data-action="goto" data-page="p-player">' + ico('play', 16) + '<span>续播第 ' + state.currentEpNum + ' 集</span></button>' +
              '<button class="btn-secondary pad-btn-inline" data-action="toast" data-msg="已将本季未看分集加入离线缓存">' + ico('download', 16) + '<span>整季缓存</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="pad-page">' +
        '<div class="pad-toolbar">' +
          '<div class="pad-chip-row">' +
            (s.seasons || []).map(function (ss) {
              return '<button class="chip' + (season === ss.id ? ' active' : '') + '" data-action="setState" data-key="currentSeason" data-val="' + ss.id + '">' + esc(ss.name) + ' (' + ss.count + ')</button>';
            }).join('') +
          '</div>' +
          '<div class="pad-chip-row">' +
            '<button class="tool-pill' + (state.hideSpoilers ? ' active' : '') + '" data-action="toggle" data-key="hideSpoilers">' + ico('eyeOff', 13) + '<span>' + (state.hideSpoilers ? '防剧透已开启' : '防剧透模糊') + '</span></button>' +
            '<div class="seg-mini">' +
              '<button class="' + (epMode === 'card' ? 'active' : '') + '" data-action="setState" data-key="epViewMode" data-val="card">剧照卡</button>' +
              '<button class="' + (epMode === 'grid' ? 'active' : '') + '" data-action="setState" data-key="epViewMode" data-val="grid">集号方格</button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        (epMode === 'grid'
          ? '<div class="pad-ep-num-grid ' + numCols + '">' +
              eps.map(function (ep) {
                const cur = ep.num === state.currentEpNum;
                const statusHtml = cur
                  ? '<span class="pad-ep-pill cur">在看</span>'
                  : (ep.isNew ? '<span class="pad-ep-pill cur">最新</span>' : (ep.watched ? '<span class="pad-ep-pill ok">已看</span>' : ''));
                return (
                  '<button class="pad-ep-num-btn' + (cur ? ' current' : '') + '" data-action="goto" data-page="p-player">' +
                    '<div class="pad-ep-num-top"><strong>第 ' + ep.num + ' 集</strong>' + statusHtml + '</div>' +
                    '<div class="pad-ep-num-meta"><span>' + esc(ep.title) + '</span><span>' + esc(ep.duration) + '</span></div>' +
                    (cur && ep.progress > 0 ? '<div class="poster-prog"><i style="width:' + ep.progress + '%"></i></div>' : '') +
                  '</button>'
                );
              }).join('') +
            '</div>'
          : '<div class="pad-ep-card-grid ' + cardCols + '">' +
              eps.slice(0, 8).map(function (ep) {
                const cur = ep.num === state.currentEpNum;
                const blur = state.hideSpoilers && !ep.watched && !cur;
                return (
                  '<div role="button" tabindex="0" class="pad-ep-card' + (cur ? ' current' : '') + '" data-action="goto" data-page="p-player">' +
                    '<div class="pad-ep-thumb' + (blur ? ' spoiler-blur' : '') + '">' +
                      '<img src="' + ART.train + '" alt="">' +
                      '<span class="poster-badge-tl">E' + String(ep.num).padStart(2, '0') + '</span>' +
                      (cur ? '<span class="poster-badge-tr" style="background:var(--accent);color:var(--on-accent);">在看</span>' : '<span class="poster-badge-tr">' + esc(ep.duration) + '</span>') +
                      (ep.progress > 0 ? '<div class="poster-prog"><i style="width:' + ep.progress + '%"></i></div>' : '') +
                    '</div>' +
                    '<div class="pad-ep-body">' +
                      '<strong>' + ep.num + '. ' + esc(ep.title) + '</strong>' +
                      '<p class="' + (blur ? 'spoiler-blur' : '') + '">' + (blur ? '开启防剧透保护，点击播放查看' : esc(ep.desc)) + '</p>' +
                    '</div>' +
                  '</div>'
                );
              }).join('') +
            '</div>') +
      '</div>'
    );
  };

  // 5. p-player
  PS['p-player'] = function (state) {
    const s = P.SERIES[0];
    const drawer = state.padPlayerDrawer || '';
    const drawerContent = {
      episodes:
        '<div class="pad-drawer-grid">' +
          s.episodes.slice(0, 12).map(function (ep) {
            const on = ep.num === state.currentEpNum;
            return '<button class="pad-drawer-ep' + (on ? ' active' : '') + '" data-action="pickEpisode" data-ep="' + ep.num + '"><strong>E' + String(ep.num).padStart(2, '0') + '</strong><span>' + esc(ep.title) + '</span></button>';
          }).join('') +
        '</div>',
      subtitle:
        '<div class="m3-group" style="margin:0;">' +
          ['简体中文 · ASS 特效字幕（已选中）', '中英双语 · SRT 外挂', '自动匹配云端字幕库', '关闭字幕'].map(function (lbl, idx) {
            return '<button class="m3-tile" data-action="toast" data-msg="已切换字幕：' + lbl + '"><div class="m3-tile-body"><div class="m3-tile-title">' + lbl + '</div></div>' + (idx === 0 ? ico('check', 15) : '') + '</button>';
          }).join('') +
        '</div>',
      danmaku:
        '<div class="m3-group" style="margin:0;">' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">显示视频弹幕</div><div class="m3-tile-sub">仅展示顶部 1/3 区域防遮挡</div></div>' + renderSwitch(state.danmakuOn, 'toggle', 'danmakuOn') + '</div>' +
          '<button class="m3-tile" data-action="toast" data-msg="弹幕不透明度已调整为 75%"><div class="m3-tile-body"><div class="m3-tile-title">弹幕透明度</div><div class="m3-tile-sub">75% · 推荐</div></div>' + ico('chevron', 14) + '</button>' +
          '<button class="m3-tile" data-action="toast" data-msg="已屏蔽剧透与滚动底部弹幕"><div class="m3-tile-body"><div class="m3-tile-title">防剧透与区域屏蔽</div><div class="m3-tile-sub">半屏显示</div></div>' + ico('chevron', 14) + '</button>' +
        '</div>',
      tracks:
        '<div class="m3-group" style="margin:0;">' +
          ['夸克网盘 · 4K 杜比视界原盘 (当前)', '家庭 NAS (SMB) · 1080P 蓝光', '倍速：1.0x 正常', '倍速：1.5x 追剧'].map(function (t, idx) {
            return '<button class="m3-tile" data-action="toast" data-msg="已切换：' + t + '"><div class="m3-tile-body"><div class="m3-tile-title">' + t + '</div></div>' + (idx === 0 ? ico('check', 15) : '') + '</button>';
          }).join('') +
        '</div>'
    };

    return (
      '<div class="pad-player-stage">' +
        '<img class="pad-player-video" src="' + ART.train + '" alt="">' +
        '<div class="pad-player-scrim"></div>' +
        (state.danmakuOn
          ? '<div class="pad-danmaku-layer">' +
              '<span style="top:14%;left:14%;">这个站台长镜头摄影绝了！</span>' +
              '<span style="top:22%;left:52%;color:#ffd280;">4K 原盘画质太清晰了</span>' +
              '<span style="top:30%;left:28%;">终于等来第 ' + state.currentEpNum + ' 集</span>' +
            '</div>'
          : '') +
        '<div class="pad-player-top">' +
          '<button class="pad-player-pill" data-action="back">' + ico('back', 16) + '<span>春日列车 · S1E0' + state.currentEpNum + ' 迟来的信</span></button>' +
          '<div class="pad-chip-row">' +
            '<span class="pad-player-badge">4K DV · 直链</span>' +
            '<button class="pad-player-pill' + (drawer === 'episodes' ? ' active' : '') + '" data-action="setPadPlayerDrawer" data-drawer="episodes">选集</button>' +
            '<button class="pad-player-pill' + (drawer === 'subtitle' ? ' active' : '') + '" data-action="setPadPlayerDrawer" data-drawer="subtitle">字幕</button>' +
            '<button class="pad-player-pill' + (drawer === 'danmaku' ? ' active' : '') + '" data-action="setPadPlayerDrawer" data-drawer="danmaku">弹幕</button>' +
            '<button class="pad-player-pill' + (drawer === 'tracks' ? ' active' : '') + '" data-action="setPadPlayerDrawer" data-drawer="tracks">换源 / 倍速</button>' +
          '</div>' +
        '</div>' +
        '<div class="pad-player-sub' + (drawer ? ' with-drawer' : '') + '">“下一站停靠之前，先把这封信读完。”</div>' +
        '<div class="pad-player-bottom">' +
          '<div class="pad-player-seek">' +
            '<span>18:24</span>' +
            '<div class="pad-seek-bar"><i style="width:42%"></i><em></em></div>' +
            '<span>44:10</span>' +
          '</div>' +
          '<div class="pad-player-ctrl-row">' +
            '<div class="pad-chip-row">' +
              '<button class="pad-player-ico" data-action="toggle" data-key="playerPaused">' + ico(state.playerPaused ? 'play' : 'pause', 19) + '</button>' +
              '<button class="pad-player-ico" data-action="toast" data-msg="已快进 15 秒">' + ico('forward', 17) + '</button>' +
              '<button class="pad-player-pill" data-action="toast" data-msg="已自动跳过片头 01:28">跳过片头</button>' +
              '<button class="pad-player-pill" data-action="pickEpisode" data-ep="' + ((state.currentEpNum % 12) + 1) + '">' + ico('next', 14) + '<span>下一集</span></button>' +
            '</div>' +
            '<div class="pad-chip-row">' +
              '<button class="pad-player-pill" data-action="toggle" data-key="danmakuOn">' + ico('danmaku', 14) + '<span>' + (state.danmakuOn ? '弹幕开' : '弹幕关') + '</span></button>' +
              '<button class="pad-player-pill" data-action="toast" data-msg="已切换为 1.25x 播放">1.0x</button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        (drawer
          ? '<aside class="pad-player-drawer">' +
              '<div class="pad-drawer-hdr">' +
                '<strong>' + ({ episodes: '分集列表（第 1 季）', subtitle: '字幕设置', danmaku: '弹幕控制', tracks: '片源版本与倍速' }[drawer] || '控制') + '</strong>' +
                '<button class="pad-icon-btn sm" data-action="setPadPlayerDrawer" data-drawer="">' + ico('close', 14) + '</button>' +
              '</div>' +
              '<div class="pad-drawer-body">' + (drawerContent[drawer] || '') + '</div>' +
            '</aside>'
          : '') +
      '</div>'
    );
  };

  // 6. p-iptv
  PS['p-iptv'] = function (state, orient) {
    const groups = ['全部', '央视频道', '地方卫视', '影视轮播'];
    const chs = P.IPTV_CHANNELS.filter(function (c) {
      const okGrp = state.iptvGroup === '全部' || c.group === state.iptvGroup;
      const okQ = !state.iptvQuery || c.name.toLowerCase().includes(state.iptvQuery.toLowerCase());
      return okGrp && okQ;
    });
    const cur = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];

    return (
      '<div class="pad-split ' + orient + '">' +
        '<div class="pad-split-left">' +
          '<div class="pad-iptv-search">' +
            ico('search', 14) +
            '<input type="text" placeholder="搜索直播频道或节目…" value="' + esc(state.iptvQuery) + '" data-action="iptvSearch">' +
          '</div>' +
          '<div class="pad-chip-row" style="margin:10px 0;">' +
            groups.map(function (g) {
              return '<button class="chip' + (state.iptvGroup === g ? ' active' : '') + '" data-action="setState" data-key="iptvGroup" data-val="' + esc(g) + '">' + esc(g) + '</button>';
            }).join('') +
          '</div>' +
          '<div class="pad-channel-list">' +
            chs.map(function (c) {
              const on = c.id === cur.id;
              return (
                '<button class="pad-channel-row' + (on ? ' active' : '') + '" data-action="setState" data-key="activeChannelId" data-val="' + esc(c.id) + '">' +
                  '<span class="pad-ch-badge" style="background:' + esc(c.color) + ';">' + esc(c.code) + '</span>' +
                  '<span class="pad-ch-meta">' +
                    '<strong>' + esc(c.name) + ' <em class="spec-tag">' + esc(c.quality) + '</em></strong>' +
                    '<small>' + esc(c.now) + '</small>' +
                  '</span>' +
                '</button>'
              );
            }).join('') +
          '</div>' +
        '</div>' +
        '<div class="pad-split-right">' +
          '<div class="pad-live-stage">' +
            '<img src="' + ART.opera + '" alt="">' +
            '<div class="pad-live-scrim"></div>' +
            '<div class="pad-live-top">' +
              '<span class="spec-tag accent">LIVE · ' + esc(cur.name) + '</span>' +
              '<button class="pad-player-pill" data-action="goto" data-page="p-player">' + ico('fullscreen', 14) + '<span>全屏观看</span></button>' +
            '</div>' +
            '<div class="pad-live-bottom">' +
              '<div style="font-size:17px;font-weight:800;">正在播出：' + esc(cur.now) + '</div>' +
              '<div style="font-size:12px;color:rgba(255,255,255,0.75);margin-top:4px;">稍后接档：' + esc(cur.next) + '</div>' +
              '<div class="poster-prog" style="position:relative;margin-top:10px;border-radius:99px;"><i style="width:' + cur.epgPct + '%"></i></div>' +
            '</div>' +
          '</div>' +
          '<div class="card-box" style="margin:14px 0 0;">' +
            '<div style="font-size:13px;font-weight:700;margin-bottom:8px;">切换直播线路（' + cur.lines.length + ' 条可用）</div>' +
            '<div class="pad-chip-row">' +
              cur.lines.map(function (ln, idx) {
                return '<button class="chip' + (state.activeLineIdx === idx ? ' active' : '') + '" data-action="setState" data-key="activeLineIdx" data-val="' + idx + '">' + esc(ln) + '</button>';
              }).join('') +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 7. p-search
  PS['p-search'] = function (state, orient) {
    const q = (state.searchQuery || '').trim().toLowerCase();
    const types = ['全部', '电影', '剧集', '演职员'];
    const pool = P.MOVIES.concat(P.SERIES);
    const hits = pool.filter(function (it) {
      const okType = state.searchType === '全部' || (state.searchType === '电影' && it.kind === '电影') || (state.searchType === '剧集' && it.kind !== '电影');
      const okQ = !q || (it.title + it.source + (it.genre || '')).toLowerCase().includes(q);
      return okType && okQ;
    });

    return (
      '<div class="pad-page">' +
        '<div class="pad-search-hero">' +
          '<div class="pad-search-input-box">' +
            ico('search', 18) +
            '<input type="text" value="' + esc(state.searchQuery) + '" placeholder="搜索电影、剧集、演员或网盘文件名…" data-action="searchInput">' +
            (state.searchQuery ? '<button class="pad-icon-btn sm" data-action="setState" data-key="searchQuery" data-val="">' + ico('close', 13) + '</button>' : '') +
          '</div>' +
          '<div class="pad-chip-row" style="margin-top:12px;">' +
            types.map(function (tp) {
              return '<button class="chip' + (state.searchType === tp ? ' active' : '') + '" data-action="setState" data-key="searchType" data-val="' + tp + '">' + tp + '</button>';
            }).join('') +
            '<span class="pad-count-tag" style="margin-left:auto;">命中 ' + hits.length + ' 条结果</span>' +
          '</div>' +
        '</div>' +
        '<div class="pad-poster-grid ' + (orient === 'portrait' ? 'cols-4' : 'cols-5') + '">' +
          (hits.length ? hits : pool).map(function (it) {
            return renderPadPosterCard(it, { showSource: true });
          }).join('') +
        '</div>' +
      '</div>'
    );
  };

  // 8. p-downloads
  PS['p-downloads'] = function (state, orient) {
    const tabs = [
      { id: 'queue', label: '下载队列 (2)' },
      { id: 'series', label: '已缓存剧集' },
      { id: 'movies', label: '已缓存电影' },
      { id: 'music', label: '无损音乐' }
    ];
    const dlTab = state.dlTab || 'queue';
    let bodyHtml = '';
    if (dlTab === 'queue') {
      bodyHtml =
        '<div class="pad-dl-grid">' +
          P.DOWNLOADS.queue.map(function (d) {
            const paused = !!state.pausedDl[d.id];
            return (
              '<div class="card-box pad-dl-card">' +
                '<img src="' + esc(d.poster) + '" alt="">' +
                '<div style="flex:1;min-width:0;">' +
                  '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;">' +
                    '<strong style="font-size:14px;">' + esc(d.title) + '</strong>' +
                    '<button class="tool-pill" data-action="toggleDlPause" data-id="' + d.id + '">' + (paused ? '继续' : '暂停') + '</button>' +
                  '</div>' +
                  '<div style="font-size:11.5px;color:var(--text-muted);margin-top:4px;">' + esc(d.source) + ' · ' + esc(d.size) + '</div>' +
                  '<div class="poster-prog" style="position:relative;margin-top:10px;border-radius:99px;"><i style="width:' + d.pct + '%"></i></div>' +
                  '<div style="font-size:11px;color:var(--accent);margin-top:5px;">' + (paused ? '已暂停' : esc(d.speed)) + '</div>' +
                '</div>' +
              '</div>'
            );
          }).join('') +
        '</div>';
    } else {
      const list = P.DOWNLOADS[dlTab] || P.DOWNLOADS.movies;
      bodyHtml =
        '<div class="pad-poster-grid ' + (orient === 'portrait' ? 'cols-3' : 'cols-4') + '">' +
          list.map(function (it) {
            return (
              '<div role="button" tabindex="0" class="poster-card pad-poster" data-action="goto" data-page="p-player">' +
                '<div class="poster-art"><img src="' + esc(it.poster) + '" alt=""><span class="poster-badge-tl">' + esc(it.source || 'FLAC') + '</span></div>' +
                '<div class="poster-title">' + esc(it.title) + '</div>' +
                '<div class="poster-meta"><span>' + esc(it.sub) + '</span></div>' +
              '</div>'
            );
          }).join('') +
        '</div>';
    }

    return (
      '<div class="pad-page">' +
        '<div class="card-box pad-dl-summary">' +
          '<div style="flex:1;min-width:240px;">' +
            '<div style="font-size:14px;font-weight:800;">Pad 本地离线缓存 · 已用 31.4 GB / 可用 186 GB</div>' +
            '<div class="poster-prog" style="position:relative;margin-top:8px;height:6px;border-radius:99px;"><i style="width:17%"></i></div>' +
          '</div>' +
          '<div style="display:flex;align-items:center;gap:10px;">' +
            '<span style="font-size:12.5px;font-weight:600;">仅 Wi-Fi 下载</span>' +
            renderSwitch(state.wifiOnlyDl, 'toggle', 'wifiOnlyDl') +
          '</div>' +
        '</div>' +
        '<div class="pad-chip-row" style="margin:14px 0;">' +
          tabs.map(function (t) {
            return '<button class="chip' + (dlTab === t.id ? ' active' : '') + '" data-action="setState" data-key="dlTab" data-val="' + t.id + '">' + t.label + '</button>';
          }).join('') +
        '</div>' +
        bodyHtml +
      '</div>'
    );
  };

  // 9. p-mounts (Master-Detail: Mount Cards + File Browser + Scan Capability Rules)
  PS['p-mounts'] = function (state, orient) {
    const activeMt = P.MOUNTS.find(function (m) { return m.id === state.selectedMountId; }) || P.MOUNTS[0];
    return (
      '<div class="pad-split mounts ' + orient + '">' +
        '<div class="pad-split-left">' +
          '<div class="card-box" style="margin:0 0 12px;background:var(--accent-soft);border-color:rgba(255,126,87,0.35);">' +
            '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;">' +
              '<div><strong style="font-size:13.5px;color:var(--accent);">已挂载 4 个存储源</strong><div style="font-size:11px;color:var(--text-secondary);margin-top:2px;">共索引 750 个视频文件</div></div>' +
              '<button class="tool-pill active" data-action="toast" data-msg="已打开添加网盘/NAS向导">+ 添加挂载</button>' +
            '</div>' +
          '</div>' +
          '<div class="pad-mount-list">' +
            P.MOUNTS.map(function (mt) {
              const on = mt.id === activeMt.id;
              return (
                '<div role="button" tabindex="0" class="card-box pad-mount-card' + (on ? ' active' : '') + '" data-action="selectPadMount" data-mount-id="' + esc(mt.id) + '">' +
                  '<div style="display:flex;align-items:center;gap:10px;">' +
                    '<div class="drive-badge">' + (mt.icon ? '<img src="' + mt.icon + '" alt="">' : ico(mt.icoName || 'server', 18)) + '</div>' +
                    '<div style="flex:1;min-width:0;">' +
                      '<div style="display:flex;justify-content:space-between;align-items:center;gap:6px;">' +
                        '<strong style="font-size:13.5px;">' + esc(mt.name) + '</strong>' +
                        '<span class="spec-tag' + (mt.warn ? '' : ' accent') + '" style="' + (mt.warn ? 'background:var(--warn-soft);color:var(--warn);' : '') + '">' + (mt.warn ? '需续期' : '在线') + '</span>' +
                      '</div>' +
                      '<div style="font-size:11px;color:var(--text-muted);margin-top:2px;">' + esc(mt.usedLabel) + '</div>' +
                    '</div>' +
                  '</div>' +
                  '<div class="poster-prog" style="position:relative;margin-top:8px;border-radius:99px;"><i style="width:' + mt.quotaPct + '%"></i></div>' +
                  '<div class="pad-mount-actions">' +
                    '<span style="font-size:11px;color:var(--text-muted);margin-right:auto;">' + mt.videoCount + ' 个视频 · ' + esc(mt.speed) + '</span>' +
                    (mt.supportsIncremental
                      ? '<button class="mini-action-btn" data-action="toastStop" data-msg="已启动 ' + esc(mt.name) + ' 增量扫描">' + ico('refresh', 12) + '<span>增量扫描</span></button>'
                      : '') +
                    '<button class="mini-action-btn" data-action="requestFullScan" data-mount-id="' + esc(mt.id) + '">' + ico('scan', 12) + '<span>全盘扫描</span></button>' +
                  '</div>' +
                '</div>'
              );
            }).join('') +
          '</div>' +
        '</div>' +
        '<div class="pad-split-right">' +
          '<div class="card-box pad-browser-card">' +
            '<div class="pad-browser-hdr">' +
              '<div>' +
                '<div style="font-size:15px;font-weight:800;">' + esc(activeMt.name) + ' · 文件直览</div>' +
                '<div style="font-size:11.5px;color:var(--text-muted);margin-top:2px;">路径：' + esc(activeMt.path) + '</div>' +
              '</div>' +
              '<div class="pad-chip-row">' +
                (activeMt.supportsIncremental
                  ? '<button class="tool-pill" data-action="toast" data-msg="正在增量扫描 ' + esc(activeMt.name) + '">' + ico('refresh', 13) + '<span>增量扫描</span></button>'
                  : '<span class="pad-count-tag">该网盘不支持增量</span>') +
                '<button class="tool-pill active" data-action="requestFullScan" data-mount-id="' + esc(activeMt.id) + '">' + ico('scan', 13) + '<span>全盘扫描</span></button>' +
              '</div>' +
            '</div>' +
            '<div class="pad-file-table">' +
              (activeMt.files || []).map(function (f) {
                return (
                  '<button class="pad-file-row" data-action="' + (f.page ? 'openMedia' : 'toast') + '" data-id="' + esc(f.mediaId || 'm1') + '" data-page="' + esc(f.page || '') + '" data-msg="已打开文件夹：' + esc(f.name) + '">' +
                    '<span class="m3-tile-ico">' + ico(f.isDir ? 'folder' : 'play', 16) + '</span>' +
                    '<span style="flex:1;min-width:0;text-align:left;">' +
                      '<strong style="display:block;font-size:13px;">' + esc(f.name) + '</strong>' +
                      '<small style="font-size:11px;color:var(--text-muted);">' + esc(f.meta) + '</small>' +
                    '</span>' +
                    '<span style="font-size:11px;color:var(--text-muted);">' + esc(f.date) + '</span>' +
                    ico('chevron', 14) +
                  '</button>'
                );
              }).join('') +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 10. p-settings (TOC + Flat Cards + Account Card + Sign-Out Confirmation)
  PS['p-settings'] = function (state, orient) {
    const sections = [
      { id: 'account', label: '账号与同步' },
      { id: 'sources', label: '片源与服务器' },
      { id: 'appearance', label: '外观主题' },
      { id: 'playback', label: '视频播放' },
      { id: 'scraper', label: '刮削配置' },
      { id: 'downloads', label: '离线下载' },
      { id: 'controls', label: '手势与关于' }
    ];
    const curSec = state.padSettingsSec || 'account';

    return (
      '<div class="pad-settings-wrap ' + orient + '">' +
        '<aside class="pad-settings-toc">' +
          sections.map(function (sec) {
            return '<button class="pad-toc-item' + (curSec === sec.id ? ' active' : '') + '" data-action="setState" data-key="padSettingsSec" data-val="' + sec.id + '">' + esc(sec.label) + '</button>';
          }).join('') +
        '</aside>' +
        '<div class="pad-settings-body">' +
          '<div class="card-box">' +
            '<div style="display:flex;justify-content:space-between;align-items:center;gap:12px;flex-wrap:wrap;">' +
              '<div style="display:flex;align-items:center;gap:12px;">' +
                '<div class="avatar-btn" style="width:46px;height:46px;"><img src="' + BRAND.defaultAvatar + '" alt="默认头像"></div>' +
                '<div>' +
                  '<div style="display:flex;align-items:center;gap:8px;">' +
                    '<strong style="font-size:15px;">' + (state.loggedIn ? '小林 (lin)' : '当前为本地免登录模式') + '</strong>' +
                    '<span class="pad-user-pill ' + padSyncState(state).cls + '"><i></i><span>' + padSyncState(state).label + '</span></span>' +
                  '</div>' +
                  '<div style="font-size:12px;color:var(--text-muted);margin-top:3px;">' + (state.loggedIn ? '已对齐 328 部影片与 4 个存储源 · 上次同步 16:17' : '无需强制登录即可使用本地影视库') + '</div>' +
                '</div>' +
              '</div>' +
              '<div class="pad-chip-row">' +
                (state.loggedIn
                  ? '<button class="tool-pill active" data-action="triggerSync">' + ico('refresh', 13) + '<span>立即同步</span></button>' +
                    '<button class="tool-pill danger" data-action="requestSignOut">' + ico('lock', 13) + '<span>退出当前云账号</span></button>'
                  : '<button class="tool-pill active" data-action="toggleLogin">登录云端账号</button>') +
              '</div>' +
            '</div>' +
          '</div>' +
          '<div class="pad-settings-title">片源与服务器</div>' +
          '<div class="card-box pad-set-row-grid">' +
            '<button class="m3-tile" data-action="goto" data-page="p-mounts"><div class="m3-tile-ico">' + ico('hardDrive', 16) + '</div><div class="m3-tile-body"><div class="m3-tile-title">存储挂载管理</div><div class="m3-tile-sub">夸克、阿里云盘、115、SMB · 4 个在线</div></div>' + ico('chevron', 15) + '</button>' +
            '<button class="m3-tile" data-action="goto" data-page="p-iptv"><div class="m3-tile-ico">' + ico('tv', 16) + '</div><div class="m3-tile-body"><div class="m3-tile-title">外部服务器与 IPTV 源</div><div class="m3-tile-sub">Emby / Jellyfin / M3U 订阅</div></div>' + ico('chevron', 15) + '</button>' +
          '</div>' +
          '<div class="pad-settings-title">外观主题（实时预览）</div>' +
          '<div class="pad-theme-grid">' +
            [
              { id: 'dark', name: '影院深色', desc: '推荐日常观影', bg: '#0e1015', dot: '#ff7e57' },
              { id: 'oled', name: 'OLED 纯黑', desc: 'iPad Pro 极夜屏', bg: '#000000', dot: '#ff7e57' },
              { id: 'light', name: '清透浅色', desc: '白天阅读模式', bg: '#f3f5f8', dot: '#ef6337' }
            ].map(function (th) {
              const on = state.theme === th.id;
              return (
                '<button class="pad-theme-card' + (on ? ' active' : '') + '" data-action="setTheme" data-theme="' + th.id + '">' +
                  '<span class="pad-theme-swatch" style="background:' + th.bg + ';"><i style="background:' + th.dot + ';"></i></span>' +
                  '<strong>' + th.name + '</strong>' +
                  '<small>' + th.desc + '</small>' +
                '</button>'
              );
            }).join('') +
          '</div>' +
          '<div class="pad-settings-title">播放、下载与触控</div>' +
          '<div class="m3-group" style="margin:0;">' +
            '<div class="m3-tile"><div class="m3-tile-ico">' + ico('download', 16) + '</div><div class="m3-tile-body"><div class="m3-tile-title">仅在 Wi-Fi 下离线下载</div><div class="m3-tile-sub">防止外出使用蜂窝流量缓存 4K 原盘</div></div>' + renderSwitch(state.wifiOnlyDl, 'toggle', 'wifiOnlyDl') + '</div>' +
            '<div class="m3-tile"><div class="m3-tile-ico">' + ico('danmaku', 16) + '</div><div class="m3-tile-body"><div class="m3-tile-title">播放器默认开启弹幕</div><div class="m3-tile-sub">自动过滤剧透与顶部防遮挡</div></div>' + renderSwitch(state.danmakuOn, 'toggle', 'danmakuOn') + '</div>' +
            '<div class="m3-tile"><div class="m3-tile-ico">' + ico('eyeOff', 16) + '</div><div class="m3-tile-body"><div class="m3-tile-title">未看分集默认防剧透模糊</div><div class="m3-tile-sub">剧集详情页隐藏未看剧照与简介</div></div>' + renderSwitch(state.hideSpoilers, 'toggle', 'hideSpoilers') + '</div>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  P.renderPadShell = renderPadShell;
  P.padScreens = PS;
})();
