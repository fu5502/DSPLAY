/* ==========================================================================
   DSplay Desktop UI Redesign (v3 CN) — 14 Desktop Screens (1280x760)
   ========================================================================== */
(function () {
  const P = window.TTWideProto;
  const ico = P.ico;
  const ART = P.ART;
  const BRAND = P.BRAND;
  const esc = P.helpers.esc;

  function renderSwitch(on, action, key) {
    return (
      '<button class="ios-switch' + (on ? ' on' : '') + '" data-action="' + action + '" data-key="' + esc(key) + '" aria-pressed="' + (on ? 'true' : 'false') + '">' +
        '<span class="ios-switch-knob"></span>' +
      '</button>'
    );
  }

  function renderVisualSwitch(on) {
    return (
      '<span class="ios-switch' + (on ? ' on' : '') + '" aria-hidden="true">' +
        '<span class="ios-switch-knob"></span>' +
      '</span>'
    );
  }

  function renderPosterCard(item, opts) {
    opts = opts || {};
    const isSeries = item.kind && item.kind !== '电影' && item.kind !== '纪录片';
    const tlBadge = opts.showSource ? item.source : (item.spec && item.spec.includes('4K') ? '4K' : '');
    const trBadge = isSeries && item.updatedEpisodes
      ? '更新至' + item.updatedEpisodes + '集'
      : (item.douban ? '豆 ' + item.douban : '');
    const progHtml = item.progress > 0
      ? '<div class="poster-prog"><i style="width:' + item.progress + '%"></i></div>'
      : '';
    const gotoPage = isSeries ? 'd-series' : 'd-movie';
    const metaLeft = opts.showSource
      ? esc(item.year) + (item.spec ? ' · ' + esc(item.spec).replace(' · ', ' ') : '')
      : esc(item.year) + ' · ' + esc(item.source || '');
    return (
      '<div role="button" tabindex="0" class="d-poster-card" data-action="openMedia" data-id="' + esc(item.id) + '" data-page="' + gotoPage + '">' +
        '<div class="d-poster-art">' +
          '<img src="' + esc(item.poster) + '" alt="' + esc(item.title) + '">' +
          (tlBadge ? '<span class="poster-badge-tl">' + esc(tlBadge) + '</span>' : '') +
          (trBadge ? '<span class="poster-badge-tr">' + esc(trBadge) + '</span>' : '') +
          '<span class="d-poster-play">' + ico('play', 14) + '</span>' +
          progHtml +
        '</div>' +
        '<div class="d-poster-title">' + esc(item.title) + '</div>' +
        '<div class="d-poster-meta"><span>' + metaLeft + '</span><span>' + esc(item.kind || '') + '</span></div>' +
      '</div>'
    );
  }

  function renderDesktopShell(state, meta, bodyHtml) {
    const collapsed = !!state.dSidebarCollapsed;
    const navItems = [
      { id: 'd-home', icon: 'home', label: '发现首页' },
      { id: 'd-library', icon: 'library', label: '影视库' },
      { id: 'd-mounts', icon: 'server', label: '片源与服务器' },
      { id: 'd-iptv', icon: 'tv', label: 'IPTV 直播' },
      { id: 'd-search', icon: 'search', label: '全局搜索' },
      { id: 'd-downloads', icon: 'download', label: '离线下载' },
      { id: 'd-settings', icon: 'settings', label: '系统设置' }
    ];
    const isSubtitlePage = meta.id === 'd-subtitle';
    const activeNav = isSubtitlePage ? 'd-subtitle' : (meta.navId || meta.id);
    const isSubPage = !!(meta.navId && meta.navId !== meta.id);
    const navMeta = navItems.find(function (n) { return n.id === (meta.navId || meta.id); });
    const titleHtml = isSubPage && navMeta
      ? '<span class="d-win-crumb">' + esc(navMeta.label) + '</span><span class="d-win-sep">/</span><span class="d-win-title">' + esc(meta.shortTitle) + '</span>'
      : '<span class="d-win-title">' + esc(navMeta ? navMeta.label : meta.shortTitle) + '</span>';

    return (
      '<div class="d-shell' + (collapsed ? ' collapsed' : '') + '">' +
        '<aside class="d-rail">' +
          '<div class="d-rail-head">' +
            '<div class="d-brand-row">' +
              '<img class="d-brand-ico" src="' + BRAND.dsplay + '" alt="DSplay">' +
              '<span class="d-brand-name">DSplay</span>' +
            '</div>' +
            '<button class="d-icon-btn sm" title="' + (collapsed ? '展开侧栏' : '收起侧栏') + '" aria-label="' + (collapsed ? '展开侧栏' : '收起侧栏') + '" data-action="toggle" data-key="dSidebarCollapsed">' + ico('sidebar', 15) + '</button>' +
          '</div>' +
          '<nav class="d-rail-nav">' +
            navItems.map(function (n) {
              const on = activeNav === n.id;
              return (
                '<button class="d-rail-item' + (on ? ' active' : '') + '"' + (on ? ' aria-current="page"' : '') + ' title="' + n.label + '" data-action="goto" data-page="' + n.id + '">' +
                  ico(n.icon, 18) +
                  '<span class="d-rail-lbl">' + n.label + '</span>' +
                '</button>'
              );
            }).join('') +
          '</nav>' +
          '<div class="d-rail-foot">' +
            '<button class="d-rail-item' + (isSubtitlePage ? ' active' : '') + '"' + (isSubtitlePage ? ' aria-current="page"' : '') + ' title="外观与字幕预览" data-action="goto" data-page="d-subtitle">' +
              ico('palette', 17) +
              '<span class="d-rail-lbl">外观与字幕</span>' +
            '</button>' +
            '<button class="d-user-card" data-action="openModal" data-modal="syncInfo">' +
              '<span class="d-avatar"><img src="' + BRAND.defaultAvatar + '" alt="默认头像"></span>' +
              '<span class="d-user-meta">' +
                '<span class="d-user-top">' +
                  '<strong>' + (state.loggedIn ? '小林 (lin)' : '本机媒体库') + '</strong>' +
                  '<span class="d-user-sync-pill' + (state.syncing ? ' syncing' : (state.loggedIn ? '' : ' offline')) + '"><i></i><span>' + (state.syncing ? '同步中…' : (state.loggedIn ? '云端已对齐' : '本地库模式')) + '</span></span>' +
                '</span>' +
                '<small>' + (state.syncing ? '正在对齐进度与片源…' : (state.loggedIn ? '上次同步 16:17' : '未登录 · 点击登录')) + '</small>' +
              '</span>' +
            '</button>' +
          '</div>' +
        '</aside>' +
        '<div class="d-main-wrap">' +
          '<header class="d-win-bar">' +
            '<div class="d-win-left">' +
              (isSubPage ? '<button class="d-icon-btn sm" title="返回" aria-label="返回" data-action="back">' + ico('back', 15) + '</button>' : '') +
              titleHtml +
            '</div>' +
            '<div class="d-win-center">' +
              (meta.id !== 'd-search'
                ? '<button class="d-win-search" data-action="goto" data-page="d-search">' + ico('search', 13) + '<span>搜索片名、演员或片源…</span><kbd>Ctrl K</kbd></button>'
                : '') +
            '</div>' +
            '<div class="d-win-right">' +
              '<button class="d-icon-btn sm' + (state.syncing ? ' is-syncing' : '') + '"' + (state.syncing ? ' disabled' : '') + ' title="' + (state.syncing ? '同步中…' : '刷新同步') + '" aria-label="' + (state.syncing ? '同步中' : '刷新同步') + '" data-action="triggerSync">' + ico('refresh', 15) + '</button>' +
              '<button class="d-icon-btn sm" title="远端设备控制" aria-label="远端设备控制" data-action="toast" data-msg="已打开远端设备控制面板">' + ico('cast', 15) + '</button>' +
              '<button class="d-icon-btn sm" title="存储挂载" aria-label="存储挂载" data-action="goto" data-page="d-mounts">' + ico('server', 15) + '</button>' +
              '<button class="d-icon-btn sm" title="音频正在播放" aria-label="音频正在播放" data-action="goto" data-page="d-music">' + ico('music', 15) + '</button>' +
              '<button class="d-icon-btn sm" title="切换全屏 (F11)" aria-label="切换全屏" data-action="toast" data-msg="按 F11 可切换系统全屏">' + ico('fullscreen', 15) + '</button>' +
            '</div>' +
          '</header>' +
          '<div class="d-scroll-body" id="stage-scroll-body">' + bodyHtml + '</div>' +
        '</div>' +
      '</div>'
    );
  }

  const D = {};

  // 1. d-auth
  D['d-auth'] = function (state) {
    const tab = state.dAuthTab || 'qr';
    return (
      '<div class="d-auth-bg">' +
        '<img class="d-auth-photo" src="' + ART.mountains + '" alt="">' +
        '<div class="d-auth-scrim"></div>' +
        '<div class="d-auth-grid">' +
          '<div class="d-auth-hero">' +
            '<div class="d-auth-brand"><img src="' + BRAND.dsplay + '" alt=""><span>DSplay Desktop</span></div>' +
            '<h1>私人影院，大屏与桌面无缝接力</h1>' +
            '<p>连接夸克、阿里云盘、115、本地 NAS 与 Emby / Jellyfin，自动生成中文电影海报墙并同步进度、弹幕与字幕偏好。</p>' +
            '<div class="d-auth-badges">' +
              '<span class="d-glass-chip">' + ico('cloud', 13) + '<span>零强制登录 · 本地直接可用</span></span>' +
              '<span class="d-glass-chip">' + ico('shield', 13) + '<span>主密钥端到端同步</span></span>' +
            '</div>' +
          '</div>' +
          '<div class="d-auth-card">' +
            '<div class="seg-mini" style="display:grid;grid-template-columns:1fr 1fr;margin-bottom:18px;">' +
              '<button class="' + (tab === 'qr' ? 'active' : '') + '" data-action="setState" data-key="dAuthTab" data-val="qr">手机扫码授权</button>' +
              '<button class="' + (tab === 'pwd' ? 'active' : '') + '" data-action="setState" data-key="dAuthTab" data-val="pwd">账号密码登录</button>' +
            '</div>' +
            (tab === 'qr'
              ? '<div class="d-qr-box">' +
                  '<div class="d-qr-frame">' +
                    '<img src="' + ART.qr + '" alt="二维码">' +
                    '<div class="scan-beam"></div>' +
                  '</div>' +
                  '<div class="d-qr-title">打开手机 DSplay → 点击右上角「扫一扫」</div>' +
                  '<div class="d-qr-sub">二维码有效期 03:48 · 扫码后自动恢复云端片源与观看进度</div>' +
                  '<button class="btn-primary" style="margin-top:16px;" data-action="doLogin">' + ico('scan', 16) + '<span>模拟手机扫码并登录进入</span></button>' +
                '</div>'
              : '<div>' +
                  '<div class="d-node-pill"><i class="dot-good"></i><span>同步节点：https://github.com/fu5502/DSPLAY</span><button class="tool-pill" data-action="toast" data-msg="支持填写自建服务端 URL">切换</button></div>' +
                  '<div style="margin-bottom:12px;"><label class="cn-field-label" for="d-auth-user">用户名 / 邮箱</label><input id="d-auth-user" class="cn-input" value="lin"></div>' +
                  '<div style="margin-bottom:16px;"><label class="cn-field-label" for="d-auth-pwd">密码</label><input id="d-auth-pwd" class="cn-input" type="password" value="dsplay2026"></div>' +
                  '<button class="btn-primary" data-action="doLogin">登录并同步媒体库</button>' +
                '</div>') +
            '<button class="btn-secondary" style="margin-top:10px;" data-action="enterLocal">跳过登录，直接进入本机媒体库</button>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 2. d-home
  D['d-home'] = function (state) {
    const slides = [P.MOVIES[0], P.SERIES[0], P.MOVIES[2]];
    const idx = (state.dHeroIdx || 0) % slides.length;
    const hero = slides[idx];
    const isSeries = hero.kind === '电视剧';
    const cw = [P.MOVIES[0], P.SERIES[0], P.MOVIES[2], P.MOVIES[1]];
    const recent = P.MOVIES.concat(P.SERIES.slice(0, 2));

    return (
      '<div class="d-hero">' +
        '<img class="d-hero-bg" src="' + esc(hero.backdrop) + '" alt="' + esc(hero.title) + '">' +
        '<div class="d-hero-scrim"></div>' +
        '<div class="d-hero-content">' +
          '<div class="d-hero-tags">' +
            '<span class="spec-tag accent">' + esc(hero.spec) + '</span>' +
            '<span class="spec-tag">' + esc(hero.source) + '</span>' +
            '<span class="spec-tag">豆瓣 ' + esc(hero.douban) + '</span>' +
            '<span class="spec-tag">' + esc(hero.year) + ' · ' + esc(hero.genre) + '</span>' +
          '</div>' +
          '<h1 class="d-hero-title">' + esc(hero.title) + '</h1>' +
          '<p class="d-hero-desc">' + esc(hero.summary) + '</p>' +
          '<div class="d-hero-actions">' +
            '<button class="btn-hero-play" data-action="goto" data-page="d-player">' + ico('play', 16) + '<span>继续播放 · ' + esc(hero.resumeText || '从头播放') + '</span></button>' +
            '<button class="btn-hero-sub" data-action="openMedia" data-id="' + esc(hero.id) + '" data-page="' + (isSeries ? 'd-series' : 'd-movie') + '">' + ico('info', 16) + '<span>查看详情与片源</span></button>' +
          '</div>' +
        '</div>' +
        '<div class="d-hero-dots">' +
          slides.map(function (s, i) {
            return '<button class="d-hero-dot' + (i === idx ? ' active' : '') + '" title="' + esc(s.title) + '" aria-label="切换到「' + esc(s.title) + '」" data-action="setState" data-key="dHeroIdx" data-val="' + i + '"></button>';
          }).join('') +
        '</div>' +
      '</div>' +
      (state.showUnmatchedBanner
        ? '<div role="button" tabindex="0" class="amber-banner" style="margin:14px 24px 6px;" data-action="openModal" data-modal="unmatched">' +
            '<div class="amber-banner-left">' +
              '<span style="color:var(--warn);">' + ico('warn', 18) + '</span>' +
              '<div><div class="amber-banner-title">有 ' + P.UNMATCHED.length + ' 个网盘视频文件未自动刮削匹配</div><div class="amber-banner-sub">夸克网盘 / 家庭 NAS 新增文件等待人工确认剧名与海报</div></div>' +
            '</div>' +
            '<div class="amber-banner-right">' +
              '<span class="amber-banner-cta">立即人工纠偏</span>' +
              '<button class="amber-banner-dismiss" title="暂不提示" aria-label="暂不提示" data-action="dismissUnmatchedBanner">' + ico('close', 13) + '</button>' +
            '</div>' +
          '</div>'
        : '') +
      '<div class="d-sec-hdr"><h2>' + ico('clock', 16) + '<span>继续观看</span></h2><button class="d-sec-more" data-action="goto" data-page="d-library"><span>全部媒体库</span>' + ico('chevron', 14) + '</button></div>' +
      '<div class="d-cw-grid">' +
        cw.map(function (item) {
          const isS = item.kind !== '电影' && item.kind !== '纪录片';
          const detailPage = isS ? 'd-series' : 'd-movie';
          return (
            '<div role="button" tabindex="0" class="d-cw-card" data-action="goto" data-page="d-player">' +
              '<img src="' + esc(item.backdrop) + '" alt="' + esc(item.title) + '">' +
              '<div class="d-cw-scrim"></div>' +
              '<div class="d-cw-top"><span class="cw-tag">' + esc(item.spec) + '</span><span class="cw-src">' + esc(item.source) + '</span></div>' +
              '<div class="d-cw-bot">' +
                '<div style="min-width:0;">' +
                  '<div class="d-cw-name">' + esc(item.title) + '</div>' +
                  '<div class="d-cw-sub">' + esc(item.remainText || item.resumeText || (isS ? '续播中' : '继续观看')) + '</div>' +
                '</div>' +
                '<div class="cw-actions">' +
                  '<button class="cw-info-btn" title="查看详情与片源" aria-label="查看《' + esc(item.title) + '》详情与片源" data-action="openMedia" data-id="' + esc(item.id) + '" data-page="' + detailPage + '">' + ico('info', 13) + '</button>' +
                  '<span class="cw-play-btn" title="继续播放">' + ico('play', 14) + '</span>' +
                '</div>' +
              '</div>' +
              '<div class="cw-prog"><i style="width:' + (item.progress || 35) + '%"></i></div>' +
            '</div>'
          );
        }).join('') +
      '</div>' +
      '<div class="d-sec-hdr"><h2>' + ico('sparkle', 16) + '<span>最近添加 · 电影与热播剧集</span></h2><button class="d-sec-more" data-action="goto" data-page="d-collection"><span>华语口碑片单</span>' + ico('chevron', 14) + '</button></div>' +
      '<div class="d-poster-grid-6">' +
        recent.slice(0, 6).map(function (m) { return renderPosterCard(m, { showSource: true }); }).join('') +
      '</div>'
    );
  };

  // 3. d-library
  D['d-library'] = function (state) {
    const tabs = ['推荐', '全部', '合集', '播放列表', '类型'];
    const curTab = state.dLibTab || '全部';
    const libs = ['全部媒体库 (562)', '4K 电影原盘 (218)', '热门剧集 (146)', '动画番剧 (92)', '自然纪录片 (64)'];
    const pool = P.MOVIES.concat(P.SERIES).filter(function (item) {
      if (state.filterSource !== '全部' && !item.source.includes(state.filterSource)) return false;
      if (state.filterStatus === '未看' && item.progress > 0) return false;
      if (state.filterStatus === '在看' && !(item.progress > 0 && item.progress < 95)) return false;
      return true;
    });

    let body = '';
    if (curTab === '类型') {
      const genres = [
        { name: '科幻与奇幻', count: 42, color: '#395d8f' },
        { name: '悬疑与犯罪', count: 38, color: '#6b3b5d' },
        { name: '华语口碑剧情', count: 56, color: '#8a5832' },
        { name: '自然人文纪录片', count: 29, color: '#2b6f5b' },
        { name: '经典动画番剧', count: 48, color: '#4f488c' },
        { name: '音乐与现场', count: 24, color: '#9c4138' }
      ];
      body = '<div class="d-genre-grid">' +
        genres.map(function (g) {
          return '<button class="d-genre-card" style="background:linear-gradient(135deg,' + g.color + ',rgba(18,20,26,0.92));" data-action="setState" data-key="dLibTab" data-val="全部"><div class="d-genre-name">' + g.name + '</div><div class="d-genre-cnt">' + g.count + ' 部作品</div></button>';
        }).join('') +
      '</div>';
    } else if (curTab === '合集' || curTab === '播放列表') {
      body = '<div class="d-poster-grid-5" style="padding:14px 24px 28px;">' +
        [
          { title: '华语高分口碑佳片单', sub: '6 部 · 豆瓣 8.0+', img: ART.opera },
          { title: '4K 杜比视界原盘精选', sub: '12 部 · 夸克 / NAS', img: ART.mountains },
          { title: '高分自然人文纪录片', sub: '8 部 · 60fps', img: ART.hexi },
          { title: '周末治愈追番片单', sub: '5 部 · 已完结', img: ART.autumn }
        ].map(function (c) {
          return '<div role="button" tabindex="0" class="d-poster-card" data-action="goto" data-page="d-collection"><div class="d-poster-art"><img src="' + c.img + '" alt="' + esc(c.title) + '"><span class="poster-badge-tl">专题片单</span><span class="d-poster-play">' + ico('play', 14) + '</span></div><div class="d-poster-title">' + c.title + '</div><div class="d-poster-meta"><span>' + c.sub + '</span></div></div>';
        }).join('') +
      '</div>';
    } else if (pool.length === 0) {
      body = '<div class="iptv-empty" style="margin:22px 24px;">' +
          '<div class="iptv-empty-ico">' + ico('library', 26) + '</div>' +
          '<div class="iptv-empty-title">当前筛选条件下暂无影片</div>' +
          '<div class="iptv-empty-sub">试试放宽片源存储或观看状态限制</div>' +
          '<button class="tool-pill active" data-action="resetLibFilter">重置筛选条件</button>' +
        '</div>';
    } else if (state.dLibView === 'list') {
      body = '<div class="d-list-grid">' +
        pool.map(function (m) {
          const isS = m.kind !== '电影' && m.kind !== '纪录片';
          return (
            '<div role="button" tabindex="0" class="d-row-card" data-action="openMedia" data-id="' + m.id + '" data-page="' + (isS ? 'd-series' : 'd-movie') + '">' +
              '<div class="d-row-thumb-wrap">' +
                '<img class="d-row-thumb" src="' + esc(m.poster) + '" alt="' + esc(m.title) + '">' +
                (m.progress > 0 ? '<div class="poster-prog"><i style="width:' + m.progress + '%"></i></div>' : '') +
              '</div>' +
              '<div class="d-row-body">' +
                '<div class="d-row-top"><strong>' + esc(m.title) + '</strong><span class="spec-tag accent">' + esc(m.spec) + '</span></div>' +
                '<div class="d-row-sub">' + esc(m.year) + ' · ' + esc(m.genre) + ' · 豆瓣 ' + esc(m.douban) + ' · ' + esc(m.source) + '</div>' +
                '<div class="d-row-desc">' + esc(m.summary) + '</div>' +
              '</div>' +
            '</div>'
          );
        }).join('') +
      '</div>';
    } else {
      body = '<div class="d-poster-grid-6" style="padding-top:14px;">' +
        pool.map(function (m) { return renderPosterCard(m, { showSource: true }); }).join('') +
      '</div>';
    }

    const hasActiveFilter = state.filterSource !== '全部' || state.filterStatus !== '全部';
    const activeFilterText = [state.filterStatus !== '全部' ? state.filterStatus : '', state.filterSource !== '全部' ? state.filterSource : ''].filter(Boolean).join(' · ');

    return (
      '<div class="d-lib-head">' +
        '<div class="d-lib-head-left">' +
          '<button class="tool-pill active" style="font-size:13px;padding:6px 12px;" data-action="toast" data-msg="支持切换本地库 / Emby / 夸克网盘目录">' + ico('library', 14) + '<span>' + esc(state.dLibName || libs[0]) + ' ▾</span></button>' +
          '<div class="underline-tabs" style="border-bottom:none;padding:0;gap:22px;">' +
            tabs.map(function (tb) {
              return '<button class="underline-tab' + (curTab === tb ? ' active' : '') + '" data-action="setState" data-key="dLibTab" data-val="' + tb + '">' + tb + '</button>';
            }).join('') +
          '</div>' +
        '</div>' +
        '<div class="d-lib-tools">' +
          (hasActiveFilter
            ? '<button class="tool-pill active" title="点击清除复合筛选" data-action="resetLibFilter"><span>' + esc(activeFilterText) + '</span>' + ico('close', 12) + '</button>'
            : '') +
          '<span style="font-size:12px;color:var(--text-muted);">共 ' + pool.length + ' 部</span>' +
          '<button class="tool-pill' + (hasActiveFilter ? ' active' : '') + '" data-action="openModal" data-modal="browseFilter">' + ico('tune', 13) + '<span>复合筛选</span></button>' +
          '<button class="tool-pill" data-action="toggle" data-key="dLibView" data-val-a="grid" data-val-b="list">' + ico(state.dLibView === 'list' ? 'grid' : 'list', 13) + '<span>' + (state.dLibView === 'list' ? '海报墙' : '详情列表') + '</span></button>' +
        '</div>' +
      '</div>' +
      body
    );
  };

  // 4. d-collection
  D['d-collection'] = function () {
    const list = [P.MOVIES[0], P.MOVIES[2], P.MOVIES[3], P.SERIES[0], P.MOVIES[4]];
    return (
      '<div class="d-col-hero">' +
        '<div class="d-col-collage">' +
          '<img src="' + ART.opera + '" alt=""><img src="' + ART.mountains + '" alt=""><img src="' + ART.train + '" alt=""><img src="' + ART.rain + '" alt="">' +
        '</div>' +
        '<div class="d-col-meta">' +
          '<span class="spec-tag accent">精选专题片单</span>' +
          '<h1>华语高分口碑佳片与年代剧精选</h1>' +
          '<p>汇集夸克网盘、阿里云盘与家庭 NAS 中的高分华语佳作，均已匹配 4K HDR 片源与中文字幕。共 5 部 · 豆瓣均分 8.6 · 已看 2 部。</p>' +
          '<div style="display:flex;gap:10px;margin-top:16px;">' +
            '<button class="btn-hero-play" data-action="goto" data-page="d-player">' + ico('play', 15) + '<span>顺序播放全部</span></button>' +
            '<button class="btn-hero-sub" data-action="toast" data-msg="已将片单加入随机播放队列">' + ico('sparkle', 15) + '<span>随机连播</span></button>' +
            '<button class="btn-hero-sub" data-action="toast" data-msg="已将片单加入离线下载">' + ico('download', 15) + '<span>缓存整单</span></button>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="d-sec-hdr"><h2>' + ico('folder', 16) + '<span>片单内作品 (5)</span></h2></div>' +
      '<div class="d-poster-grid-5" style="padding:0 24px 28px;">' +
        list.map(function (m) { return renderPosterCard(m, { showSource: true }); }).join('') +
      '</div>'
    );
  };

  // 5. d-movie
  D['d-movie'] = function (state) {
    const m = P.MOVIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.MOVIES[0];
    const versions = m.versions || P.MOVIES[0].versions;
    const vIdx = state.selectedVersionIdx % versions.length;
    const curVer = versions[vIdx];

    return (
      '<div class="d-detail-banner">' +
        '<img class="d-detail-bg" src="' + esc(m.backdrop) + '" alt="">' +
        '<div class="d-detail-scrim"></div>' +
        '<div class="d-detail-main">' +
          '<div class="d-detail-poster"><img src="' + esc(m.poster) + '" alt="' + esc(m.title) + '"></div>' +
          '<div class="d-detail-info">' +
            '<div class="d-hero-tags">' +
              '<span class="spec-tag accent">' + esc(m.spec) + '</span>' +
              '<span class="spec-tag">豆瓣 ' + esc(m.douban) + '</span>' +
              '<span class="spec-tag">TMDB ' + esc(m.tmdb) + '</span>' +
              '<span class="spec-tag">' + esc(m.year) + ' · ' + esc(m.duration) + '</span>' +
              '<span class="spec-tag">' + esc(m.genre) + '</span>' +
            '</div>' +
            '<h1>' + esc(m.title) + '</h1>' +
            '<p class="d-detail-summary">' + esc(m.summary) + '</p>' +
            '<div class="d-detail-btns">' +
              '<button class="btn-hero-play" data-action="goto" data-page="d-player">' + ico('play', 16) + '<span>' + (m.progress > 0 ? '继续播放 · ' + esc(m.resumeText) : '立即播放') + '</span></button>' +
              '<button class="btn-hero-sub" data-action="toggle" data-key="movieWatched">' + ico('check', 15) + '<span>' + (state.movieWatched ? '已标记看完' : '标记已看') + '</span></button>' +
              '<button class="btn-hero-sub" data-action="toast" data-msg="已加入桌面离线缓存队列">' + ico('download', 15) + '<span>缓存本地</span></button>' +
              '<button class="btn-hero-sub" data-action="openModal" data-modal="unmatched">' + ico('edit', 15) + '<span>修正匹配</span></button>' +
            '</div>' +
            '<div class="d-ver-row">' +
              versions.map(function (v, idx) {
                const active = idx === vIdx;
                return (
                  '<button class="d-ver-card' + (active ? ' active' : '') + '" data-action="setState" data-key="selectedVersionIdx" data-val="' + idx + '">' +
                    '<div class="d-ver-top"><strong>' + esc(v.name) + '</strong><span class="spec-tag' + (active ? ' accent' : '') + '">' + esc(v.tag) + '</span></div>' +
                    '<div class="d-ver-sub">' + esc(v.detail) + '</div>' +
                  '</button>'
                );
              }).join('') +
            '</div>' +
            '<div class="d-tech-line" title="' + esc(m.path) + '">' + ico('folder', 13) + '<code>' + esc(m.path) + '</code><span>· ' + esc(curVer.detail) + '</span></div>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="d-sec-hdr"><h2>' + ico('user', 16) + '<span>演职员</span></h2></div>' +
      '<div class="d-cast-row">' +
        (m.cast && m.cast.length ? m.cast : P.MOVIES[0].cast).map(function (c) {
          return '<div role="button" tabindex="0" class="d-cast-card" data-action="toast" data-msg="查看 ' + esc(c.name) + ' 的全部作品 (' + c.works + '部)"><div class="d-cast-avatar">' + esc(c.name[0]) + '</div><div><div class="d-cast-name">' + esc(c.name) + '</div><div class="d-cast-role">' + esc(c.role) + '</div></div></div>';
        }).join('') +
      '</div>'
    );
  };

  // 6. d-series
  D['d-series'] = function (state) {
    const s = P.SERIES[0];
    const season = state.currentSeason || 1;
    const eps = season === 2 ? s.episodes.slice(0, 4) : s.episodes;
    const epMode = state.epViewMode || 'card';

    return (
      '<div class="d-detail-banner compact">' +
        '<img class="d-detail-bg" src="' + esc(s.backdrop) + '" alt="">' +
        '<div class="d-detail-scrim"></div>' +
        '<div class="d-detail-main">' +
          '<div class="d-detail-poster"><img src="' + esc(s.poster) + '" alt="' + esc(s.title) + '"></div>' +
          '<div class="d-detail-info">' +
            '<div class="d-hero-tags">' +
              '<span class="spec-tag accent">' + esc(s.spec) + '</span>' +
              '<span class="spec-tag">更新至 ' + s.updatedEpisodes + ' / ' + s.totalEpisodes + ' 集</span>' +
              '<span class="spec-tag">豆瓣 ' + esc(s.douban) + '</span>' +
              '<span class="spec-tag">' + esc(s.source) + '</span>' +
            '</div>' +
            '<h1>' + esc(s.title) + '</h1>' +
            '<p class="d-detail-summary">' + esc(s.summary) + '</p>' +
            '<div class="d-detail-btns">' +
              '<button class="btn-hero-play" data-action="goto" data-page="d-player">' + ico('play', 16) + '<span>继续第 ' + state.currentEpNum + ' 集 · 14:22</span></button>' +
              '<button class="btn-hero-sub" data-action="openModal" data-modal="skipIntro">' + ico('forward', 15) + '<span>跳过片头片尾</span></button>' +
              '<button class="btn-hero-sub" data-action="toast" data-msg="已缓存第 ' + state.currentEpNum + ' 集及后续 2 集">' + ico('download', 15) + '<span>批量缓存</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="d-ep-toolbar">' +
        '<div style="display:flex;align-items:center;gap:8px;">' +
          s.seasons.map(function (ss) {
            return '<button class="chip' + (season === ss.id ? ' active' : '') + '" data-action="setState" data-key="currentSeason" data-val="' + ss.id + '">' + esc(ss.name) + ' (' + ss.count + ')</button>';
          }).join('') +
        '</div>' +
        '<div style="display:flex;align-items:center;gap:8px;">' +
          '<button class="tool-pill' + (state.hideSpoilers ? ' active' : '') + '" data-action="toggle" data-key="hideSpoilers"><span>' + (state.hideSpoilers ? '已开启防剧透模糊' : '防剧透模糊') + '</span></button>' +
          '<div class="seg-mini">' +
            '<button class="' + (epMode === 'card' ? 'active' : '') + '" data-action="setState" data-key="epViewMode" data-val="card">剧照卡</button>' +
            '<button class="' + (epMode === 'grid' ? 'active' : '') + '" data-action="setState" data-key="epViewMode" data-val="grid">集号方格</button>' +
          '</div>' +
        '</div>' +
      '</div>' +
      (epMode === 'grid'
        ? '<div class="d-ep-num-grid">' +
            eps.map(function (ep) {
              const cur = ep.num === state.currentEpNum;
              const statusHtml = cur
                ? '<span class="d-ep-status-pill current">在看</span>'
                : (ep.isNew
                    ? '<span class="d-ep-status-pill current">最新</span>'
                    : (ep.watched ? '<span class="d-ep-status-pill watched">' + ico('check', 10) + ' 已看</span>' : ''));
              return (
                '<button class="d-ep-num-btn' + (cur ? ' current' : '') + (ep.watched ? ' watched' : '') + '" data-action="pickEpisode" data-ep="' + ep.num + '">' +
                  '<div class="d-ep-num-top"><strong>第 ' + ep.num + ' 集</strong>' + statusHtml + '</div>' +
                  '<div class="d-ep-num-meta"><span>' + esc(ep.title) + '</span><span>' + esc(ep.duration) + '</span></div>' +
                  (cur && ep.progress > 0 && ep.progress < 100 ? '<div class="poster-prog"><i style="width:' + ep.progress + '%"></i></div>' : '') +
                '</button>'
              );
            }).join('') +
          '</div>'
        : '<div class="d-ep-card-grid">' +
            eps.slice(0, 12).map(function (ep) {
              const cur = ep.num === state.currentEpNum;
              const blur = state.hideSpoilers && !ep.watched && !cur;
              const badgeHtml = cur
                ? '<span class="poster-badge-tr" style="background:var(--accent);color:var(--on-accent);">在看</span>'
                : (ep.isNew
                    ? '<span class="poster-badge-tr" style="background:var(--accent);color:var(--on-accent);">最新</span>'
                    : (ep.watched ? '<span class="poster-badge-tr" style="background:var(--good-soft);color:var(--good);">已看</span>' : ''));
              return (
                '<div role="button" tabindex="0" class="d-ep-card' + (cur ? ' current' : '') + '" data-action="goto" data-page="d-player">' +
                  '<div class="d-ep-thumb' + (blur ? ' spoiler-blur' : '') + '">' +
                    '<img src="' + ART.train + '" alt="">' +
                    '<span class="poster-badge-tl">E' + String(ep.num).padStart(2, '0') + '</span>' +
                    badgeHtml +
                    '<span class="d-ep-play">' + ico('play', 12) + '</span>' +
                    (ep.progress > 0 ? '<div class="poster-prog"><i style="width:' + ep.progress + '%"></i></div>' : '') +
                  '</div>' +
                  '<div class="d-ep-body">' +
                    '<div class="d-ep-title">' + ep.num + '. ' + esc(ep.title) + '<span>' + esc(ep.duration) + '</span></div>' +
                    '<div class="d-ep-desc' + (blur ? ' spoiler-blur' : '') + '">' + (blur ? '开启防剧透模式后，未观看分集简介自动隐藏' : esc(ep.desc)) + '</div>' +
                  '</div>' +
                '</div>'
              );
            }).join('') +
          '</div>')
    );
  };

  // 7. d-music
  D['d-music'] = function (state) {
    const paused = !!state.musicPaused;
    const trackIdx = state.musicTrackIdx || 0;
    const tracks = [
      { title: '江南铁路（主题曲）', artist: '陈屿 · 江南铁路原声带 OST', spec: 'FLAC 24bit / 96kHz', dur: '04:18' },
      { title: '晨雾站台', artist: '林野 · 江南铁路原声带 OST', spec: 'FLAC 16bit / 44.1kHz', dur: '03:42' },
      { title: '晚风渡口', artist: '苏禾 · 落日渡口电影配乐', spec: 'FLAC 24bit / 48kHz', dur: '04:05' }
    ];
    const cur = tracks[trackIdx % tracks.length];

    return (
      '<div class="d-music-stage">' +
        '<div class="d-music-left">' +
          '<div class="d-vinyl-wrap' + (paused ? ' paused' : '') + '">' +
            '<img src="' + ART.train + '" alt="专辑封面">' +
            '<span class="d-vinyl-hole"></span>' +
          '</div>' +
          '<div class="d-music-title">' + esc(cur.title) + '</div>' +
          '<div class="d-music-sub">' + esc(cur.artist) + '</div>' +
          '<span class="spec-tag accent" style="margin-top:8px;">' + esc(cur.spec) + '</span>' +
          '<div class="d-music-prog">' +
            '<span>01:44</span>' +
            '<div class="d-music-bar"><i style="width:42%;"></i></div>' +
            '<span>' + esc(cur.dur) + '</span>' +
          '</div>' +
          '<div class="d-music-ctrls">' +
            '<button class="d-icon-btn" title="上一首" aria-label="上一首" data-action="setState" data-key="musicTrackIdx" data-val="' + ((trackIdx + 2) % 3) + '">' + ico('prev', 18) + '</button>' +
            '<button class="d-music-play" title="' + (paused ? '播放' : '暂停') + '" aria-label="' + (paused ? '播放' : '暂停') + '" data-action="toggle" data-key="musicPaused">' + ico(paused ? 'play' : 'pause', 22) + '</button>' +
            '<button class="d-icon-btn" title="下一首" aria-label="下一首" data-action="setState" data-key="musicTrackIdx" data-val="' + ((trackIdx + 1) % 3) + '">' + ico('next', 18) + '</button>' +
          '</div>' +
        '</div>' +
        '<div class="d-music-right">' +
          '<div class="d-music-lyrics-card">' +
            '<div class="d-music-sec-lbl">同步歌词</div>' +
            '<div class="d-lyrics-list">' +
              P.LYRICS.map(function (l) {
                return '<div class="d-lyric-line' + (l.active ? ' active' : '') + '"><span>' + l.t + '</span>' + esc(l.text) + '</div>';
              }).join('') +
            '</div>' +
          '</div>' +
          '<div class="d-music-queue-card">' +
            '<div class="d-music-sec-lbl">待播队列 (3)</div>' +
            tracks.map(function (tr, idx) {
              const on = idx === (trackIdx % 3);
              return '<button class="d-queue-item' + (on ? ' active' : '') + '" data-action="setState" data-key="musicTrackIdx" data-val="' + idx + '"><span>' + (idx + 1) + '. ' + esc(tr.title) + '</span><small>' + tr.dur + '</small></button>';
            }).join('') +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  function renderPlayerOverlaySheet(state, opts) {
    opts = opts || {};
    const sheet = opts.sheet;
    if (!sheet) return '';
    const tvFocus = opts.isTv ? ' data-tv-focus="1"' : '';
    let title = '';
    let titleIcon = 'tune';
    let body = '';

    if (sheet === 'danmaku') {
      title = '弹幕';
      titleIcon = 'danmaku';
      const tab = state.sheetDanmakuTab || 'display';
      body =
        '<div class="player-os-tabs">' +
          [
            { id: 'display', label: '显示设置' },
            { id: 'filter', label: '屏蔽过滤' },
            { id: 'source', label: '弹幕源' }
          ].map(function (t) {
            return '<button class="' + (tab === t.id ? 'active' : '') + '"' + tvFocus + ' data-action="setState" data-key="sheetDanmakuTab" data-val="' + t.id + '">' + t.label + '</button>';
          }).join('') +
        '</div>' +
        (tab === 'display'
          ? '<div class="player-os-list">' +
              '<div class="player-os-row"><span>显示弹幕</span>' + renderSwitch(state.danmakuOn, 'toggle', 'danmakuOn') + '</div>' +
              '<div class="player-os-row"><span>播放时自动匹配弹幕</span>' + renderSwitch(true, 'toast', '已开启自动匹配弹幕') + '</div>' +
              '<div class="player-os-slider-row"><div class="player-os-slider-top"><span>字体大小</span><strong>22</strong></div><div class="player-os-slider"><i style="width:42%;"></i></div></div>' +
              '<div class="player-os-slider-row"><div class="player-os-slider-top"><span>不透明度</span><strong>85%</strong></div><div class="player-os-slider"><i style="width:85%;"></i></div></div>' +
              '<div class="player-os-slider-row"><div class="player-os-slider-top"><span>滚屏时长（速度）</span><strong>10.0s</strong></div><div class="player-os-slider"><i style="width:48%;"></i></div></div>' +
              '<div class="player-os-slider-row"><div class="player-os-slider-top"><span>显示区域</span></div><div style="display:flex;gap:8px;margin-top:8px;">' +
                ['1/4 屏', '1/2 屏', '3/4 屏', '全屏'].map(function (z, i) {
                  return '<button class="chip' + (i === 1 ? ' active' : '') + '"' + tvFocus + ' data-action="toast" data-msg="弹幕显示区域：' + z + '">' + z + '</button>';
                }).join('') +
              '</div></div>' +
            '</div>'
          : (tab === 'filter'
              ? '<div class="player-os-list">' +
                  '<div class="player-os-row"><span>屏蔽顶部弹幕</span>' + renderSwitch(true, 'toast', '已切换顶部弹幕过滤') + '</div>' +
                  '<div class="player-os-row"><span>屏蔽底部 / 彩色弹幕</span>' + renderSwitch(false, 'toast', '已切换彩色弹幕过滤') + '</div>' +
                  '<div class="player-os-row"><span>关键词过滤</span><span class="player-os-val">3 条规则 ›</span></div>' +
                '</div>'
              : '<div class="player-os-list">' +
                  '<button class="player-os-row clickable"' + tvFocus + ' data-action="toast" data-msg="已绑定 B站 + 弹弹play 弹幕池"><div><strong>B站 + 弹弹play 自动匹配</strong><small>共 1,420 条时间轴弹幕</small></div><span class="spec-tag accent">使用中</span></button>' +
                '</div>'));
    } else if (sheet === 'tracks') {
      title = '音频和字幕';
      titleIcon = 'cc';
      const aIdx = state.playerAudioIdx || 0;
      const sIdx = state.playerSubIdx == null ? 1 : state.playerSubIdx;
      body =
        '<div class="player-os-split">' +
          '<div class="player-os-col">' +
            '<div class="player-os-col-hdr">音频</div>' +
            [
              { t: 'Chinese', s: '国语 · AAC · 立体声' },
              { t: 'English', s: '英语 · DTS · 5.1' }
            ].map(function (a, i) {
              return '<button class="player-os-pick' + (aIdx === i ? ' active' : '') + '"' + tvFocus + ' data-action="setState" data-key="playerAudioIdx" data-val="' + i + '"><div><strong>' + a.t + '</strong><small>' + a.s + '</small></div>' + (aIdx === i ? ico('check', 16) : '') + '</button>';
            }).join('') +
          '</div>' +
          '<div class="player-os-col">' +
            '<div class="player-os-col-hdr">字幕</div>' +
            [
              { t: '关闭', s: '' },
              { t: 'Chinese', s: '简体中文 · SRT' },
              { t: '中英双语', s: 'ASS' }
            ].map(function (sb, i) {
              return '<button class="player-os-pick' + (sIdx === i ? ' active' : '') + '"' + tvFocus + ' data-action="setState" data-key="playerSubIdx" data-val="' + i + '"><div><strong>' + sb.t + '</strong>' + (sb.s ? '<small>' + sb.s + '</small>' : '') + '</div>' + (sIdx === i ? ico('check', 16) : '') + '</button>';
            }).join('') +
            '<button class="player-os-pick"' + tvFocus + ' data-action="toast" data-msg="已打开在线字幕搜索">' + ico('search', 15) + '<span>搜索字幕</span></button>' +
          '</div>' +
        '</div>';
    } else if (sheet === 'settings') {
      title = '播放设置';
      titleIcon = 'settings';
      body =
        '<div class="player-os-list">' +
          '<button class="player-os-row clickable"' + tvFocus + ' data-action="cyclePlayerSpeed"><div class="player-os-ico-lbl">' + ico('speed', 16) + '<span>播放速度</span></div><span class="player-os-val">' + (state.playerSpeed === '1.0x' ? '正常' : esc(state.playerSpeed)) + ' ›</span></button>' +
          '<button class="player-os-row clickable"' + tvFocus + ' data-action="cyclePlayerZoom"><div class="player-os-ico-lbl">' + ico('zoom', 16) + '<span>缩放</span></div><span class="player-os-val">' + esc(state.playerZoom === '适应屏幕' ? '100%' : state.playerZoom) + ' ›</span></button>' +
          '<button class="player-os-row clickable"' + tvFocus + ' data-action="toast" data-msg="版本：影院版 4K HEVC MKV (18.0 Mbps)"><div class="player-os-ico-lbl">' + ico('library', 16) + '<span>版本与画质</span></div><span class="player-os-val">影院版 · 4K HEVC MKV (18.0 Mbps) / 原始 ›</span></button>' +
          '<button class="player-os-row clickable"' + tvFocus + ' data-action="toast" data-msg="睡眠定时器：关闭"><div class="player-os-ico-lbl">' + ico('moon', 16) + '<span>睡眠定时器</span></div><span class="player-os-val">关闭 ›</span></button>' +
          '<button class="player-os-row clickable"' + tvFocus + ' data-action="toast" data-msg="音频同步：+0毫秒"><div class="player-os-ico-lbl">' + ico('refresh', 16) + '<span>音频同步</span></div><span class="player-os-val">+0毫秒 ›</span></button>' +
          '<button class="player-os-row clickable"' + tvFocus + ' data-action="toast" data-msg="字幕同步：+0毫秒"><div class="player-os-ico-lbl">' + ico('subtitle', 16) + '<span>字幕同步</span></div><span class="player-os-val">+0毫秒 ›</span></button>' +
          '<div class="player-os-row"><div class="player-os-ico-lbl">' + ico('next', 16) + '<span>自动播放下一集</span></div>' + renderSwitch(state.sheetAutoNext, 'toggle', 'sheetAutoNext') + '</div>' +
          '<button class="player-os-row clickable"' + tvFocus + ' data-action="toast" data-msg="音频输出：Auto"><div class="player-os-ico-lbl">' + ico('volume', 16) + '<span>音频输出</span></div><span class="player-os-val">Auto ›</span></button>' +
          '<div class="player-os-row"><div class="player-os-ico-lbl">' + ico('tune', 16) + '<span>性能监控</span></div>' + renderSwitch(state.sheetPerf, 'toggle', 'sheetPerf') + '</div>' +
        '</div>';
    } else if (sheet === 'channels') {
      title = '频道列表';
      titleIcon = 'tv';
      body =
        '<div class="player-os-list">' +
          P.IPTV_CHANNELS.map(function (item) {
            const cur = item.id === state.activeChannelId;
            return (
              '<button class="player-os-row clickable' + (cur ? ' active' : '') + '"' + tvFocus + ' data-action="pickLiveChannel" data-id="' + item.id + '">' +
                '<div style="display:flex;align-items:center;gap:10px;min-width:0;">' +
                  '<span class="tv-live-code" style="background:' + esc(item.color) + ';">' + esc(item.code) + '</span>' +
                  '<div style="text-align:left;min-width:0;"><strong>' + esc(item.name) + '</strong><small>' + esc(item.now) + '</small></div>' +
                '</div>' +
                '<span class="spec-tag' + (cur ? ' accent' : '') + '">' + (cur ? '播放中' : esc(item.quality)) + '</span>' +
              '</button>'
            );
          }).join('') +
        '</div>';
    } else if (sheet === 'liveLines') {
      const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];
      title = ch.name + ' · 选择线路';
      titleIcon = 'server';
      body =
        '<div class="player-os-list">' +
          ch.lines.map(function (l, idx) {
            const cur = (state.activeLineIdx % ch.lines.length) === idx;
            return '<button class="player-os-row clickable' + (cur ? ' active' : '') + '"' + tvFocus + ' data-action="pickLiveLineInPlayer" data-idx="' + idx + '"><strong>' + esc(l) + '</strong>' + (cur ? ico('check', 16) : '') + '</button>';
          }).join('') +
        '</div>';
    }

    return (
      '<div class="player-os-backdrop" data-action="closePlayerSheetBackdrop">' +
        '<div class="player-os-sheet">' +
          '<div class="player-os-hdr">' +
            '<div style="display:flex;align-items:center;gap:9px;">' + ico(titleIcon, 18) + '<span>' + esc(title) + '</span></div>' +
            '<button class="player-icon-btn sm"' + tvFocus + ' data-action="closePlayerSheet">' + ico('close', 17) + '</button>' +
          '</div>' +
          '<div class="player-os-body">' + body + '</div>' +
        '</div>' +
      '</div>'
    );
  }

  // 8. d-player (Original button positions & behavior + New v3 styling & OverlaySheet)
  D['d-player'] = function (state) {
    const sheetHtml = renderPlayerOverlaySheet(state, { sheet: state.dPlayerSheet, isTv: false });

    return (
      '<div class="player-stage">' +
        '<img class="player-video-bg" src="' + ART.mountains + '" alt="">' +
        (state.danmakuOn
          ? '<div class="danmaku-layer">' +
              '<span class="dm-item" style="top:18%;animation-duration:11s;">这山野雾气的电影质感绝了！4K 杜比视界真清晰</span>' +
              '<span class="dm-item" style="top:28%;animation-duration:9s;animation-delay:-3s;color:#ffe066;">前面高能预警，邮递员那段太好哭了</span>' +
              '<span class="dm-item" style="top:39%;animation-duration:12s;animation-delay:-6s;">夸克直链 18Mbps 一点都不卡</span>' +
            '</div>'
          : '') +
        '<div class="player-scrim-top"></div>' +
        '<div class="player-scrim-bot"></div>' +
        '<div class="player-hud-top">' +
          '<div style="display:flex;align-items:center;gap:14px;">' +
            '<button class="player-icon-btn" title="返回" data-action="back">' + ico('back', 20) + '</button>' +
            '<div>' +
              '<div style="font-size:15.5px;font-weight:700;line-height:1.25;">山野来信</div>' +
              '<div style="font-size:12px;color:rgba(255,255,255,0.75);">1小时 30分</div>' +
            '</div>' +
          '</div>' +
          '<div style="display:flex;align-items:center;gap:12px;">' +
            '<button class="player-icon-btn" title="窗口置顶" data-action="toast" data-msg="已切换窗口置顶">' + ico('pin', 18) + '</button>' +
            '<span style="font-size:15px;font-weight:600;font-family:var(--font-mono);color:rgba(255,255,255,0.9);">16:23</span>' +
          '</div>' +
        '</div>' +
        '<div class="player-hud-bot" style="padding:0 24px 16px;">' +
          '<div class="player-timeline" style="margin-bottom:10px;">' +
            '<span style="font-size:13px;font-family:var(--font-mono);color:rgba(255,255,255,0.92);">37:18</span>' +
            '<div class="player-track bar-v3"><div class="player-track-fill bar-v3"></div></div>' +
            '<span style="font-size:13px;font-family:var(--font-mono);color:rgba(255,255,255,0.86);">-52:42</span>' +
          '</div>' +
          '<div class="player-controls-row">' +
            '<div style="display:flex;align-items:center;gap:4px;">' +
              '<button class="player-icon-btn" title="上一集" data-action="toast" data-msg="已是第一项">' + ico('prev', 19) + '</button>' +
              '<button class="player-icon-btn" title="上一章节" data-action="toast" data-msg="跳至上一章节">' + ico('skipChapterPrev', 19) + '</button>' +
              '<button class="player-icon-btn" title="快退 10 秒" data-action="toast" data-msg="快退 10 秒">' + ico('replay10', 20) + '</button>' +
              '<button class="player-icon-btn" title="' + (state.playerPaused ? '播放' : '暂停') + '" data-action="toggle" data-key="playerPaused">' + ico(state.playerPaused ? 'play' : 'pause', 21) + '</button>' +
              '<button class="player-icon-btn" title="快进 10 秒" data-action="toast" data-msg="快进 10 秒">' + ico('forward10', 20) + '</button>' +
              '<button class="player-icon-btn" title="下一章节" data-action="toast" data-msg="跳至下一章节">' + ico('skipChapterNext', 19) + '</button>' +
              '<button class="player-icon-btn" title="下一集" data-action="toast" data-msg="已切换下一集">' + ico('next', 19) + '</button>' +
              '<span style="font-size:13px;color:rgba(255,255,255,0.80);margin-left:10px;">结束时间：17:16</span>' +
            '</div>' +
            '<div style="display:flex;align-items:center;gap:6px;">' +
              '<div style="display:inline-flex;align-items:center;gap:7px;margin-right:6px;">' +
                '<button class="player-icon-btn sm" title="静音" data-action="toast" data-msg="切换静音">' + ico('volume', 18) + '</button>' +
                '<div class="player-vol-track"><div class="player-vol-fill"></div></div>' +
              '</div>' +
              '<div class="player-dm-pill">' +
                '<button class="player-icon-btn sm' + (state.danmakuOn ? ' accent-active' : '') + '" title="开关弹幕" data-action="toggle" data-key="danmakuOn">' + ico('danmaku', 18) + '</button>' +
                '<i class="player-v-sep inner"></i>' +
                '<button class="player-icon-btn sm" title="弹幕设置" data-action="openPlayerSheet" data-sheet="danmaku">' + ico('tune', 16) + '</button>' +
              '</div>' +
              '<button class="player-icon-btn" title="音频和字幕" data-action="openPlayerSheet" data-sheet="tracks">' + ico('cc', 20) + '</button>' +
              '<i class="player-v-sep"></i>' +
              '<button class="player-icon-btn" title="播放设置" data-action="openPlayerSheet" data-sheet="settings">' + ico('settings', 19) + '</button>' +
              '<i class="player-v-sep"></i>' +
              '<button class="player-icon-btn" title="全屏" data-action="toast" data-msg="已切换全屏">' + ico('fullscreen', 19) + '</button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        sheetHtml +
      '</div>'
    );
  };

  // 9. d-iptv
  D['d-iptv'] = function (state) {
    const groups = ['全部', '收藏', '央视频道', '地方卫视', '影视轮播'];
    const groupCounts = {
      '全部': P.IPTV_CHANNELS.length,
      '收藏': P.IPTV_CHANNELS.filter(function (c) { return c.fav; }).length,
      '央视频道': P.IPTV_CHANNELS.filter(function (c) { return c.group === '央视频道'; }).length,
      '地方卫视': P.IPTV_CHANNELS.filter(function (c) { return c.group === '地方卫视'; }).length,
      '影视轮播': P.IPTV_CHANNELS.filter(function (c) { return c.group === '影视轮播'; }).length
    };
    const q = (state.iptvQuery || '').trim().toLowerCase();
    const list = P.IPTV_CHANNELS.filter(function (c) {
      if (state.iptvGroup === '收藏' && !c.fav) return false;
      if (state.iptvGroup !== '全部' && state.iptvGroup !== '收藏' && c.group !== state.iptvGroup) return false;
      if (q && !c.name.toLowerCase().includes(q) && !c.now.toLowerCase().includes(q) && !c.group.toLowerCase().includes(q)) return false;
      return true;
    });

    const cardsHtml = list.length === 0
      ? '<div class="iptv-empty" style="margin:12px 0;">' +
          '<div class="iptv-empty-ico">' + ico('tv', 26) + '</div>' +
          '<div class="iptv-empty-title">未找到匹配的频道</div>' +
          '<div class="iptv-empty-sub">换个频道名称、节目关键词，或清除当前筛选条件试试</div>' +
          '<button class="tool-pill active" data-action="resetIptvFilter">清除筛选</button>' +
        '</div>'
      : '<div class="d-iptv-grid">' +
          list.map(function (ch) {
            const m = ch.now.match(/^(\d{2}:\d{2})\s+(.*)$/);
            const nowHtml = m ? '<span class="iptv-epg-time">' + esc(m[1]) + '</span>' + esc(m[2]) : esc(ch.now);
            const multiLine = ch.lines.length > 1;
            return (
              '<div role="button" tabindex="0" class="iptv-tile" style="--ch-color:' + esc(ch.color) + ';" data-action="playLiveDesktop" data-id="' + ch.id + '">' +
                '<div class="iptv-tile-stage">' +
                  '<div class="iptv-stage-top">' +
                    '<span class="iptv-live-badge"><i class="iptv-live-dot"></i><span>' + esc(ch.quality) + '</span></span>' +
                    '<button class="iptv-fav-btn' + (ch.fav ? ' fav' : '') + '" title="' + (ch.fav ? '取消收藏' : '收藏频道') + '" aria-label="' + (ch.fav ? '取消收藏 ' : '收藏 ') + esc(ch.name) + '" data-action="toggleFavChannel" data-id="' + ch.id + '">' + ico(ch.fav ? 'starFill' : 'star', 13) + '</button>' +
                  '</div>' +
                  '<div class="iptv-stage-mid">' +
                    '<div class="iptv-emblem" style="background:' + esc(ch.color) + ';">' + esc(ch.code) + '</div>' +
                    '<span class="iptv-play-orb">' + ico('play', 11) + '</span>' +
                  '</div>' +
                  '<div class="iptv-stage-prog"><i style="width:' + ch.epgPct + '%"></i></div>' +
                '</div>' +
                '<div class="iptv-tile-body">' +
                  '<div class="iptv-tile-name">' + esc(ch.name) + '</div>' +
                  '<div class="iptv-tile-now">' + nowHtml + '</div>' +
                  '<div class="iptv-tile-foot">' +
                    '<span class="iptv-tile-group">下档：' + esc(ch.next) + '</span>' +
                    '<button class="iptv-line-pill' + (multiLine ? ' multi' : '') + '" data-action="openLiveLines" data-id="' + ch.id + '">' + ch.lines.length + ' 线路' + (multiLine ? ' ▾' : '') + '</button>' +
                  '</div>' +
                '</div>' +
              '</div>'
            );
          }).join('') +
        '</div>';

    return (
      '<div class="d-iptv-split">' +
        '<aside class="d-iptv-groups">' +
          '<div class="d-iptv-src-card">' +
            '<div style="display:flex;align-items:center;gap:6px;font-size:12.5px;font-weight:700;"><span class="iptv-src-dot"></span><span>家庭 IPv6 高清源</span></div>' +
            '<div style="font-size:11px;color:var(--text-muted);margin-top:3px;">128 频道 · EPG 已同步</div>' +
            '<button class="tool-pill" style="margin-top:8px;width:100%;justify-content:center;" data-action="toast" data-msg="支持添加 M3U / TXT 订阅与切换源">管理订阅源</button>' +
          '</div>' +
          '<div class="d-iptv-group-list">' +
            groups.map(function (g) {
              const on = state.iptvGroup === g;
              return (
                '<button class="d-iptv-group-btn' + (on ? ' active' : '') + '" data-action="setState" data-key="iptvGroup" data-val="' + g + '">' +
                  '<span>' + (g === '收藏' ? '★ ' : '') + g + '</span>' +
                  '<span class="d-cnt">' + groupCounts[g] + '</span>' +
                '</button>'
              );
            }).join('') +
          '</div>' +
        '</aside>' +
        '<div class="d-iptv-main">' +
          '<div class="d-iptv-toolbar">' +
            '<div class="iptv-search-wrap" style="margin:0;width:320px;">' +
              '<span class="iptv-search-ico">' + ico('search', 15) + '</span>' +
              '<input class="cn-input iptv-search-input" aria-label="搜索频道或正在播出的节目" placeholder="搜索频道或正在播出的节目…" value="' + esc(state.iptvQuery) + '" data-action="iptvSearch">' +
              (q ? '<button class="iptv-search-clear" title="清除搜索" aria-label="清除搜索" data-action="clearIptvSearch">' + ico('close', 14) + '</button>' : '') +
            '</div>' +
            '<div style="display:flex;align-items:center;gap:10px;">' +
              '<span style="font-size:12px;color:var(--text-muted);">共 ' + list.length + ' 个频道</span>' +
              '<button class="tool-pill" data-action="toast" data-msg="EPG 节目单已全部更新">' + ico('refresh', 13) + '<span>刷新 EPG</span></button>' +
            '</div>' +
          '</div>' +
          cardsHtml +
        '</div>' +
      '</div>'
    );
  };

  // 10. d-search
  D['d-search'] = function (state) {
    const q = (state.searchQuery || '').trim();
    const pool = P.MOVIES.concat(P.SERIES);
    const hits = q
      ? pool.filter(function (item) {
          if (state.searchType === '电影' && item.kind !== '电影') return false;
          if (state.searchType === '剧集' && item.kind === '电影') return false;
          return (item.title + item.genre + item.source + (item.summary || '')).includes(q);
        })
      : [];

    return (
      '<div class="d-search-page">' +
        '<div class="d-search-hero">' +
          '<div class="d-search-bar">' +
            ico('search', 18) +
            '<input class="d-search-field" aria-label="搜索片名、演员或片源" placeholder="搜索片名、演员、夸克/阿里网盘或 Emby/Jellyfin 片源…" value="' + esc(state.searchQuery) + '" data-action="searchInput">' +
            (q ? '<button class="d-icon-btn sm" title="清空搜索" aria-label="清空搜索" data-action="clearSearch">' + ico('close', 14) + '</button>' : '') +
          '</div>' +
          '<div style="display:flex;gap:8px;justify-content:center;margin-top:12px;">' +
            ['全部', '电影', '剧集'].map(function (tp) {
              return '<button class="chip' + (state.searchType === tp ? ' active' : '') + '" data-action="setState" data-key="searchType" data-val="' + tp + '">' + tp + '</button>';
            }).join('') +
          '</div>' +
        '</div>' +
        (!q
          ? '<div class="d-search-idle">' +
              '<div class="d-search-idle-sec">' +
                '<div style="font-size:13px;font-weight:700;margin-bottom:10px;">最近搜索</div>' +
                '<div style="display:flex;flex-wrap:wrap;gap:8px;">' +
                  ['山野', '春日列车', '4K', '纪录片', '夸克网盘'].map(function (kw) {
                    return '<button class="chip" data-action="fillSearch" data-q="' + kw + '">' + kw + '</button>';
                  }).join('') +
                '</div>' +
              '</div>' +
              '<div class="d-search-idle-sec">' +
                '<div style="font-size:13px;font-weight:700;margin-bottom:10px;">快捷找片专题</div>' +
                '<div class="d-quick-cards-4">' +
                  [
                    { label: '4K 杜比视界原盘', sub: '夸克 / NAS 精选', q: '山野', icon: 'sparkle' },
                    { label: '豆瓣 8.5+ 高分', sub: '口碑华语必看', q: '粉墨', icon: 'star' },
                    { label: '热播连载剧集', sub: '自动追更中', q: '春日', icon: 'tv' },
                    { label: '自然人文纪录片', sub: '60fps 超清', q: '沙丘', icon: 'library' }
                  ].map(function (b) {
                    return (
                      '<button class="d-src-mini-card" data-action="fillSearch" data-q="' + b.q + '">' +
                        '<span class="d-src-mini-ico">' + ico(b.icon, 16) + '</span>' +
                        '<span class="d-src-mini-body"><strong>' + b.label + '</strong><span>' + b.sub + '</span></span>' +
                        '<span class="d-src-mini-arrow">' + ico('chevron', 14) + '</span>' +
                      '</button>'
                    );
                  }).join('') +
                '</div>' +
              '</div>' +
            '</div>'
          : '<div style="padding:0 24px 28px;">' +
              '<div style="font-size:13px;color:var(--text-muted);margin-bottom:12px;">' + (state.searchType !== '全部' ? '在「' + esc(state.searchType) + '」范围内 · ' : '') + '跨 3 个存储源 &amp; 2 台外部服务器找到 <strong style="color:var(--text);">' + hits.length + '</strong> 条匹配结果</div>' +
              (hits.length
                ? '<div class="d-poster-grid-6" style="padding:0;">' + hits.map(function (h) { return renderPosterCard(h, { showSource: true }); }).join('') + '</div>'
                : '<div class="iptv-empty" style="margin:12px 0;"><div class="iptv-empty-title">没有找到相关影片</div><div class="iptv-empty-sub">换个关键词或清空类型筛选试试</div><div style="display:flex;gap:8px;justify-content:center;">' + (state.searchType !== '全部' ? '<button class="tool-pill active" data-action="resetSearchType">查看全部类型</button>' : '') + '<button class="tool-pill' + (state.searchType === '全部' ? ' active' : '') + '" data-action="clearSearch">清空搜索</button></div></div>') +
            '</div>') +
      '</div>'
    );
  };

  // 11. d-downloads
  D['d-downloads'] = function (state) {
    const tab = state.dlTab || 'queue';
    const limitLabel = state.dlSpeedLimit || '不限速';
    return (
      '<div style="padding:18px 24px 28px;">' +
        '<div class="d-storage-bar-card">' +
          '<div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:10px;gap:12px;flex-wrap:wrap;">' +
            '<div><strong style="font-size:15px;">本机离线缓存空间</strong><span style="font-size:12px;color:var(--text-muted);margin-left:10px;">已占用 40.2 GB · 剩余可用 186.4 GB</span></div>' +
            '<div style="display:flex;gap:8px;align-items:center;">' +
              '<button class="tool-pill" title="点击切换下载限速档位" data-action="cycleDlSpeedLimit"><span>限速：' + esc(limitLabel) + '</span></button>' +
              '<button class="tool-pill" data-action="toast" data-msg="已清理已完成任务的临时缓存">清理临时缓存</button>' +
            '</div>' +
          '</div>' +
          '<div class="epg-bar" style="height:8px;"><i style="width:22%;"></i></div>' +
        '</div>' +
        '<div class="underline-tabs" style="padding:0;margin:12px 0 16px;">' +
          [
            { id: 'queue', label: '下载队列 (2)' },
            { id: 'movies', label: '已缓存电影 (3)' },
            { id: 'series', label: '已缓存剧集 (2)' }
          ].map(function (t) {
            return '<button class="underline-tab' + (tab === t.id ? ' active' : '') + '" data-action="setState" data-key="dlTab" data-val="' + t.id + '">' + t.label + '</button>';
          }).join('') +
        '</div>' +
        (tab === 'queue'
          ? '<div class="d-2col-cards">' +
              P.DOWNLOADS.queue.map(function (q) {
                const paused = !!state.pausedDl[q.id];
                const isQueued = q.state === 'queued';
                const statusText = paused
                  ? '已暂停'
                  : (isQueued ? esc(q.speed) : q.pct + '% · ' + esc(q.speed));
                const btnLabel = paused ? '继续' : (isQueued ? '优先下载' : '暂停');
                const btnActive = !paused && !isQueued;
                return (
                  '<div class="d-dl-card">' +
                    '<img src="' + esc(q.poster) + '" alt="' + esc(q.title) + '">' +
                    '<div style="flex:1;min-width:0;">' +
                      '<div style="display:flex;justify-content:space-between;align-items:center;gap:8px;"><strong style="overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">' + esc(q.title) + '</strong><span class="spec-tag">' + esc(q.source) + '</span></div>' +
                      '<div style="font-size:12px;color:var(--text-muted);margin-top:4px;">' + esc(q.size) + ' · ' + statusText + '</div>' +
                      '<div class="epg-bar" style="height:6px;margin-top:10px;"><i style="width:' + q.pct + '%"></i></div>' +
                    '</div>' +
                    '<button class="tool-pill' + (btnActive ? ' active' : '') + '" aria-pressed="' + (paused ? 'true' : 'false') + '" data-action="toggleDlPause" data-id="' + q.id + '">' + btnLabel + '</button>' +
                  '</div>'
                );
              }).join('') +
            '</div>'
          : '<div class="d-poster-grid-5" style="padding:0;">' +
              P.DOWNLOADS[tab].map(function (item) {
                return '<div role="button" tabindex="0" class="d-poster-card" data-action="goto" data-page="d-player"><div class="d-poster-art"><img src="' + esc(item.poster) + '" alt="' + esc(item.title) + '"><span class="poster-badge-tl">' + esc(item.source) + '</span><span class="d-poster-play">' + ico('play', 14) + '</span></div><div class="d-poster-title">' + esc(item.title) + '</div><div class="d-poster-meta"><span>' + esc(item.sub) + '</span></div></div>';
              }).join('') +
            '</div>') +
      '</div>'
    );
  };

  // 12. d-mounts
  D['d-mounts'] = function (state) {
    const tab = state.dMountTab || 'mounts';
    return (
      '<div style="padding:18px 24px 28px;">' +
        '<div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:16px;">' +
          '<div class="seg-mini">' +
            '<button class="' + (tab === 'mounts' ? 'active' : '') + '" style="padding:7px 16px;" data-action="setState" data-key="dMountTab" data-val="mounts">网盘 / NAS 存储挂载 (4)</button>' +
            '<button class="' + (tab === 'servers' ? 'active' : '') + '" style="padding:7px 16px;" data-action="setState" data-key="dMountTab" data-val="servers">外部 Emby / Jellyfin (3)</button>' +
          '</div>' +
          '<div style="display:flex;gap:8px;">' +
            '<button class="tool-pill" data-action="openModal" data-modal="unmatched">' + ico('warn', 13) + '<span>未匹配文件 (' + P.UNMATCHED.length + ')</span></button>' +
            '<button class="tool-pill active" data-action="toast" data-msg="已打开添加存储源 / 服务器向导">' + ico('plus', 13) + '<span>添加源</span></button>' +
          '</div>' +
        '</div>' +
        (tab === 'mounts'
          ? '<div class="d-2col-cards">' +
              P.MOUNTS.map(function (mt) {
                const pm = String(mt.path || '').match(/^(.*?)\s*\(([^)]+)\)$/);
                const rawPath = pm ? pm[1] : mt.path;
                const countBadge = pm ? pm[2] : '';
                return (
                  '<div class="d-mount-card' + (mt.warn ? ' warn' : '') + '">' +
                    '<div class="d-mount-top">' +
                      '<div class="drive-badge">' + (mt.icon ? '<img src="' + mt.icon + '" alt="">' : ico(mt.icoName || 'server', 20)) + '</div>' +
                      '<div style="flex:1;min-width:0;">' +
                        '<div style="display:flex;justify-content:space-between;align-items:center;">' +
                          '<strong style="font-size:15px;">' + esc(mt.name) + '</strong>' +
                          '<span class="sync-pill" style="background:' + (mt.warn ? 'var(--warn-soft)' : 'var(--good-soft)') + ';color:' + (mt.warn ? 'var(--warn)' : 'var(--good)') + ';">' + esc(mt.speed) + '</span>' +
                        '</div>' +
                        '<div style="font-size:12px;color:var(--text-muted);margin-top:3px;">' + esc(mt.kindLabel) + ' · ' + esc(mt.status) + '</div>' +
                        '<div class="d-mount-path-row">' +
                          '<span class="d-mount-path" title="' + esc(rawPath) + '">' + esc(rawPath) + '</span>' +
                          (countBadge ? '<span class="spec-tag">' + esc(countBadge) + '</span>' : '') +
                        '</div>' +
                      '</div>' +
                    '</div>' +
                    '<div class="card-actions-bar">' +
                      '<button class="mini-action-btn" data-action="toast" data-msg="正在打开 ' + esc(mt.name) + ' 文件直览">' + ico('folder', 13) + '<span>浏览文件</span></button>' +
                      (String(mt.kindLabel || '').indexOf('夸克') !== -1 && String(mt.kindLabel || '').indexOf('飞牛') === -1
                        ? '<button class="mini-action-btn ' + (mt.warn ? 'warn' : 'primary') + '" data-action="toast" data-msg="已开始增量扫描 ' + esc(mt.name) + '">' + ico('refresh', 13) + '<span>' + (mt.warn ? '重新扫码续期' : '增量扫描') + '</span></button>'
                        : '') +
                      '<button class="mini-action-btn" data-action="toast" data-msg="请先确认后对 ' + esc(mt.name) + ' 执行全盘扫描">' + ico('search', 13) + '<span>全盘扫描</span></button>' +
                    '</div>' +
                  '</div>'
                );
              }).join('') +
            '</div>'
          : '<div class="d-2col-cards">' +
              P.SERVERS.map(function (srv) {
                return (
                  '<div class="d-mount-card">' +
                    '<div class="d-mount-top">' +
                      '<div class="drive-badge"><img src="' + srv.icon + '" alt=""></div>' +
                      '<div style="flex:1;min-width:0;">' +
                        '<div style="display:flex;justify-content:space-between;align-items:center;">' +
                          '<strong style="font-size:15px;">' + esc(srv.name) + '</strong>' +
                          '<span class="sync-pill" style="background:' + (srv.online ? 'var(--good-soft)' : 'var(--danger-soft)') + ';color:' + (srv.online ? 'var(--good)' : 'var(--danger)') + ';">' + (srv.online ? '在线 · ' + srv.ping : '离线') + '</span>' +
                        '</div>' +
                        '<div style="font-size:12px;color:var(--text-muted);margin-top:3px;">' + esc(srv.backend) + ' · ' + esc(srv.url) + '</div>' +
                      '</div>' +
                    '</div>' +
                    '<div style="display:flex;flex-wrap:wrap;gap:6px;margin-top:12px;">' +
                      srv.libraries.map(function (lib) {
                        return '<button class="chip" data-action="goto" data-page="d-library">' + esc(lib.name) + ' ' + lib.count + '</button>';
                      }).join('') +
                    '</div>' +
                  '</div>'
                );
              }).join('') +
            '</div>') +
      '</div>'
    );
  };

  // 13. d-settings (flattened single-page stream + filter & quick scroll anchors)
  D['d-settings'] = function (state) {
    const query = (state.dSettingsQuery || '').trim().toLowerCase();
    const activeAnchor = state.dSettingsAnchor || 'set-account';

    function segGroup(options, currentVal, buildAttrs) {
      return (
        '<div class="d-set-seg">' +
          options.map(function (opt) {
            const isAct = opt.val === currentVal;
            return '<button class="d-set-seg-btn' + (isAct ? ' active' : '') + '" ' + buildAttrs(opt) + '>' + esc(opt.label) + '</button>';
          }).join('') +
        '</div>'
      );
    }

    const sections = [
      {
        id: 'set-account',
        anchorLabel: '账号与同步',
        title: '账号与工作区概览',
        icon: 'user',
        rows: [
          {
            keywords: '账号 同步 登录 云端 工作区 扫码 片源 退出',
            customCard:
              '<div class="d-set-card d-set-acct-card">' +
                '<div style="display:flex;justify-content:space-between;align-items:center;gap:12px;flex-wrap:wrap;">' +
                  '<div style="display:flex;align-items:center;gap:12px;">' +
                    '<span class="d-avatar lg"><img src="' + BRAND.defaultAvatar + '" alt="默认头像"></span>' +
                    '<div>' +
                      '<div style="display:flex;align-items:center;gap:8px;flex-wrap:wrap;">' +
                        '<strong style="font-size:15.5px;">' + (state.loggedIn ? '小林 (lin)' : '当前为本地免登录模式') + '</strong>' +
                        '<span class="sync-pill' + (state.syncing ? ' syncing' : '') + '" style="font-size:11px;">' + (state.syncing ? '正在同步…' : (state.loggedIn ? '已同步 · 4 个媒体库' : '离线模式')) + '</span>' +
                      '</div>' +
                      '<div style="font-size:12px;color:var(--text-muted);margin-top:3px;">同步节点：https://github.com/fu5502/DSPLAY · 已对齐 328 部影片</div>' +
                    '</div>' +
                  '</div>' +
                  '<button class="tool-pill active' + (state.syncing ? ' is-syncing' : '') + '"' + (state.syncing ? ' disabled' : '') + ' data-action="triggerSync">' + ico('refresh', 14) + '<span>' + (state.syncing ? '同步中…' : '立即同步') + '</span></button>' +
                '</div>' +
                '<div class="d-set-quick-actions">' +
                  '<button class="tool-pill" data-action="goto" data-page="d-auth">' + ico('scan', 14) + ' 手机扫码授权</button>' +
                  '<button class="tool-pill" data-action="goto" data-page="d-mounts">' + ico('server', 14) + ' 片源与服务器</button>' +
                  '<button class="tool-pill d-set-danger-btn" data-action="toggleLogin">' +
                    (state.loggedIn ? '退出当前云账号' : '登录云账号') +
                  '</button>' +
                '</div>' +
              '</div>'
          }
        ]
      },
      {
        id: 'set-sources',
        anchorLabel: '片源与服务器',
        title: '片源与服务器',
        icon: 'server',
        rows: [
          {
            title: '存储挂载（网盘 / NAS / 本地目录）',
            sub: '管理夸克网盘、阿里云盘、115、SMB / WebDAV 与本机目录挂载',
            keywords: '片源 挂载 存储 网盘 夸克 阿里 115 smb webdav nas 本地',
            ctrl:
              '<div style="display:flex;gap:6px;">' +
                '<button class="tool-pill" data-action="goto" data-page="d-mounts">管理挂载</button>' +
                '<button class="tool-pill active" data-action="toast" data-msg="已打开添加存储挂载向导">添加挂载</button>' +
              '</div>'
          },
          {
            title: '外部媒体服务器（Emby / Jellyfin）',
            sub: '添加、测速与切换外部 Emby / Jellyfin 媒体服务器连接',
            keywords: '服务器 外部 emby jellyfin media server 连接',
            ctrl:
              '<div style="display:flex;gap:6px;">' +
                '<button class="tool-pill" data-action="goto" data-page="d-mounts">管理服务器</button>' +
                '<button class="tool-pill" data-action="toast" data-msg="已打开添加外部服务器向导">添加服务器</button>' +
              '</div>'
          },
          {
            title: 'IPTV 直播源与 EPG',
            sub: '配置 M3U / TXT 频道订阅源与 XMLTV 电子节目单',
            keywords: 'iptv 直播源 m3u txt epg 频道',
            ctrl: '<button class="tool-pill" data-action="goto" data-page="d-iptv">管理直播源</button>'
          },
          {
            title: '片源与服务器总览工作台',
            sub: '在一个工作台集中查看挂载状态、外部服务器与未匹配待纠偏数',
            keywords: '片源 服务器 总览 工作台 hub',
            ctrl: '<button class="tool-pill" data-action="goto" data-page="d-mounts">打开总览</button>'
          }
        ]
      },
      {
        id: 'set-playback',
        anchorLabel: '播放与解码',
        title: '视频播放与解码',
        icon: 'play',
        rows: [
          {
            title: 'MPV 硬件解码加速',
            sub: '优先启用 D3D11 / VideoToolbox 硬解，降低高码率 CPU 占用',
            keywords: 'mpv hwdec d3d11 硬件解码 播放',
            toggleKey: 'hwDecode',
            toggleVal: !!state.hwDecode
          },
          {
            title: 'HDR / 杜比视界色彩映射',
            sub: '自动匹配显示器 SDR/HDR 色域并校准峰值亮度',
            keywords: 'hdr dolby vision 色彩',
            toggleKey: 'hdrMatch',
            toggleVal: !!state.hdrMatch
          },
          {
            title: '帧率自适应屏幕刷新率',
            sub: '全屏播放时按片源 23.976 / 24 / 60fps 自动匹配',
            keywords: 'fps 刷新率 匹配',
            toggleKey: 'frameMatch',
            toggleVal: !!state.frameMatch
          },
          {
            title: '默认播放画质策略',
            sub: '局域网与网盘片源的默认起播规格',
            keywords: '画质 原画 4k 1080p 码率',
            ctrl: segGroup(
              [{ val: '原画直出', label: '原画直出' }, { val: '4K 高码', label: '4K 高码' }, { val: '1080P', label: '1080P' }],
              state.dDefaultQuality || '原画直出',
              function (o) { return 'data-action="setState" data-key="dDefaultQuality" data-val="' + esc(o.val) + '"'; }
            )
          },
          {
            title: '音频源码直通输出',
            sub: '将 Dolby / DTS 音轨透传至功放或条形音箱',
            keywords: '音频 源码 直通 dolby dts passthrough',
            toggleKey: 'audioPassthrough',
            toggleVal: !!state.audioPassthrough
          },
          {
            title: '实时电影字幕样式预览',
            sub: '在电影画面上直接调整字号、描边、位置与底色透明度（仅需进入一层）',
            keywords: '字幕 样式 颜色 字号 预览',
            ctrl: '<button class="tool-pill active" data-action="goto" data-page="d-subtitle">' + ico('subtitle', 14) + ' 字幕预览</button>'
          },
          {
            title: 'MPV 参数配置与外置播放器',
            sub: '高级 mpv.conf 自定义指令或指定第三方播放器打开',
            keywords: 'mpv conf 外置播放器 potplayer iina',
            ctrl:
              '<div style="display:flex;gap:6px;">' +
                '<button class="tool-pill" data-action="toast" data-msg="已打开 MPV 配置编辑器">MPV 配置</button>' +
                '<button class="tool-pill" data-action="toast" data-msg="当前使用内置 MPV 引擎">外置播放器</button>' +
              '</div>'
          }
        ]
      },
      {
        id: 'set-appearance',
        anchorLabel: '外观与常规',
        title: '外观、视图与常规',
        icon: 'palette',
        rows: [
          {
            title: '界面主题配色',
            sub: '即点即换全局主题，无需离开设置页',
            keywords: '主题 外观 深色 oled 浅色 theme',
            ctrl: segGroup(
              [{ val: 'dark', label: '影院深色' }, { val: 'oled', label: 'OLED 纯黑' }, { val: 'light', label: '清透浅色' }],
              state.theme,
              function (o) { return 'data-action="setTheme" data-theme-val="' + esc(o.val) + '"'; }
            )
          },
          {
            title: '媒体库默认展示方式',
            sub: '控制「电影 / 剧集」浏览页默认采用海报墙还是双列详情列表',
            keywords: '媒体库 视图 海报墙 详情列表 卡片',
            ctrl: segGroup(
              [{ val: 'grid', label: '海报墙' }, { val: 'list', label: '详情列表' }],
              state.dLibView || 'grid',
              function (o) { return 'data-action="setState" data-key="dLibView" data-val="' + esc(o.val) + '"'; }
            )
          },
          {
            title: '防剧透模糊（未看集剧照）',
            sub: '隐藏未观看剧集的剧照细节与剧情摘要，防止剧透',
            keywords: '防剧透 剧照 模糊 spoiler',
            toggleKey: 'hideSpoilers',
            toggleVal: !!state.hideSpoilers
          },
          {
            title: '启动时自动全屏',
            sub: '每次打开桌面客户端后自动最大化并进入全屏视口',
            keywords: '全屏 启动 窗口',
            toggleKey: 'startFullscreen',
            toggleVal: !!state.startFullscreen
          },
          {
            title: '启动默认页与界面语言',
            sub: '默认首屏：发现首页 · 显示语言：简体中文',
            keywords: '语言 简体中文 启动 页 常规',
            ctrl:
              '<div style="display:flex;gap:6px;align-items:center;">' +
                '<span class="spec-tag">发现首页</span>' +
                '<button class="tool-pill" data-action="toast" data-msg="当前语言：简体中文">简体中文</button>' +
              '</div>'
          }
        ]
      },
      {
        id: 'set-scraper',
        anchorLabel: '刮削与元数据',
        title: '刮削与元数据',
        icon: 'sparkle',
        rows: [
          {
            title: '首选刮削语言',
            sub: '优先拉取中文片名、简介与豆瓣 / TMDB 评分',
            keywords: '刮削 语言 tmdb 豆瓣 元数据',
            ctrl: '<button class="tool-pill" data-action="cycleScraperLang">' + esc(state.scraperLang) + '</button>'
          },
          {
            title: '官方代理刮削服务',
            sub: '内置加密元数据网关，无需本地代理即可快速拉取海报',
            keywords: '刮削 代理 网关 连接',
            ctrl: '<span class="sync-pill">连通正常 · 32ms</span>'
          },
          {
            title: '未自动匹配文件纠偏与 API 配置',
            sub: '当前有 ' + P.UNMATCHED.length + ' 个文件待手动指定片名，或自定义 TMDB Key',
            keywords: '未匹配 手动修正 tmdb key 刮削',
            ctrl:
              '<div style="display:flex;gap:6px;">' +
                '<button class="tool-pill active" data-action="openModal" data-modal="unmatched">去处理 (' + P.UNMATCHED.length + ')</button>' +
                '<button class="tool-pill" data-action="toast" data-msg="已使用官方内置刮削配额">高级配置</button>' +
              '</div>'
          }
        ]
      },
      {
        id: 'set-downloads',
        anchorLabel: '下载与互联',
        title: '离线下载与局域网互联',
        icon: 'download',
        rows: [
          {
            title: '本机离线缓存目录',
            sub: 'C:\\Users\\lin\\AppData\\Roaming\\DSplay\\downloads',
            monoSub: true,
            keywords: '下载 目录 离线 缓存 路径',
            ctrl:
              '<div style="display:flex;gap:6px;">' +
                '<button class="tool-pill" data-action="goto" data-page="d-downloads">管理下载</button>' +
                '<button class="tool-pill" data-action="toast" data-msg="目录选择对话框已在桌面端打开">更改目录</button>' +
              '</div>'
          },
          {
            title: '允许手机 DSplay 局域网遥控本桌面端',
            sub: '端口 19820 就绪，手机可随时推片与控播（设备名：书房 Windows 主机）',
            keywords: '局域网 遥控 手机 投屏 dlna 设备名称',
            toggleKey: 'remoteHostOn',
            toggleVal: !!state.remoteHostOn
          }
        ]
      },
      {
        id: 'set-general',
        anchorLabel: '控制与关于',
        title: '控制、备份与关于',
        icon: 'tune',
        rows: [
          {
            title: '全局键盘快捷键',
            sub: 'Space 暂停 · ←/→ 快进退 · F 全屏 · D 弹幕 · Ctrl K 全局搜索',
            keywords: '快捷键 热键 键盘',
            ctrl: '<button class="tool-pill" data-action="toast" data-msg="共配置 18 组播放快捷键">编辑快捷键</button>'
          },
          {
            title: '配置导出与备份恢复',
            sub: '将播放偏好、快捷键与媒体库视图设置保存为 JSON 备份',
            keywords: '导出 导入 备份 恢复 配置',
            ctrl:
              '<div style="display:flex;gap:6px;">' +
                '<button class="tool-pill" data-action="toast" data-msg="设置已导出为 JSON">导出</button>' +
                '<button class="tool-pill" data-action="toast" data-msg="请选择配置文件导入">导入</button>' +
              '</div>'
          },
          {
            title: '版本更新与运行日志',
            sub: 'DSplay 桌面端 v2.26.46 · Windows x64 Release',
            keywords: '更新 检查 版本 日志 诊断 关于',
            ctrl:
              '<div style="display:flex;gap:6px;">' +
                '<button class="tool-pill" data-action="toast" data-msg="当前已是最新版本 v2.26.46">检查更新</button>' +
                '<button class="tool-pill" data-action="toast" data-msg="日志导出目录已就绪">日志</button>' +
              '</div>'
          }
        ]
      }
    ];

    const visibleSections = sections.map(function (sec) {
      const matchedRows = sec.rows.filter(function (row) {
        if (!query) return true;
        const hay = ((row.title || '') + ' ' + (row.sub || '') + ' ' + (row.keywords || '') + ' ' + sec.title).toLowerCase();
        return hay.indexOf(query) !== -1;
      });
      return { id: sec.id, anchorLabel: sec.anchorLabel, title: sec.title, icon: sec.icon, rows: matchedRows };
    }).filter(function (sec) {
      return sec.rows.length > 0;
    });

    const matchedIds = {};
    let totalMatches = 0;
    visibleSections.forEach(function (sec) {
      matchedIds[sec.id] = true;
      totalMatches += sec.rows.length;
    });

    const asideHtml =
      '<aside class="d-set-aside">' +
        '<div class="d-set-filter">' +
          ico('search', 14) +
          '<input type="text" aria-label="过滤设置项" placeholder="过滤设置项…" value="' + esc(state.dSettingsQuery || '') + '" data-action="settingsFilter">' +
          (query ? '<button class="d-set-clear" title="清空" aria-label="清空过滤词" data-action="clearSettingsFilter">' + ico('close', 11) + '</button>' : '') +
        '</div>' +
        (query ? '<span class="d-set-filter-meta">找到 ' + totalMatches + ' 项</span>' : '') +
        '<nav class="d-set-anchors" aria-label="设置分组目录">' +
          sections.map(function (sec) {
            const visibleMatch = visibleSections.find(function (v) { return v.id === sec.id; });
            const cnt = query ? (visibleMatch ? visibleMatch.rows.length : 0) : sec.rows.length;
            const isAct = activeAnchor === sec.id && (!query || matchedIds[sec.id]);
            const isDim = query && !matchedIds[sec.id];
            return (
              '<button class="d-set-anchor' + (isAct ? ' active' : '') + (isDim ? ' dimmed' : '') + '"' + (isDim ? ' disabled' : '') + ' data-action="scrollSettingsAnchor" data-target="' + sec.id + '">' +
                ico(sec.icon, 15) +
                '<span class="d-set-anchor-lbl">' + esc(sec.anchorLabel) + '</span>' +
                '<span class="d-set-anchor-cnt">' + cnt + '</span>' +
              '</button>'
            );
          }).join('') +
        '</nav>' +
      '</aside>';

    const streamHtml = visibleSections.length
      ? visibleSections.map(function (sec) {
          const customCards = sec.rows.filter(function (r) { return r.customCard; }).map(function (r) { return r.customCard; }).join('');
          const standardRows = sec.rows.filter(function (r) { return !r.customCard; });
          return (
            '<section class="d-set-sec" id="' + sec.id + '">' +
              '<div class="d-set-sec-hdr">' +
                '<span class="d-set-sec-ico">' + ico(sec.icon, 14) + '</span>' +
                '<span class="d-set-sec-title">' + esc(sec.title) + '</span>' +
                '<span class="d-set-sec-count">' + sec.rows.length + ' 项</span>' +
              '</div>' +
              customCards +
              (standardRows.length
                ? '<div class="d-set-card">' +
                    standardRows.map(function (row) {
                      if (row.toggleKey) {
                        return (
                          '<button type="button" class="d-set-row d-set-row-toggle" role="switch" aria-checked="' + (row.toggleVal ? 'true' : 'false') + '" data-action="toggle" data-key="' + esc(row.toggleKey) + '">' +
                            '<span style="min-width:0;"><strong>' + esc(row.title) + '</strong><small' + (row.monoSub ? ' class="mono-path"' : '') + '>' + esc(row.sub) + '</small></span>' +
                            '<span style="flex-shrink:0;">' + renderVisualSwitch(row.toggleVal) + '</span>' +
                          '</button>'
                        );
                      }
                      return (
                        '<div class="d-set-row">' +
                          '<div style="min-width:0;"><strong>' + esc(row.title) + '</strong><small' + (row.monoSub ? ' class="mono-path"' : '') + '>' + esc(row.sub) + '</small></div>' +
                          '<div style="flex-shrink:0;">' + row.ctrl + '</div>' +
                        '</div>'
                      );
                    }).join('') +
                  '</div>'
                : '') +
            '</section>'
          );
        }).join('')
      : '<div class="d-set-card" style="text-align:center;padding:34px 20px;">' +
          '<div style="font-size:15px;font-weight:700;">未找到匹配的设置项</div>' +
          '<div style="font-size:12.5px;color:var(--text-muted);margin-top:6px;">试试搜索“硬解”“字幕”“主题”或“刮削”</div>' +
          '<button class="tool-pill active" style="margin-top:14px;" data-action="clearSettingsFilter">清空筛选条件</button>' +
        '</div>';

    return (
      '<div class="d-settings-flat">' +
        asideHtml +
        '<div class="d-set-stream">' + streamHtml + '</div>' +
      '</div>'
    );
  };

  // 14. d-subtitle
  D['d-subtitle'] = function (state) {
    const sz = Math.round(16 + (state.subSize - 28) * 0.45);
    const posStyle = state.subPos === '顶部' ? 'top:18px;' : 'bottom:18px;';
    const bgAlpha = (state.subBgAlpha / 100).toFixed(2);
    const themes = [
      { id: 'dark', name: '影院深色', bg: '#0e1015', dot: '#ff7e57' },
      { id: 'oled', name: 'OLED 纯黑', bg: '#000000', dot: '#ff7e57' },
      { id: 'light', name: '清透浅色', bg: '#f3f5f8', dot: '#ef6337' }
    ];

    return (
      '<div class="d-sub-split">' +
        '<div class="d-sub-preview-col">' +
          '<div class="d-sub-stage">' +
            '<img src="' + (state.dSubScene === 'night' ? ART.nightFerry : ART.ferry) + '" alt="字幕实时预览">' +
            '<div class="sub-preview-text" style="' + posStyle + 'font-size:' + sz + 'px;color:' + esc(state.subColor) + ';background:rgba(0,0,0,' + bgAlpha + ');font-weight:' + (state.subBold ? '800' : '500') + ';text-shadow:0 2px 4px rgba(0,0,0,0.95);">“下一班渡轮，会在雾散之前靠岸吗？”</div>' +
          '</div>' +
          '<div style="display:flex;justify-content:space-between;align-items:center;margin-top:10px;gap:10px;">' +
            '<div style="display:flex;align-items:center;gap:8px;min-width:0;">' +
              '<span style="font-size:12px;color:var(--text-muted);">实时预览剧照（所见即所得）</span>' +
              '<span class="spec-tag accent">' + state.subSize + 'px · ' + esc(state.subPos) + ' · 底色 ' + state.subBgAlpha + '%</span>' +
            '</div>' +
            '<div class="seg-mini"><button class="' + (state.dSubScene !== 'night' ? 'active' : '') + '" data-action="setState" data-key="dSubScene" data-val="day">日间海湾</button><button class="' + (state.dSubScene === 'night' ? 'active' : '') + '" data-action="setState" data-key="dSubScene" data-val="night">暗夜街景</button></div>' +
          '</div>' +
        '</div>' +
        '<div class="d-sub-ctrl-col">' +
          '<div class="d-set-card" style="padding:14px 16px;margin-bottom:12px;">' +
            '<div style="font-size:13px;font-weight:800;margin-bottom:10px;">统一品牌主题（实时切换全工作台）</div>' +
            '<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;">' +
              themes.map(function (th) {
                const on = state.theme === th.id;
                return '<button class="d-theme-chip' + (on ? ' active' : '') + '" data-action="setTheme" data-theme-val="' + th.id + '"><span class="d-theme-ball" style="background:' + th.bg + ';border-color:' + th.dot + ';"></span><strong>' + th.name + '</strong></button>';
              }).join('') +
            '</div>' +
          '</div>' +
          '<div class="d-set-card">' +
            '<div style="display:flex;align-items:center;justify-content:space-between;padding:4px 0 10px;border-bottom:1px solid var(--outline);">' +
              '<span style="font-size:13px;font-weight:800;">字幕样式实时调节</span>' +
              '<button class="tool-pill" style="padding:4px 9px;font-size:11.5px;" data-action="resetSubtitleStyle">恢复默认</button>' +
            '</div>' +
            '<div class="d-set-row"><div><strong>字号大小 (' + state.subSize + ')</strong></div><div style="display:flex;gap:6px;">' + [30, 38, 46].map(function (v) { return '<button class="chip' + (state.subSize === v ? ' active' : '') + '" data-action="setState" data-key="subSize" data-val="' + v + '">' + v + '</button>'; }).join('') + '</div></div>' +
            '<div class="d-set-row"><div><strong>字体颜色</strong></div><div style="display:flex;gap:8px;">' + [{ hex: '#ffffff', name: '白色' }, { hex: '#ffe066', name: '鹅黄' }, { hex: '#8be9fd', name: '冰蓝' }].map(function (c) { return '<button class="d-sub-color-btn" title="' + c.name + '" aria-label="字幕颜色：' + c.name + '" aria-pressed="' + (state.subColor === c.hex ? 'true' : 'false') + '" style="background:' + c.hex + ';border:2.5px solid ' + (state.subColor === c.hex ? 'var(--accent)' : 'var(--outline-strong)') + ';" data-action="setState" data-key="subColor" data-val="' + c.hex + '"></button>'; }).join('') + '</div></div>' +
            '<div class="d-set-row"><div><strong>显示位置</strong></div><div style="display:flex;gap:6px;">' + ['底部', '顶部'].map(function (p) { return '<button class="chip' + (state.subPos === p ? ' active' : '') + '" data-action="setState" data-key="subPos" data-val="' + p + '">' + p + '</button>'; }).join('') + '</div></div>' +
            '<div class="d-set-row"><div><strong>半透明背景底色 (' + state.subBgAlpha + '%)</strong></div><div style="display:flex;gap:6px;">' + [0, 40, 75].map(function (a) { return '<button class="chip' + (state.subBgAlpha === a ? ' active' : '') + '" data-action="setState" data-key="subBgAlpha" data-val="' + a + '">' + a + '%</button>'; }).join('') + '</div></div>' +
            '<div class="d-set-row"><div><strong>粗体显示</strong></div>' + renderSwitch(state.subBold, 'toggle', 'subBold') + '</div>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  P.desktopScreens = D;
  P.renderDesktopShell = renderDesktopShell;
  P.renderPlayerOverlaySheet = renderPlayerOverlaySheet;
  P.desktopModals = {
    browseFilter: function (state) {
      return {
        title: '复合筛选条件',
        html:
          '<div style="font-size:12px;font-weight:700;color:var(--text-muted);margin-bottom:8px;">观看状态</div>' +
          '<div style="display:flex;gap:8px;margin-bottom:14px;">' + ['全部', '未看', '在看'].map(function (s) { return '<button class="chip' + (state.filterStatus === s ? ' active' : '') + '" data-action="setState" data-key="filterStatus" data-val="' + s + '">' + s + '</button>'; }).join('') + '</div>' +
          '<div style="font-size:12px;font-weight:700;color:var(--text-muted);margin-bottom:8px;">片源存储</div>' +
          '<div style="display:flex;flex-wrap:wrap;gap:8px;margin-bottom:16px;">' + ['全部', '夸克网盘', '家庭 NAS', '阿里云盘', '115 网盘'].map(function (s) { return '<button class="chip' + (state.filterSource === s ? ' active' : '') + '" data-action="setState" data-key="filterSource" data-val="' + s + '">' + s + '</button>'; }).join('') + '</div>' +
          '<button class="btn-primary" data-action="closeModal">完成筛选</button>'
      };
    },
    liveLines: function (state) {
      const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];
      return {
        title: ch.name + ' · 选择直播线路',
        html:
          '<div style="display:flex;flex-direction:column;gap:8px;">' +
            ch.lines.map(function (l, idx) {
              return '<button class="d-drawer-row' + (state.activeLineIdx === idx ? ' active' : '') + '" data-action="pickLiveLineDesktop" data-idx="' + idx + '"><span>' + esc(l) + '</span>' + (state.activeLineIdx === idx ? ico('check', 16) : '') + '</button>';
            }).join('') +
          '</div>'
      };
    },
    syncInfo: function (state) {
      return {
        title: '账号与云同步状态',
        html:
          '<div class="d-set-card" style="margin-bottom:12px;"><strong style="font-size:14px;">' + (state.loggedIn ? '小林 (lin) · 家庭影院同步节点' : '未登录云端账号') + '</strong><div style="font-size:12px;color:var(--text-muted);margin-top:4px;">上次对齐：刚刚 · 328 部影片进度已同步</div></div>' +
          '<button class="btn-primary" style="margin-bottom:8px;" data-action="triggerSync">立即增量同步</button>' +
          '<button class="btn-secondary" data-action="toggleLogin">' + (state.loggedIn ? '退出登录（切换为本地库）' : '立即登录') + '</button>'
      };
    },
    unmatched: function () {
      return {
        title: '未自动匹配文件人工纠偏 (' + P.UNMATCHED.length + ')',
        html:
          '<div style="display:flex;flex-direction:column;gap:8px;margin-bottom:12px;">' +
            P.UNMATCHED.map(function (u) {
              return '<div class="d-set-card" style="padding:10px 12px;"><div style="font-size:12.5px;font-weight:700;word-break:break-all;">' + esc(u.filename) + '</div><div style="font-size:11.5px;color:var(--text-muted);margin-top:3px;">' + esc(u.source) + ' · ' + esc(u.size) + '</div><div style="margin-top:8px;"><button class="tool-pill active" data-action="toast" data-msg="已匹配为《山野来信 (2025)》">匹配为《山野来信》</button></div></div>';
            }).join('') +
          '</div>' +
          '<button class="btn-secondary" data-action="closeModal">关闭</button>'
      };
    },
    skipIntro: function () {
      return {
        title: '设置跳过片头片尾',
        html:
          '<div style="font-size:12.5px;color:var(--text-secondary);margin-bottom:12px;">针对《春日列车》全剧生效，并同步到手机端与 TV 端。</div>' +
          '<div class="d-set-card" style="margin-bottom:12px;"><div class="d-set-row"><span>片头跳过长度</span><strong style="color:var(--accent);">01:30</strong></div><div class="d-set-row"><span>片尾提前切集</span><strong style="color:var(--accent);">02:10</strong></div></div>' +
          '<button class="btn-primary" data-action="closeModal">保存设置</button>'
      };
    }
  };
})();
