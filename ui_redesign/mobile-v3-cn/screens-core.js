/* ==========================================================================
   TTPlay Mobile UI Redesign (v3 CN) — Core Screens (Modules 1 to 4, Pages 1-15)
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
    const gotoPage = isSeries ? 'series-detail' : 'movie-detail';
    return (
      '<div class="poster-card" data-action="openMedia" data-id="' + esc(item.id) + '" data-page="' + gotoPage + '">' +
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

  function renderTopBar(state, opts) {
    opts = opts || {};
    const syncText = state.loggedIn ? '云已同步' : '本地库';
    return (
      '<div class="app-topbar">' +
        '<div class="topbar-left">' +
          '<div class="brand-wordmark">' +
            '<img src="' + BRAND.ttplay + '" alt="TTPlay">' +
            '<span>TTPlay</span>' +
          '</div>' +
          '<span class="sync-pill' + (state.syncing ? ' syncing' : '') + '" data-action="openSheet" data-sheet="syncInfo" style="cursor:pointer;">' +
            ico(state.syncing ? 'refresh' : 'cloud', 12) +
            '<span>' + (state.syncing ? '增量同步中…' : syncText) + '</span>' +
          '</span>' +
        '</div>' +
        '<div class="topbar-actions">' +
          (opts.showFilter ? '<button class="icon-btn" title="筛选与排序" data-action="openSheet" data-sheet="browseFilter">' + ico('tune', 17) + (state.filterActive ? '<i class="dot"></i>' : '') + '</button>' : '') +
          '<button class="icon-btn" title="扫一扫授权登录" data-action="goto" data-page="auth-qr">' + ico('scan', 17) + '</button>' +
          '<button class="icon-btn" title="离线下载" data-action="goto" data-page="downloads">' + ico('download', 17) + '<i class="dot"></i></button>' +
          '<button class="avatar-btn" title="账号菜单" data-action="openSheet" data-sheet="accountMenu">' + (state.loggedIn ? '林' : ico('user', 16)) + '</button>' +
        '</div>' +
      '</div>'
    );
  }

  function renderSubHeader(title, rightHtml) {
    return (
      '<div class="nav-sub-bar">' +
        '<div style="display:flex;align-items:center;gap:8px;min-width:0;">' +
          '<button class="icon-btn" data-action="back" title="返回">' + ico('back', 18) + '</button>' +
          '<span class="nav-sub-title">' + title + '</span>' +
        '</div>' +
        '<div style="display:flex;align-items:center;gap:6px;">' + (rightHtml || '') + '</div>' +
      '</div>'
    );
  }

  function renderSwitch(on, action, key) {
    return (
      '<button class="ios-switch' + (on ? ' on' : '') + '" data-action="' + action + '" data-key="' + esc(key) + '" aria-pressed="' + (on ? 'true' : 'false') + '">' +
        '<span class="ios-switch-knob"></span>' +
      '</button>'
    );
  }

  P.helpers = {
    esc: esc,
    renderPosterCard: renderPosterCard,
    renderTopBar: renderTopBar,
    renderSubHeader: renderSubHeader,
    renderSwitch: renderSwitch
  };

  const R = {};

  // 1. auth-entry
  R['auth-entry'] = function (state) {
    return (
      '<div style="position:relative;min-height:100%;display:flex;flex-direction:column;justify-content:space-between;padding:24px 18px 28px;overflow:hidden;">' +
        '<img src="' + ART.mountains + '" alt="" style="position:absolute;inset:0;width:100%;height:100%;object-fit:cover;opacity:0.26;filter:blur(6px) scale(1.08);pointer-events:none;">' +
        '<div style="position:absolute;inset:0;background:linear-gradient(180deg,var(--bg) 0%,transparent 35%,var(--bg) 88%);pointer-events:none;"></div>' +
        '<div style="position:relative;z-index:2;text-align:center;margin-top:46px;">' +
          '<img src="' + BRAND.ttplay + '" alt="TTPlay" style="width:74px;height:74px;border-radius:20px;box-shadow:0 16px 34px rgba(0,0,0,0.45);">' +
          '<div style="font-size:28px;font-weight:800;margin-top:14px;letter-spacing:-0.5px;">TTPlay</div>' +
          '<div style="font-size:13.5px;color:var(--text-secondary);margin-top:6px;line-height:1.5;">跨网盘、NAS 与 Emby 的私人影院<br>自动刮削海报墙 · 多端进度同步</div>' +
        '</div>' +
        '<div style="position:relative;z-index:2;display:flex;flex-direction:column;gap:11px;margin-top:24px;">' +
          '<div class="card-box" style="margin:0;cursor:pointer;border-color:rgba(255,126,87,0.45);background:var(--glass-strong);backdrop-filter:blur(16px);" data-action="enterLocal">' +
            '<div style="display:flex;align-items:center;gap:12px;">' +
              '<div class="quick-box-ico" style="width:42px;height:42px;border-radius:12px;">' + ico('folder', 20) + '</div>' +
              '<div style="flex:1;">' +
                '<div style="font-size:15px;font-weight:800;display:flex;align-items:center;gap:6px;">立即本地使用 <span class="spec-tag accent">免登录</span></div>' +
                '<div style="font-size:11.5px;color:var(--text-muted);margin-top:3px;">直接挂载夸克/阿里/SMB 或连接 Emby</div>' +
              '</div>' +
              ico('chevron', 18) +
            '</div>' +
          '</div>' +
          '<div class="card-box" style="margin:0;cursor:pointer;background:var(--glass);backdrop-filter:blur(16px);" data-action="goto" data-page="auth-login">' +
            '<div style="display:flex;align-items:center;gap:12px;">' +
              '<div class="m3-tile-ico" style="width:42px;height:42px;border-radius:12px;">' + ico('cloud', 20) + '</div>' +
              '<div style="flex:1;">' +
                '<div style="font-size:15px;font-weight:700;">登录 TTPlay 云同步账号</div>' +
                '<div style="font-size:11.5px;color:var(--text-muted);margin-top:3px;">多设备同步片源、观看进度与电视扫码</div>' +
              '</div>' +
              ico('chevron', 18) +
            '</div>' +
          '</div>' +
          '<button class="mini-action-btn" style="margin-top:4px;background:transparent;color:var(--text-muted);" data-action="goto" data-page="home-empty">' +
            ico('sparkle', 14) + '<span>预览「首次未挂载」引导态</span>' +
          '</button>' +
        '</div>' +
      '</div>'
    );
  };

  // 2. auth-login
  R['auth-login'] = function (state) {
    const isReg = state.authMode === 'register';
    return (
      renderSubHeader(isReg ? '注册账号' : '登录 TTPlay', '') +
      '<div style="padding:18px 16px 28px;">' +
        '<div class="card-box" style="margin:0 0 14px;display:flex;align-items:center;justify-content:space-between;padding:10px 12px;">' +
          '<div style="display:flex;align-items:center;gap:8px;">' +
            '<span style="width:8px;height:8px;border-radius:50%;background:var(--good);"></span>' +
            '<div><div style="font-size:12.5px;font-weight:700;">官方同步节点 · 家庭影院</div><div style="font-size:11px;color:var(--text-muted);">https://play.ttai.net</div></div>' +
          '</div>' +
          '<button class="tool-pill" data-action="toast" data-msg="已支持输入自建服务器地址">切换节点</button>' +
        '</div>' +
        '<div class="seg-mini" style="width:100%;display:grid;grid-template-columns:1fr 1fr;margin-bottom:18px;">' +
          '<button class="' + (!isReg ? 'active' : '') + '" style="padding:8px;" data-action="setState" data-key="authMode" data-val="login">账号登录</button>' +
          '<button class="' + (isReg ? 'active' : '') + '" style="padding:8px;" data-action="setState" data-key="authMode" data-val="register">注册新账号</button>' +
        '</div>' +
        '<div style="margin-bottom:14px;">' +
          '<label class="cn-field-label">用户名</label>' +
          '<input class="cn-input" type="text" value="lin" placeholder="请输入用户名或邮箱">' +
        '</div>' +
        '<div style="margin-bottom:14px;">' +
          '<label class="cn-field-label">密码</label>' +
          '<input class="cn-input" type="' + (state.showPwd ? 'text' : 'password') + '" value="ttplay2026" placeholder="请输入密码">' +
        '</div>' +
        (isReg
          ? '<div style="margin-bottom:14px;"><label class="cn-field-label">确认密码</label><input class="cn-input" type="password" value="ttplay2026" placeholder="再次输入密码"></div>'
          : '') +
        '<div style="display:flex;align-items:center;justify-content:space-between;margin-bottom:18px;font-size:12px;color:var(--text-muted);">' +
          '<label style="display:flex;align-items:center;gap:6px;cursor:pointer;" data-action="toggle" data-key="showPwd">' +
            '<span class="spec-tag">' + (state.showPwd ? '隐藏密码' : '显示密码') + '</span>' +
          '</label>' +
          '<span>登录后自动恢复云端媒体源</span>' +
        '</div>' +
        '<button class="btn-primary" data-action="doLogin">' + (isReg ? '注册并同步片库' : '登录并同步') + '</button>' +
        '<div style="text-align:center;font-size:11.5px;color:var(--text-muted);margin-top:14px;">加密主密钥仅在设备间端到端同步，服务器不保存明文凭据</div>' +
      '</div>'
    );
  };

  // 3. auth-qr
  R['auth-qr'] = function (state) {
    return (
      renderSubHeader('扫一扫授权登录', '<button class="tool-pill" data-action="toast" data-msg="已切换相机闪光灯">' + ico('sun', 13) + '<span>手电筒</span></button>') +
      '<div style="padding:18px 16px;display:flex;flex-direction:column;align-items:center;">' +
        '<div style="position:relative;width:276px;height:276px;border-radius:26px;background:#08090c;border:1px solid var(--outline-strong);display:flex;align-items:center;justify-content:center;overflow:hidden;cursor:pointer;" data-action="openSheet" data-sheet="qrConsent">' +
          '<img src="' + ART.qr + '" alt="二维码" style="width:142px;height:142px;border-radius:12px;opacity:0.86;">' +
          '<div style="position:absolute;inset:24px;border:2px solid rgba(255,126,87,0.85);border-radius:18px;pointer-events:none;"></div>' +
          '<div style="position:absolute;left:28px;right:28px;top:50%;height:2px;background:linear-gradient(90deg,transparent,var(--accent),transparent);box-shadow:0 0 12px var(--accent);"></div>' +
          '<span style="position:absolute;bottom:10px;font-size:11px;background:rgba(0,0,0,0.72);color:#fff;padding:3px 10px;border-radius:999px;">点击模拟扫描电视登录码</span>' +
        '</div>' +
        '<div style="font-size:13.5px;font-weight:700;margin-top:16px;">对准电视 / 电脑端的 TTPlay 登录二维码</div>' +
        '<div style="font-size:12px;color:var(--text-muted);margin-top:4px;text-align:center;">已登录账号：<strong style="color:var(--text);">小林 (lin)</strong> · 扫描后需二次确认才授权</div>' +
        '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;width:100%;margin-top:22px;">' +
          '<button class="btn-secondary" data-action="openSheet" data-sheet="qrConsent">' + ico('photo', 16) + '<span>从相册选图</span></button>' +
          '<button class="btn-primary" data-action="openSheet" data-sheet="qrConsent">' + ico('scan', 16) + '<span>模拟扫码确认</span></button>' +
        '</div>' +
      '</div>'
    );
  };

  // 4. home-empty
  R['home-empty'] = function (state) {
    return (
      renderTopBar(state, {}) +
      '<div style="padding:26px 18px 24px;text-align:center;">' +
        '<img src="' + BRAND.ttplay + '" alt="TTPlay" style="width:68px;height:68px;border-radius:18px;margin:10px auto 14px;display:block;box-shadow:var(--shadow-card);">' +
        '<div style="font-size:21px;font-weight:800;">欢迎来到 TTPlay</div>' +
        '<div style="font-size:13px;color:var(--text-muted);margin-top:6px;line-height:1.55;">媒体库暂为空，添加网盘/NAS 文件源或连接 Emby/Jellyfin，即可自动生成私人海报墙</div>' +
        '<div style="display:flex;justify-content:center;gap:8px;margin:18px 0 22px;">' +
          '<span class="drive-badge" style="width:36px;height:36px;"><img src="' + BRAND.quark + '" alt="夸克"></span>' +
          '<span class="drive-badge" style="width:36px;height:36px;"><img src="' + BRAND.aliyun + '" alt="阿里"></span>' +
          '<span class="drive-badge" style="width:36px;height:36px;"><img src="' + BRAND.baidu + '" alt="百度"></span>' +
          '<span class="drive-badge" style="width:36px;height:36px;"><img src="' + BRAND.pan115 + '" alt="115"></span>' +
          '<span class="drive-badge" style="width:36px;height:36px;"><img src="' + BRAND.emby + '" alt="Emby"></span>' +
          '<span class="drive-badge" style="width:36px;height:36px;"><img src="' + BRAND.jellyfin + '" alt="Jellyfin"></span>' +
        '</div>' +
        '<div style="display:flex;flex-direction:column;gap:10px;">' +
          '<button class="btn-primary" data-action="goto" data-page="mount-add">' + ico('plus', 17) + '<span>添加网盘 / NAS / 本地文件源</span></button>' +
          '<button class="btn-secondary" data-action="goto" data-page="server-add">' + ico('server', 17) + '<span>连接 Emby / Jellyfin 服务器</span></button>' +
        '</div>' +
        '<div class="card-box" style="margin:18px 0 0;text-align:left;">' +
          '<div style="font-size:12.5px;font-weight:700;display:flex;align-items:center;gap:6px;">' + ico('cloud', 15) + '<span>已有 TTPlay 云端片库？</span></div>' +
          '<div style="font-size:11.5px;color:var(--text-muted);margin-top:4px;">登录同一账号可立即恢复你在电视或电脑上添加的网盘挂载与观看记录。</div>' +
          '<button class="mini-action-btn primary" style="margin-top:10px;width:100%;" data-action="goto" data-page="auth-login">登录并同步已有片库</button>' +
        '</div>' +
      '</div>'
    );
  };

  // 5. home
  R['home'] = function (state) {
    const cats = [
      { id: 'all', label: '全部' },
      { id: 'movie', label: '电影' },
      { id: 'series', label: '电视剧' },
      { id: 'anime', label: '动漫' },
      { id: 'variety', label: '综艺' },
      { id: 'unmatched', label: '未匹配', badge: P.UNMATCHED.length }
    ];
    const cwList = [P.MOVIES[0], P.SERIES[0], P.MOVIES[2]];
    return (
      renderTopBar(state, {}) +
      '<div class="chips-strip sticky-chips">' +
        cats.map(function (c) {
          const isUnmatched = c.id === 'unmatched';
          const cls = 'chip' + (c.id === 'all' ? ' active' : '') + (isUnmatched ? ' warn' : '');
          const act = isUnmatched ? 'data-action="goto" data-page="unmatched"' : (c.id === 'all' ? '' : 'data-action="openCategory" data-cat="' + c.label + '"');
          return '<button class="' + cls + '" ' + act + '>' + esc(c.label) + (c.badge ? '<span class="chip-badge">' + c.badge + '</span>' : '') + '</button>';
        }).join('') +
      '</div>' +
      (state.showUnmatchedBanner
        ? '<div class="amber-banner" data-action="goto" data-page="unmatched">' +
            '<div class="amber-banner-left">' +
              '<span style="color:var(--warn);">' + ico('warn', 18) + '</span>' +
              '<div>' +
                '<div class="amber-banner-title">有 ' + P.UNMATCHED.length + ' 个网盘文件未自动刮削匹配</div>' +
                '<div class="amber-banner-sub">点击手动指定剧名，补充海报与评分</div>' +
              '</div>' +
            '</div>' +
            '<span class="amber-banner-cta">去纠偏</span>' +
          '</div>'
        : '') +
      '<div class="sec-hdr"><span class="sec-hdr-title">' + ico('play', 14) + '<span>继续观看</span></span><button class="sec-hdr-more" data-action="goto" data-page="category"><span>全部</span>' + ico('chevron', 14) + '</button></div>' +
      '<div class="cw-rail">' +
        cwList.map(function (item) {
          const isS = item.kind !== '电影';
          const sub = isS ? ('第' + (item.currentEp || 3) + '集 · 剩余 26 分钟') : ('已看至 ' + (item.resumeText || '37:18') + ' · ' + item.duration);
          const pct = item.progress || 36;
          return (
            '<div class="cw-card" data-action="openMedia" data-id="' + item.id + '" data-page="' + (isS ? 'series-detail' : 'movie-detail') + '">' +
              '<img src="' + esc(item.backdrop) + '" alt="' + esc(item.title) + '">' +
              '<div class="cw-scrim"></div>' +
              '<div class="cw-top">' +
                '<span class="cw-tag">' + esc(item.spec || '4K') + '</span>' +
                '<span class="cw-src">' + esc(item.source) + '</span>' +
              '</div>' +
              '<div class="cw-bottom">' +
                '<div style="min-width:0;">' +
                  '<div class="cw-title">' + esc(item.title) + '</div>' +
                  '<div class="cw-sub">' + esc(sub) + '</div>' +
                '</div>' +
                '<button class="cw-play" data-action="gotoStop" data-page="player" title="立即续播">' + ico('play', 16) + '</button>' +
              '</div>' +
              '<div class="cw-prog"><div class="cw-prog-bar" style="width:' + pct + '%"></div></div>' +
            '</div>'
          );
        }).join('') +
      '</div>' +
      '<div class="sec-hdr"><span class="sec-hdr-title">' + ico('sparkle', 15) + '<span>最近添加</span></span><button class="sec-hdr-more" data-action="goto" data-page="category"><span>查看更多</span>' + ico('chevron', 14) + '</button></div>' +
      '<div class="poster-grid-3">' +
        [P.MOVIES[0], P.SERIES[0], P.MOVIES[1], P.MOVIES[2], P.MOVIES[3], P.MOVIES[4]].map(function (m) {
          return renderPosterCard(m, { showSource: false });
        }).join('') +
      '</div>' +
      '<div class="sec-hdr"><span class="sec-hdr-title">' + ico('tv', 15) + '<span>热门追剧与番剧</span></span><button class="sec-hdr-more" data-action="openCategory" data-cat="电视剧"><span>电视剧</span>' + ico('chevron', 14) + '</button></div>' +
      '<div class="poster-rail">' +
        P.SERIES.map(function (s) { return renderPosterCard(s, { showSource: true }); }).join('') +
      '</div>' +
      '<div class="sec-hdr"><span class="sec-hdr-title">' + ico('folder', 15) + '<span>精选专题片单</span></span><button class="sec-hdr-more" data-action="goto" data-page="collection"><span>进入片单</span>' + ico('chevron', 14) + '</button></div>' +
      '<div class="card-box" style="display:flex;align-items:center;gap:12px;cursor:pointer;" data-action="goto" data-page="collection">' +
        '<img src="' + ART.opera + '" style="width:54px;height:74px;border-radius:10px;object-fit:cover;">' +
        '<div style="flex:1;">' +
          '<div style="font-size:14px;font-weight:700;">华语高分口碑佳片单</div>' +
          '<div style="font-size:11.5px;color:var(--text-muted);margin-top:3px;">共 6 部 · 豆瓣 8.0+ · 已看 2 部</div>' +
        '</div>' +
        ico('chevron', 18) +
      '</div>'
    );
  };

  // 6. category
  R['category'] = function (state) {
    const activeCat = state.categoryName || '电影';
    const allItems = activeCat === '电视剧' ? P.SERIES : P.MOVIES.concat(P.SERIES);
    const list = allItems.filter(function (item) {
      if (state.filterSource !== '全部' && !item.source.includes(state.filterSource)) return false;
      if (state.filterStatus === '未看' && item.progress > 0) return false;
      if (state.filterStatus === '在看' && !(item.progress > 0 && item.progress < 95)) return false;
      return true;
    });

    const catRow = ['全部', '电影', '电视剧', '动漫', '综艺'].map(function (name) {
      if (name === '全部') return '<button class="chip" data-action="goto" data-page="home">全部</button>';
      return '<button class="chip' + (name === activeCat ? ' active' : '') + '" data-action="openCategory" data-cat="' + name + '">' + name + '</button>';
    }).join('');

    const contentHtml = state.categoryView === 'list'
      ? '<div class="media-list-wrap">' + list.map(function (m) {
          const gotoPage = m.kind === '电影' || m.kind === '纪录片' ? 'movie-detail' : 'series-detail';
          return (
            '<div class="media-row-card" data-action="openMedia" data-id="' + m.id + '" data-page="' + gotoPage + '">' +
              '<div class="media-row-thumb"><img src="' + esc(m.poster) + '" alt="' + esc(m.title) + '"></div>' +
              '<div class="media-row-info">' +
                '<div class="media-row-title">' + esc(m.title) + ' <span class="spec-tag accent">' + esc(m.spec || '1080P') + '</span></div>' +
                '<div class="media-row-sub">' + esc(m.year) + ' · 豆瓣 ' + esc(m.douban || m.tmdb) + ' · ' + esc(m.source) + '</div>' +
                '<div class="media-row-desc">' + esc(m.summary) + '</div>' +
              '</div>' +
            '</div>'
          );
        }).join('') + '</div>'
      : '<div class="poster-grid-3" style="padding-right:24px;">' + list.map(function (m) {
          return renderPosterCard(m, { showSource: true });
        }).join('') + '</div>';

    return (
      renderTopBar(state, { showFilter: true }) +
      '<div class="chips-strip sticky-chips">' + catRow + '</div>' +
      '<div class="browse-toolbar">' +
        '<span class="browse-count">共 ' + list.length + ' 部 · ' + esc(state.sortBy) + '</span>' +
        '<div class="browse-tools">' +
          '<button class="tool-pill' + (state.filterSource !== '全部' || state.filterStatus !== '全部' ? ' active' : '') + '" data-action="openSheet" data-sheet="browseFilter">' + ico('tune', 13) + '<span>复合筛选</span></button>' +
          '<button class="tool-pill" data-action="toggleCategoryView">' + ico(state.categoryView === 'list' ? 'grid' : 'list', 13) + '<span>' + (state.categoryView === 'list' ? '海报墙' : '列表') + '</span></button>' +
        '</div>' +
      '</div>' +
      '<div class="alpha-rail">' +
        ['#', 'C', 'F', 'H', 'L', 'Q', 'S', 'Y'].map(function (ch, i) {
          return '<span class="' + (i === 6 ? 'active' : '') + '">' + ch + '</span>';
        }).join('') +
      '</div>' +
      contentHtml
    );
  };

  // 7. unmatched
  R['unmatched'] = function (state) {
    const items = P.UNMATCHED.filter(function (u) { return !state.matchedIds[u.id]; });
    return (
      renderSubHeader('未匹配纠偏 (' + items.length + ')', '<button class="tool-pill" data-action="goto" data-page="scraper">' + ico('settings', 13) + '<span>刮削设置</span></button>') +
      '<div style="padding:12px 14px 4px;">' +
        '<div style="font-size:12px;color:var(--text-muted);line-height:1.5;margin-bottom:12px;">以下视频因文件名包含压制组信息或缺少季集标识未能自动识别，手动绑定后将立刻移入对应媒体库。</div>' +
        (items.length === 0
          ? '<div class="card-box" style="margin:24px 0;text-align:center;padding:28px 16px;">' +
              '<div style="color:var(--good);margin-bottom:8px;">' + ico('check', 34) + '</div>' +
              '<div style="font-size:15px;font-weight:700;">全部文件已完成纠偏</div>' +
              '<button class="mini-action-btn primary" style="margin-top:12px;" data-action="resetMatched">重置演示队列</button>' +
            '</div>'
          : items.map(function (u) {
              return (
                '<div class="card-box" style="margin:0 0 11px;">' +
                  '<div style="display:flex;align-items:flex-start;justify-content:space-between;gap:8px;">' +
                    '<div style="font-size:12.5px;font-weight:700;font-family:var(--font-mono);word-break:break-all;line-height:1.4;">' + esc(u.filename) + '</div>' +
                    '<span class="spec-tag" style="flex-shrink:0;">' + esc(u.size) + '</span>' +
                  '</div>' +
                  '<div style="font-size:11.5px;color:var(--text-muted);margin-top:6px;">' + esc(u.source) + '</div>' +
                  '<div style="font-size:11px;color:var(--warn);margin-top:4px;">原因：' + esc(u.reason) + '</div>' +
                  '<div class="card-actions-bar">' +
                    '<button class="mini-action-btn" data-action="toast" data-msg="已复制原始文件名">' + ico('edit', 13) + '<span>复制片名</span></button>' +
                    '<button class="mini-action-btn primary" data-action="openMatchSheet" data-id="' + u.id + '">' + ico('search', 13) + '<span>搜索匹配剧名</span></button>' +
                  '</div>' +
                '</div>'
              );
            }).join('')) +
      '</div>'
    );
  };

  // 8. collection
  R['collection'] = function () {
    const items = [P.MOVIES[0], P.MOVIES[1], P.MOVIES[3], P.SERIES[0]];
    return (
      '<div style="position:relative;padding-bottom:14px;">' +
        '<div style="position:relative;height:236px;overflow:hidden;padding:48px 14px 14px;display:flex;flex-direction:column;justify-content:space-between;">' +
          '<img src="' + ART.opera + '" style="position:absolute;inset:0;width:100%;height:100%;object-fit:cover;filter:blur(4px) brightness(0.6);">' +
          '<div style="position:absolute;inset:0;background:var(--hero-fade);"></div>' +
          '<div style="position:relative;z-index:5;display:flex;justify-content:space-between;">' +
            '<button class="icon-btn glass" data-action="back">' + ico('back', 18) + '</button>' +
            '<button class="icon-btn glass" data-action="toast" data-msg="已加入收藏片单">' + ico('more', 18) + '</button>' +
          '</div>' +
          '<div style="position:relative;z-index:5;">' +
            '<span class="spec-tag accent">精选合集 · 豆瓣 8.0+</span>' +
            '<div style="font-size:21px;font-weight:800;margin-top:6px;">华语高分口碑佳片单</div>' +
            '<div style="font-size:12px;color:var(--text-secondary);margin-top:3px;">共 4 部作品 · 已看 2 部 · 总时长约 7 小时</div>' +
          '</div>' +
        '</div>' +
        '<div style="padding:0 14px 12px;display:grid;grid-template-columns:1.2fr 1fr 1fr;gap:8px;">' +
          '<button class="btn-primary" style="padding:10px 8px;font-size:12.5px;" data-action="goto" data-page="player">' + ico('play', 15) + '<span>顺序连播</span></button>' +
          '<button class="btn-secondary" style="padding:10px 8px;font-size:12.5px;" data-action="toast" data-msg="已开始随机连播">' + ico('refresh', 14) + '<span>随机播放</span></button>' +
          '<button class="btn-secondary" style="padding:10px 8px;font-size:12.5px;" data-action="toast" data-msg="已将片单加入离线队列">' + ico('download', 14) + '<span>整单缓存</span></button>' +
        '</div>' +
        '<div class="media-list-wrap">' +
          items.map(function (m, idx) {
            const p = m.kind === '电影' ? 'movie-detail' : 'series-detail';
            return (
              '<div class="media-row-card" data-action="openMedia" data-id="' + m.id + '" data-page="' + p + '">' +
                '<div class="media-row-thumb"><img src="' + esc(m.poster) + '"><span class="poster-badge-tl">0' + (idx + 1) + '</span></div>' +
                '<div class="media-row-info">' +
                  '<div class="media-row-title">' + esc(m.title) + '</div>' +
                  '<div class="media-row-sub">' + esc(m.year) + ' · 豆瓣 ' + esc(m.douban) + ' · ' + esc(m.source) + '</div>' +
                  '<div class="media-row-desc">' + esc(m.summary) + '</div>' +
                '</div>' +
              '</div>'
            );
          }).join('') +
        '</div>' +
      '</div>'
    );
  };

  // 9. library-manage
  R['library-manage'] = function (state) {
    const libs = [
      { key: 'lib_movie', name: '电影', sub: '本地 / 夸克 / NAS · 148 部', group: 'local' },
      { key: 'lib_tv', name: '电视剧', sub: '夸克 / 阿里云盘 · 64 部', group: 'local' },
      { key: 'lib_anime', name: '动漫番剧', sub: 'Bangumi + TMDB 刮削 · 92 部', group: 'local' },
      { key: 'lib_var', name: '综艺与纪录片', sub: '115 网盘 · 38 部', group: 'local' },
      { key: 'lib_emby', name: '家庭影音 · 4K 原盘', sub: '来自 Emby 服务器', group: 'ext' }
    ];
    return (
      renderSubHeader('媒体库显示与排序', '<button class="tool-pill active" data-action="back">完成</button>') +
      '<div style="padding:12px 0 24px;">' +
        '<div class="m3-group-title">本机与网盘自动分类库</div>' +
        '<div class="m3-group">' +
          libs.filter(function (l) { return l.group === 'local'; }).map(function (l) {
            const on = state.libVis[l.key] !== false;
            return (
              '<div class="m3-tile">' +
                '<div class="m3-tile-ico">' + ico('folder', 17) + '</div>' +
                '<div class="m3-tile-body"><div class="m3-tile-title">' + l.name + '</div><div class="m3-tile-sub">' + l.sub + '</div></div>' +
                renderSwitch(on, 'toggleLibVis', l.key) +
              '</div>'
            );
          }).join('') +
        '</div>' +
        '<div class="m3-group-title">外部服务器媒体库</div>' +
        '<div class="m3-group">' +
          libs.filter(function (l) { return l.group === 'ext'; }).map(function (l) {
            const on = state.libVis[l.key] !== false;
            return (
              '<div class="m3-tile">' +
                '<div class="m3-tile-ico"><img src="' + BRAND.emby + '" style="width:18px;height:18px;"></div>' +
                '<div class="m3-tile-body"><div class="m3-tile-title">' + l.name + '</div><div class="m3-tile-sub">' + l.sub + '</div></div>' +
                renderSwitch(on, 'toggleLibVis', l.key) +
              '</div>'
            );
          }).join('') +
        '</div>' +
      '</div>'
    );
  };

  // 10. movie-detail
  R['movie-detail'] = function (state) {
    const m = P.MOVIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.MOVIES[0];
    const ver = (m.versions && m.versions[state.selectedVersionIdx]) || (m.versions && m.versions[0]) || { name: m.source + ' · ' + m.spec, detail: m.codec };
    return (
      '<div class="detail-hero">' +
        '<img class="detail-hero-bg" src="' + esc(m.backdrop) + '" alt="">' +
        '<div class="detail-hero-fade"></div>' +
        '<div class="detail-top-actions">' +
          '<button class="icon-btn glass" data-action="back">' + ico('back', 18) + '</button>' +
          '<div style="display:flex;gap:8px;">' +
            '<button class="icon-btn glass" title="推送至电视播放" data-action="goto" data-page="remote">' + ico('cast', 17) + '</button>' +
            '<button class="icon-btn glass" title="更多操作" data-action="openSheet" data-sheet="mediaActions">' + ico('more', 17) + '</button>' +
          '</div>' +
        '</div>' +
        '<div class="detail-hero-content">' +
          '<div class="detail-mini-poster"><img src="' + esc(m.poster) + '" alt=""></div>' +
          '<div class="detail-title-col">' +
            '<div class="detail-title">' + esc(m.title) + '</div>' +
            '<div class="detail-meta-line">' + esc(m.year) + ' · ' + esc(m.region) + ' · ' + esc(m.duration) + ' · ' + esc(m.genre) + '</div>' +
            '<div class="detail-rating-row">' +
              '<span class="score-pill tmdb">TMDB ' + esc(m.tmdb) + '</span>' +
              '<span class="score-pill douban">豆瓣 ' + esc(m.douban) + '</span>' +
              '<button class="score-pill" data-action="toast" data-msg="已评分 9.0 分">' + ico('star', 12) + '<span>打分</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="detail-body">' +
        '<button class="play-cta-primary" data-action="goto" data-page="player">' +
          ico('play', 18) +
          '<span>' + (m.resumeText ? '继续播放 · ' + esc(m.resumeText) : '立即播放') + '</span>' +
        '</button>' +
        '<div class="action-quad">' +
          '<button class="action-quad-btn" data-action="toast" data-msg="已添加到离线下载队列">' + ico('download', 17) + '<span>下载</span></button>' +
          '<button class="action-quad-btn' + (state.movieWatched ? ' done' : '') + '" data-action="toggle" data-key="movieWatched">' + ico('check', 17) + '<span>' + (state.movieWatched ? '已观看' : '标记已看') + '</span></button>' +
          '<button class="action-quad-btn" data-action="toast" data-msg="已加入「周末片单」">' + ico('plus', 17) + '<span>加片单</span></button>' +
          '<button class="action-quad-btn" data-action="openSheet" data-sheet="mediaActions">' + ico('more', 17) + '<span>更多</span></button>' +
        '</div>' +
        '<div class="version-bar" data-action="openSheet" data-sheet="versions">' +
          '<div style="min-width:0;">' +
            '<div style="font-size:12.5px;font-weight:700;display:flex;align-items:center;gap:6px;">' + ico('cloud', 14) + '<span style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + esc(ver.name) + '</span></div>' +
            '<div class="version-badges">' +
              '<span class="spec-tag accent">4K 杜比视界</span>' +
              '<span class="spec-tag">HEVC</span>' +
              '<span class="spec-tag">AAC 5.1</span>' +
              '<span class="spec-tag">' + (m.versions ? m.versions.length : 1) + ' 个片源可切换</span>' +
            '</div>' +
          '</div>' +
          ico('chevron', 16) +
        '</div>' +
        '<div style="margin-top:14px;">' +
          '<div style="font-size:14px;font-weight:700;margin-bottom:6px;display:flex;justify-content:space-between;align-items:center;">' +
            '<span>剧情简介</span>' +
            '<button style="font-size:11.5px;color:var(--accent);" data-action="openSheet" data-sheet="fileInfo">查看技术信息 ›</button>' +
          '</div>' +
          '<div style="font-size:13px;line-height:1.62;color:var(--text-secondary);">' + esc(m.summary) + '</div>' +
        '</div>' +
        '<div style="margin-top:16px;">' +
          '<div style="font-size:14px;font-weight:700;margin-bottom:8px;">演职员</div>' +
          '<div class="cast-rail">' +
            (m.cast && m.cast.length ? m.cast : [{ name: '林野', role: '主演' }, { name: '周岑', role: '导演' }]).map(function (c) {
              return (
                '<div class="cast-item" data-action="goto" data-page="actor-detail">' +
                  '<div class="cast-avatar">' + esc(c.name.slice(0, 1)) + '</div>' +
                  '<div style="font-size:11.5px;font-weight:600;">' + esc(c.name) + '</div>' +
                  '<div style="font-size:10px;color:var(--text-muted);">' + esc(c.role) + '</div>' +
                '</div>'
              );
            }).join('') +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 11. series-detail
  R['series-detail'] = function (state) {
    const s = P.SERIES[0];
    const eps = s.episodes || [];
    const epHtml = state.epViewMode === 'grid'
      ? '<div class="ep-num-grid">' + eps.map(function (ep) {
          const isCur = ep.num === state.currentEpNum;
          const cls = 'ep-cell' + (ep.watched ? ' watched' : '') + (isCur ? ' current' : '');
          return (
            '<button class="' + cls + '" data-action="pickEpisode" data-ep="' + ep.num + '">' +
              '<span>' + ep.num + '</span>' +
              (ep.isNew ? '<span class="ep-cell-tag">新</span>' : '') +
              (ep.progress > 0 && ep.progress < 100 ? '<span class="ep-cell-bar" style="width:' + ep.progress + '%"></span>' : '') +
            '</button>'
          );
        }).join('') + '</div>'
      : '<div>' + eps.slice(0, 6).map(function (ep) {
          const isCur = ep.num === state.currentEpNum;
          const hideSpoiler = state.hideSpoilers && !ep.watched && !isCur;
          return (
            '<div class="ep-list-item' + (isCur ? ' current' : '') + '" data-action="pickEpisode" data-ep="' + ep.num + '">' +
              '<div class="ep-thumb' + (hideSpoiler ? ' spoiler' : '') + '">' +
                '<img src="' + esc(s.backdrop) + '" alt="">' +
                (ep.progress > 0 ? '<div class="poster-prog"><i style="width:' + ep.progress + '%"></i></div>' : '') +
              '</div>' +
              '<div style="flex:1;min-width:0;">' +
                '<div style="font-size:13px;font-weight:700;">' + ep.num + '. ' + esc(ep.title) + (isCur ? ' <span class="spec-tag accent">看到这里</span>' : '') + '</div>' +
                '<div style="font-size:11px;color:var(--text-muted);margin-top:2px;">' + esc(ep.duration) + '</div>' +
                '<div style="font-size:11.5px;color:var(--text-secondary);margin-top:4px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + (hideSpoiler ? '防剧透已隐藏，点击播放解锁' : esc(ep.desc)) + '</div>' +
              '</div>' +
            '</div>'
          );
        }).join('') + '</div>';

    return (
      '<div class="detail-hero">' +
        '<img class="detail-hero-bg" src="' + esc(s.backdrop) + '" alt="">' +
        '<div class="detail-hero-fade"></div>' +
        '<div class="detail-top-actions">' +
          '<button class="icon-btn glass" data-action="back">' + ico('back', 18) + '</button>' +
          '<div style="display:flex;gap:8px;">' +
            '<button class="icon-btn glass" data-action="goto" data-page="remote">' + ico('cast', 17) + '</button>' +
            '<button class="icon-btn glass" data-action="openSheet" data-sheet="mediaActions">' + ico('more', 17) + '</button>' +
          '</div>' +
        '</div>' +
        '<div class="detail-hero-content">' +
          '<div class="detail-mini-poster"><img src="' + esc(s.poster) + '" alt=""></div>' +
          '<div class="detail-title-col">' +
            '<div class="detail-title">' + esc(s.title) + '</div>' +
            '<div class="detail-meta-line">' + s.year + ' · 更新至 ' + s.updatedEpisodes + ' 集（共 ' + s.totalEpisodes + ' 集）· ' + esc(s.genre) + '</div>' +
            '<div class="detail-rating-row">' +
              '<span class="score-pill tmdb">TMDB ' + s.tmdb + '</span>' +
              '<span class="score-pill douban">豆瓣 ' + s.douban + '</span>' +
              '<span class="spec-tag accent">' + esc(s.source) + '</span>' +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>' +
      '<div class="detail-body">' +
        '<button class="play-cta-primary" data-action="goto" data-page="player">' +
          ico('play', 18) +
          '<span>继续观看 第 ' + state.currentEpNum + ' 集 · 14:22</span>' +
        '</button>' +
        '<div class="action-quad">' +
          '<button class="action-quad-btn" data-action="toast" data-msg="可批量勾选剧集离线缓存">' + ico('download', 17) + '<span>缓存选集</span></button>' +
          '<button class="action-quad-btn" data-action="openSheet" data-sheet="skipIntro">' + ico('forward', 17) + '<span>跳过片头</span></button>' +
          '<button class="action-quad-btn' + (state.hideSpoilers ? ' done' : '') + '" data-action="toggle" data-key="hideSpoilers">' + ico('eyeOff', 17) + '<span>防剧透</span></button>' +
          '<button class="action-quad-btn" data-action="openSheet" data-sheet="versions">' + ico('cloud', 17) + '<span>4K 片源</span></button>' +
        '</div>' +
        '<div class="ep-toolbar">' +
          '<div style="display:flex;gap:6px;">' +
            s.seasons.map(function (se) {
              return '<button class="chip' + (state.currentSeason === se.id ? ' active' : '') + '" style="padding:5px 11px;font-size:12px;" data-action="setState" data-key="currentSeason" data-val="' + se.id + '">' + esc(se.name) + ' (' + se.count + ')</button>';
            }).join('') +
          '</div>' +
          '<div class="seg-mini">' +
            '<button class="' + (state.epViewMode === 'grid' ? 'active' : '') + '" data-action="setState" data-key="epViewMode" data-val="grid">数字格</button>' +
            '<button class="' + (state.epViewMode === 'list' ? 'active' : '') + '" data-action="setState" data-key="epViewMode" data-val="list">图文</button>' +
          '</div>' +
        '</div>' +
        epHtml +
        '<div style="margin-top:16px;font-size:12.5px;color:var(--text-secondary);line-height:1.55;">' + esc(s.summary) + '</div>' +
      '</div>'
    );
  };

  // 12. actor-detail
  R['actor-detail'] = function (state) {
    const works = [P.MOVIES[0], P.MOVIES[1], P.SERIES[0], P.MOVIES[2]].filter(function (w) {
      if (state.actorFilter === '电影') return w.kind === '电影';
      if (state.actorFilter === '电视剧') return w.kind !== '电影';
      return true;
    });
    return (
      renderSubHeader('林野 · 演职员主页', '') +
      '<div style="padding:14px;">' +
        '<div class="card-box" style="margin:0 0 14px;display:flex;gap:14px;align-items:center;">' +
          '<div class="cast-avatar" style="width:68px;height:68px;font-size:24px;margin:0;">林</div>' +
          '<div style="flex:1;min-width:0;">' +
            '<div style="font-size:19px;font-weight:800;">林野</div>' +
            '<div style="font-size:12px;color:var(--accent);font-weight:600;margin-top:2px;">库内共 4 部作品</div>' +
            '<div style="display:flex;flex-wrap:wrap;gap:5px;margin-top:7px;">' +
              '<span class="spec-tag">1987-03-09 (39岁)</span>' +
              '<span class="spec-tag">浙江杭州</span>' +
            '</div>' +
          '</div>' +
        '</div>' +
        '<div style="font-size:12.5px;color:var(--text-secondary);line-height:1.6;margin-bottom:14px;">舞台演员出身，长期参与华语现实题材剧情片及年代剧拍摄，擅长克制细腻的内心戏表达。</div>' +
        '<div style="display:flex;gap:8px;margin-bottom:12px;">' +
          ['全部', '电影', '电视剧'].map(function (f) {
            return '<button class="chip' + (state.actorFilter === f ? ' active' : '') + '" data-action="setState" data-key="actorFilter" data-val="' + f + '">' + f + '</button>';
          }).join('') +
        '</div>' +
      '</div>' +
      '<div class="poster-grid-3">' +
        works.map(function (w) { return renderPosterCard(w, { showSource: true }); }).join('') +
      '</div>'
    );
  };

  // 13. music-now
  R['music-now'] = function (state) {
    return (
      '<div style="position:relative;min-height:100%;display:flex;flex-direction:column;justify-content:space-between;padding:12px 18px 26px;overflow:hidden;">' +
        '<img src="' + ART.train + '" style="position:absolute;inset:0;width:100%;height:100%;object-fit:cover;opacity:0.22;filter:blur(26px) scale(1.2);pointer-events:none;">' +
        '<div style="position:relative;z-index:2;display:flex;align-items:center;justify-content:space-between;padding-top:34px;">' +
          '<button class="icon-btn glass" data-action="back">' + ico('chevronDown', 18) + '</button>' +
          '<span style="font-size:12.5px;font-weight:700;">正在播放原声带</span>' +
          '<button class="icon-btn glass" data-action="toast" data-msg="已加入我的音乐收藏">' + ico('more', 18) + '</button>' +
        '</div>' +
        '<div style="position:relative;z-index:2;text-align:center;margin:18px 0;" data-action="toggle" data-key="musicLyrics">' +
          (state.musicLyrics
            ? '<div style="height:268px;display:flex;flex-direction:column;justify-content:center;gap:14px;cursor:pointer;">' +
                '<div style="font-size:14px;color:var(--text-muted);">穿过江南三月的小雨</div>' +
                '<div style="font-size:18px;font-weight:800;color:var(--accent);">绿皮车厢停靠在旧日站台</div>' +
                '<div style="font-size:14px;color:var(--text-muted);">汽笛吹散了晨雾里的告别</div>' +
                '<div style="font-size:13px;color:var(--text-muted);">点击返回专辑封面</div>' +
              '</div>'
            : '<div style="cursor:pointer;">' +
                '<img src="' + ART.train + '" style="width:246px;height:246px;border-radius:22px;object-fit:cover;box-shadow:0 24px 50px rgba(0,0,0,0.55);border:1px solid rgba(255,255,255,0.16);">' +
                '<div style="font-size:11px;color:var(--text-muted);margin-top:8px;">点击封面查看滚动歌词</div>' +
              '</div>') +
        '</div>' +
        '<div style="position:relative;z-index:2;">' +
          '<div style="display:flex;align-items:center;justify-content:space-between;">' +
            '<div><div style="font-size:19px;font-weight:800;">春日列车 · 主题配乐</div><div style="font-size:12.5px;color:var(--text-secondary);margin-top:2px;">江南铁路原声带 OST</div></div>' +
            '<span class="spec-tag accent">FLAC 24bit</span>' +
          '</div>' +
          '<div style="margin:16px 0 6px;height:4px;border-radius:999px;background:var(--pill-track);overflow:hidden;"><div style="width:48%;height:100%;background:var(--accent);"></div></div>' +
          '<div style="display:flex;justify-content:space-between;font-size:11px;color:var(--text-muted);"><span>01:48</span><span>03:42</span></div>' +
          '<div style="display:flex;align-items:center;justify-content:space-around;margin-top:16px;">' +
            '<button class="icon-btn" data-action="toast" data-msg="切换列表循环">' + ico('refresh', 18) + '</button>' +
            '<button class="icon-btn" style="width:44px;height:44px;" data-action="toast" data-msg="上一首">' + ico('prev', 20) + '</button>' +
            '<button style="width:60px;height:60px;border-radius:50%;background:var(--accent);color:var(--on-accent);display:inline-flex;align-items:center;justify-content:center;" data-action="toggle" data-key="musicPaused">' + ico(state.musicPaused ? 'play' : 'pause', 26) + '</button>' +
            '<button class="icon-btn" style="width:44px;height:44px;" data-action="toast" data-msg="下一首">' + ico('next', 20) + '</button>' +
            '<button class="icon-btn" data-action="toast" data-msg="共 14 首在播队列">' + ico('list', 18) + '</button>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 14. player (Landscape 852x393 + 6 Right Glass Drawers)
  function renderPlayerDrawer(state) {
    const d = state.playerDrawer;
    if (!d) return '';
    let title = '';
    let body = '';

    if (d === 'episodes') {
      title = '选集队列 (春日列车 · 第一季)';
      body = '<div class="ep-num-grid" style="grid-template-columns:repeat(4,1fr);">' +
        P.SERIES[0].episodes.map(function (ep) {
          const cur = ep.num === state.currentEpNum;
          return '<button class="ep-cell' + (cur ? ' current' : '') + '" style="background:rgba(255,255,255,0.08);color:' + (cur ? 'var(--accent)' : '#fff') + ';" data-action="pickEpisodeInPlayer" data-ep="' + ep.num + '">' + ep.num + '</button>';
        }).join('') +
      '</div>';
    } else if (d === 'speed') {
      title = '播放倍速';
      body = '<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;">' +
        ['0.75x', '1.0x', '1.25x', '1.5x', '2.0x', '3.0x'].map(function (sp) {
          const active = state.playerSpeed === sp;
          return '<button class="mini-action-btn' + (active ? ' primary' : '') + '" style="padding:12px 6px;" data-action="setState" data-key="playerSpeed" data-val="' + sp + '">' + sp + '</button>';
        }).join('') +
      '</div><div style="font-size:11.5px;color:#a9b2c2;margin-top:12px;">提示：播放界面长按屏幕右侧可直接触发 2.0x 临时倍速快进。</div>';
    } else if (d === 'quality') {
      title = '版本与片源切换';
      body = P.MOVIES[0].versions.map(function (v, idx) {
        const active = state.selectedVersionIdx === idx;
        return (
          '<div style="padding:10px;border-radius:12px;margin-bottom:8px;cursor:pointer;border:1px solid ' + (active ? 'var(--accent)' : 'rgba(255,255,255,0.12)') + ';background:' + (active ? 'rgba(255,126,87,0.14)' : 'rgba(255,255,255,0.05)') + ';" data-action="setState" data-key="selectedVersionIdx" data-val="' + idx + '">' +
            '<div style="font-size:12.5px;font-weight:700;display:flex;justify-content:space-between;"><span>' + esc(v.name) + '</span>' + (active ? '<span style="color:var(--accent);">当前</span>' : '') + '</div>' +
            '<div style="font-size:11px;color:#a9b2c2;margin-top:3px;">' + esc(v.detail) + '</div>' +
          '</div>'
        );
      }).join('');
    } else if (d === 'tracks') {
      title = '音轨与字幕';
      body =
        '<div style="font-size:11px;color:#9aa3b2;margin-bottom:5px;">音频轨道</div>' +
        ['中文国语 · AAC 5.1 (默认)', '原声导评 · DTS 5.1'].map(function (t, i) {
          const on = state.playerAudio === i;
          return '<button class="mini-action-btn' + (on ? ' primary' : '') + '" style="width:100%;justify-content:space-between;margin-bottom:5px;padding:7px 10px;" data-action="setState" data-key="playerAudio" data-val="' + i + '"><span>' + t + '</span>' + (on ? ico('check', 14) : '') + '</button>';
        }).join('') +
        '<div style="font-size:11px;color:#9aa3b2;margin:8px 0 5px;">字幕轨道</div>' +
        ['简体中文 · ASS 特效字幕', '中英双语 · SRT', '关闭字幕'].map(function (t, i) {
          const on = state.playerSub === i;
          return '<button class="mini-action-btn' + (on ? ' primary' : '') + '" style="width:100%;justify-content:space-between;margin-bottom:5px;padding:7px 10px;" data-action="setState" data-key="playerSub" data-val="' + i + '"><span>' + t + '</span>' + (on ? ico('check', 14) : '') + '</button>';
        }).join('') +
        '<button class="btn-secondary" style="margin-top:6px;padding:8px 12px;font-size:12px;background:rgba(255,255,255,0.08);color:#fff;border-color:rgba(255,255,255,0.16);" data-action="toast" data-msg="已调用射手/SubHD 在线匹配 6 条字幕">' + ico('search', 14) + '<span>在线搜索匹配字幕</span></button>';
    } else if (d === 'danmaku') {
      title = '弹幕显示与过滤';
      body =
        '<div style="display:flex;justify-content:space-between;align-items:center;padding:8px 0;"><span>开启弹幕</span>' + renderSwitch(state.danmakuOn, 'toggle', 'danmakuOn') + '</div>' +
        '<div style="display:flex;justify-content:space-between;align-items:center;padding:8px 0;"><span>自动匹配弹幕池</span>' + renderSwitch(true, 'toast', '已绑定弹弹play 第 3 集弹幕池 (1,420 条)') + '</div>' +
        '<div style="margin-top:8px;font-size:12px;color:#a9b2c2;">显示区域</div>' +
        '<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:6px;margin-top:6px;">' +
          ['1/4 屏', '半屏', '全屏'].map(function (z, i) {
            return '<button class="mini-action-btn' + (i === 1 ? ' primary' : '') + '" data-action="toast" data-msg="弹幕显示区域：' + z + '">' + z + '</button>';
          }).join('') +
        '</div>' +
        '<div style="margin-top:12px;font-size:12px;color:#a9b2c2;">屏蔽类型</div>' +
        '<div style="display:flex;flex-wrap:wrap;gap:6px;margin-top:6px;">' +
          '<span class="chip active" style="font-size:11px;padding:4px 9px;">屏蔽顶部</span>' +
          '<span class="chip" style="font-size:11px;padding:4px 9px;color:#fff;">屏蔽彩色</span>' +
          '<span class="chip" style="font-size:11px;padding:4px 9px;color:#fff;">关键词过滤 (3)</span>' +
        '</div>';
    } else if (d === 'more') {
      title = '更多播放设置';
      body =
        '<div style="font-size:11.5px;color:#9aa3b2;margin-bottom:6px;">画面比例 / 缩放</div>' +
        '<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:6px;margin-bottom:12px;">' +
          ['适应屏幕', '铺满裁剪', '拉伸 16:9'].map(function (z) {
            return '<button class="mini-action-btn' + (state.playerZoom === z ? ' primary' : '') + '" data-action="setState" data-key="playerZoom" data-val="' + z + '">' + z + '</button>';
          }).join('') +
        '</div>' +
        '<button class="m3-tile" style="padding:10px 4px;border-color:rgba(255,255,255,0.1);color:#fff;" data-action="toast" data-msg="已设定播完本集自动停止"><div class="m3-tile-body"><div class="m3-tile-title" style="color:#fff;">定时关闭</div><div class="m3-tile-sub">播完本集 / 30分钟</div></div>' + ico('chevron', 15) + '</button>' +
        '<button class="m3-tile" style="padding:10px 4px;border-color:rgba(255,255,255,0.1);color:#fff;" data-action="toast" data-msg="音频偏移 +0 ms"><div class="m3-tile-body"><div class="m3-tile-title" style="color:#fff;">音画同步微调</div><div class="m3-tile-sub">当前 +0 毫秒</div></div>' + ico('chevron', 15) + '</button>' +
        '<button class="m3-tile" style="padding:10px 4px;border-color:rgba(255,255,255,0.1);color:#fff;" data-action="toast" data-msg="片头 01:30 · 片尾 02:10 已保存"><div class="m3-tile-body"><div class="m3-tile-title" style="color:#fff;">跳过片头片尾</div><div class="m3-tile-sub">片头 01:30 · 自动跳过</div></div>' + ico('chevron', 15) + '</button>';
    }

    return (
      '<div class="player-side-drawer">' +
        '<div style="padding:10px 14px;border-bottom:1px solid rgba(255,255,255,0.12);display:flex;align-items:center;justify-content:space-between;">' +
          '<span style="font-size:13px;font-weight:700;">' + title + '</span>' +
          '<button class="icon-btn glass" style="width:26px;height:26px;" data-action="setState" data-key="playerDrawer" data-val="">' + ico('close', 14) + '</button>' +
        '</div>' +
        '<div style="padding:10px 12px;overflow-y:auto;flex:1;">' + body + '</div>' +
      '</div>'
    );
  }

  R['player'] = function (state) {
    const dmHtml = state.danmakuOn
      ? '<div class="danmaku-layer">' +
          '<div class="dm-line" style="top:14px;animation-delay:-1s;">这个山雾空镜太绝了，杜比视界色彩舒服</div>' +
          '<div class="dm-line" style="top:44px;animation-delay:-4.5s;color:#ffd27d;">前面高能预警！！老邮差要出场了</div>' +
          '<div class="dm-line" style="top:78px;animation-delay:-7.2s;">夸克 4K 秒开丝滑无卡顿</div>' +
        '</div>'
      : '';

    const gestureHtml = state.playerGesture
      ? '<div class="player-gesture-badge">' + ico(state.playerGesture === '2x' ? 'forward' : 'sun', 15) + '<span>' + (state.playerGesture === '2x' ? '2.0x 倍速快进中' : '屏幕亮度 78%') + '</span></div>'
      : '';

    return (
      '<div class="player-stage">' +
        '<img class="player-video-bg" src="' + ART.mountains + '" alt="">' +
        dmHtml +
        '<div class="player-scrim-top"></div>' +
        '<div class="player-scrim-bot"></div>' +
        gestureHtml +
        '<div class="player-hud-top">' +
          '<div style="display:flex;align-items:center;gap:10px;min-width:0;">' +
            '<button class="icon-btn glass" data-action="back">' + ico('back', 18) + '</button>' +
            '<div style="min-width:0;">' +
              '<div style="font-size:14.5px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">山野来信 · 4K 杜比视界</div>' +
              '<div style="font-size:11px;color:rgba(255,255,255,0.72);">夸克网盘直连 · 硬解 HEVC · 18.4 Mbps</div>' +
            '</div>' +
          '</div>' +
          '<div style="display:flex;align-items:center;gap:6px;flex-shrink:0;">' +
            '<button class="player-text-btn" data-action="toggleGesture" data-val="2x">长按 2x 演示</button>' +
            '<button class="player-text-btn" data-action="toggleGesture" data-val="bright">亮度手势</button>' +
            '<button class="icon-btn glass" style="width:32px;height:32px;" title="投屏到电视" data-action="goto" data-page="remote">' + ico('cast', 16) + '</button>' +
            '<button class="icon-btn glass" style="width:32px;height:32px;" title="屏幕锁" data-action="toast" data-msg="已锁定屏幕防误触">' + ico('lock', 15) + '</button>' +
          '</div>' +
        '</div>' +
        '<button class="player-skip-pill" data-action="toast" data-msg="已跳过片头至 01:30">' + ico('forward', 14) + '<span>跳过片头 01:30</span></button>' +
        '<div class="player-hud-bot">' +
          '<div class="player-timeline">' +
            '<span style="font-size:11.5px;font-family:var(--font-mono);">37:18</span>' +
            '<div class="player-track"><div class="player-track-fill"></div></div>' +
            '<span style="font-size:11.5px;font-family:var(--font-mono);color:rgba(255,255,255,0.8);">01:30:00</span>' +
          '</div>' +
          '<div class="player-controls-row">' +
            '<div style="display:flex;align-items:center;gap:7px;">' +
              '<button class="icon-btn glass" data-action="toggle" data-key="playerPaused">' + ico(state.playerPaused ? 'play' : 'pause', 18) + '</button>' +
              '<button class="icon-btn glass" title="下一集" data-action="toast" data-msg="已切换下一集">' + ico('next', 17) + '</button>' +
              '<div style="display:inline-flex;align-items:center;background:rgba(255,255,255,0.12);border-radius:999px;padding:2px;">' +
                '<button class="player-text-btn' + (state.danmakuOn ? ' active' : '') + '" style="padding:4px 9px;" data-action="toggle" data-key="danmakuOn">' + ico('danmaku', 14) + '<span>' + (state.danmakuOn ? '弹幕开' : '弹幕关') + '</span></button>' +
                '<button class="player-text-btn" style="background:transparent;padding:4px 7px;" data-action="openPlayerDrawer" data-drawer="danmaku">' + ico('tune', 14) + '</button>' +
              '</div>' +
            '</div>' +
            '<div style="display:flex;align-items:center;gap:6px;flex-wrap:nowrap;">' +
              '<button class="player-text-btn' + (state.playerDrawer === 'episodes' ? ' active' : '') + '" data-action="openPlayerDrawer" data-drawer="episodes">选集</button>' +
              '<button class="player-text-btn' + (state.playerDrawer === 'speed' ? ' active' : '') + '" data-action="openPlayerDrawer" data-drawer="speed">' + esc(state.playerSpeed) + '</button>' +
              '<button class="player-text-btn' + (state.playerDrawer === 'quality' ? ' active' : '') + '" data-action="openPlayerDrawer" data-drawer="quality">4K原画</button>' +
              '<button class="player-text-btn' + (state.playerDrawer === 'tracks' ? ' active' : '') + '" data-action="openPlayerDrawer" data-drawer="tracks">音轨/字幕</button>' +
              '<button class="player-text-btn' + (state.playerDrawer === 'more' ? ' active' : '') + '" data-action="openPlayerDrawer" data-drawer="more">更多</button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        renderPlayerDrawer(state) +
      '</div>'
    );
  };

  // 15. live-player
  R['live-player'] = function (state) {
    const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];
    const lineName = ch.lines[state.activeLineIdx] || ch.lines[0];
    const drawerHtml = state.liveDrawerOpen
      ? '<div class="player-left-drawer">' +
          '<div style="padding:12px 14px;border-bottom:1px solid rgba(255,255,255,0.12);display:flex;align-items:center;justify-content:space-between;">' +
            '<span style="font-size:13.5px;font-weight:700;">快速换台</span>' +
            '<button class="icon-btn glass" style="width:28px;height:28px;" data-action="toggle" data-key="liveDrawerOpen">' + ico('close', 14) + '</button>' +
          '</div>' +
          '<div style="padding:8px 10px;overflow-y:auto;flex:1;">' +
            P.IPTV_CHANNELS.map(function (item) {
              const cur = item.id === ch.id;
              return (
                '<div style="padding:9px 10px;border-radius:11px;margin-bottom:5px;cursor:pointer;background:' + (cur ? 'rgba(255,126,87,0.2)' : 'rgba(255,255,255,0.05)') + ';border:1px solid ' + (cur ? 'var(--accent)' : 'transparent') + ';" data-action="pickLiveChannel" data-id="' + item.id + '">' +
                  '<div style="font-size:12.5px;font-weight:700;">' + esc(item.name) + '</div>' +
                  '<div style="font-size:10.5px;color:#b8c0cf;margin-top:2px;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + esc(item.now) + '</div>' +
                '</div>'
              );
            }).join('') +
          '</div>' +
        '</div>'
      : '';

    return (
      '<div class="player-stage">' +
        '<img class="player-video-bg" src="' + ART.sea + '" alt="">' +
        '<div class="player-scrim-top"></div>' +
        '<div class="player-scrim-bot"></div>' +
        '<div class="player-hud-top">' +
          '<div style="display:flex;align-items:center;gap:10px;">' +
            '<button class="icon-btn glass" data-action="back">' + ico('back', 18) + '</button>' +
            '<div>' +
              '<div style="font-size:14.5px;font-weight:700;display:flex;align-items:center;gap:7px;"><span>' + esc(ch.name) + '</span><span style="font-size:10px;background:#e53935;padding:1px 6px;border-radius:4px;">LIVE</span></div>' +
              '<div style="font-size:11px;color:rgba(255,255,255,0.75);">正在播出：' + esc(ch.now) + '</div>' +
            '</div>' +
          '</div>' +
          '<button class="player-text-btn" data-action="toggleFavChannel" data-id="' + ch.id + '">' + ico(ch.fav ? 'starFill' : 'star', 14) + '<span>' + (ch.fav ? '已收藏' : '收藏') + '</span></button>' +
        '</div>' +
        '<div class="player-hud-bot">' +
          '<div class="player-controls-row">' +
            '<div style="display:flex;align-items:center;gap:8px;">' +
              '<button class="player-text-btn' + (state.liveDrawerOpen ? ' active' : '') + '" data-action="toggle" data-key="liveDrawerOpen">' + ico('list', 14) + '<span>换台列表</span></button>' +
              '<button class="player-text-btn" data-action="cycleLiveLine">' + ico('refresh', 14) + '<span>' + esc(lineName) + '</span></button>' +
            '</div>' +
            '<div style="display:flex;align-items:center;gap:6px;">' +
              '<button class="player-text-btn" data-action="toast" data-msg="下一档：' + esc(ch.next) + '">节目单</button>' +
              '<button class="player-text-btn" data-action="toast" data-msg="画面比例：铺满屏幕">画面</button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        drawerHtml +
      '</div>'
    );
  };

  // Core Sheets
  P.coreSheets = {
    qrConsent: function () {
      return {
        title: '授权设备登录',
        html:
          '<div class="card-box" style="margin:0 0 12px;display:flex;align-items:center;gap:12px;">' +
            '<div class="quick-box-ico" style="width:44px;height:44px;">' + ico('tv', 22) + '</div>' +
            '<div><div style="font-size:15px;font-weight:800;">客厅电视 · Android TV</div><div style="font-size:12px;color:var(--text-muted);margin-top:2px;">请求登录到「家庭影院 · play.ttai.net」</div></div>' +
          '</div>' +
          '<div class="m3-group" style="margin:0 0 14px;">' +
            '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">登录账号</div><div class="m3-tile-sub">小林 · lin</div></div></div>' +
            '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">同步内容</div><div class="m3-tile-sub">片库索引、网盘授权、观看记录</div></div></div>' +
          '</div>' +
          '<button class="btn-primary" style="margin-bottom:8px;" data-action="approveQr">确认授权这台电视登录</button>' +
          '<button class="btn-secondary" data-action="closeSheet">取消</button>'
      };
    },
    browseFilter: function (state) {
      return {
        title: '排序与复合筛选',
        html:
          '<div style="font-size:12px;font-weight:700;color:var(--text-muted);margin-bottom:7px;">排序方式</div>' +
          '<div style="display:flex;flex-wrap:wrap;gap:7px;margin-bottom:14px;">' +
            ['最近添加', '豆瓣评分高到低', '上映年份', '片名拼音'].map(function (s) {
              return '<button class="chip' + (state.sortBy === s ? ' active' : '') + '" data-action="setState" data-key="sortBy" data-val="' + s + '">' + s + '</button>';
            }).join('') +
          '</div>' +
          '<div style="font-size:12px;font-weight:700;color:var(--text-muted);margin-bottom:7px;">观看状态</div>' +
          '<div style="display:flex;flex-wrap:wrap;gap:7px;margin-bottom:14px;">' +
            ['全部', '未看', '在看'].map(function (st) {
              return '<button class="chip' + (state.filterStatus === st ? ' active' : '') + '" data-action="setState" data-key="filterStatus" data-val="' + st + '">' + st + '</button>';
            }).join('') +
          '</div>' +
          '<div style="font-size:12px;font-weight:700;color:var(--text-muted);margin-bottom:7px;">存储片源</div>' +
          '<div style="display:flex;flex-wrap:wrap;gap:7px;margin-bottom:18px;">' +
            ['全部', '夸克', 'NAS', '阿里云盘', '115'].map(function (src) {
              return '<button class="chip' + (state.filterSource === src ? ' active' : '') + '" data-action="setState" data-key="filterSource" data-val="' + src + '">' + src + '</button>';
            }).join('') +
          '</div>' +
          '<button class="btn-primary" data-action="closeSheet">确定并查看结果</button>'
      };
    },
    matchPick: function (state) {
      const targetId = state.matchingItemId || 'u1';
      return {
        title: '搜索匹配影视信息',
        html:
          '<input class="cn-input" value="山野来信" style="margin-bottom:12px;">' +
          '<div style="font-size:11.5px;color:var(--text-muted);margin-bottom:8px;">官方元数据匹配结果（TMDB + 豆瓣）</div>' +
          [P.MOVIES[0], P.SERIES[0], P.MOVIES[2]].map(function (c) {
            return (
              '<div class="media-row-card" style="margin-bottom:8px;" data-action="confirmMatch" data-uid="' + esc(targetId) + '" data-title="' + esc(c.title) + '">' +
                '<div class="media-row-thumb" style="width:52px;height:74px;"><img src="' + esc(c.poster) + '"></div>' +
                '<div class="media-row-info">' +
                  '<div class="media-row-title">' + esc(c.title) + ' <span class="spec-tag">' + c.year + '</span></div>' +
                  '<div class="media-row-sub">豆瓣 ' + c.douban + ' · ' + esc(c.genre) + '</div>' +
                '</div>' +
                '<span class="mini-action-btn primary" style="flex:0 0 auto;align-self:center;">选定</span>' +
              '</div>'
            );
          }).join('')
      };
    },
    versions: function (state) {
      const m = P.MOVIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.MOVIES[0];
      return {
        title: '切换片源与清晰度版本',
        html: (m.versions || P.MOVIES[0].versions).map(function (v, idx) {
          const active = state.selectedVersionIdx === idx;
          return (
            '<div class="card-box" style="margin:0 0 10px;cursor:pointer;border-color:' + (active ? 'var(--accent)' : 'var(--outline)') + ';" data-action="pickVersion" data-idx="' + idx + '">' +
              '<div style="display:flex;justify-content:space-between;align-items:center;">' +
                '<strong style="font-size:13.5px;">' + esc(v.name) + '</strong>' +
                '<span class="spec-tag' + (active ? ' accent' : '') + '">' + esc(v.tag) + '</span>' +
              '</div>' +
              '<div style="font-size:11.5px;color:var(--text-muted);margin-top:4px;">' + esc(v.detail) + '</div>' +
            '</div>'
          );
        }).join('')
      };
    },
    fileInfo: function (state) {
      const m = P.MOVIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.MOVIES[0];
      return {
        title: '文件技术参数',
        html:
          '<div class="m3-group" style="margin:0;">' +
            '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">片源路径</div><div class="m3-tile-sub" style="white-space:normal;">' + esc(m.path) + '</div></div></div>' +
            '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">视频编码</div><div class="m3-tile-sub">' + esc(m.codec) + '</div></div></div>' +
            '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">封装容器与大小</div><div class="m3-tile-sub">MKV · 8.20 GB · 杜比视界 Profile 8.1</div></div></div>' +
          '</div>'
      };
    },
    mediaActions: function () {
      return {
        title: '更多操作',
        html:
          '<div class="m3-group" style="margin:0;">' +
            '<button class="m3-tile" data-action="goto" data-page="player"><div class="m3-tile-ico">' + ico('play', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">从头播放</div></div></button>' +
            '<button class="m3-tile" data-action="openSheet" data-sheet="skipIntro"><div class="m3-tile-ico">' + ico('forward', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">设置跳过片头 / 片尾</div></div></button>' +
            '<button class="m3-tile" data-action="openSheet" data-sheet="fileInfo"><div class="m3-tile-ico">' + ico('info', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">文件技术信息</div></div></button>' +
            '<button class="m3-tile" data-action="toast" data-msg="已调用外部播放器（Infuse / MX Player）"><div class="m3-tile-ico">' + ico('cast', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">使用外部播放器打开</div></div></button>' +
            '<button class="m3-tile" data-action="goto" data-page="unmatched"><div class="m3-tile-ico">' + ico('edit', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">修正匹配 / 编辑元数据</div></div></button>' +
          '</div>'
      };
    },
    skipIntro: function () {
      return {
        title: '跳过片头片尾',
        html:
          '<div style="font-size:12.5px;color:var(--text-secondary);margin-bottom:12px;">针对《春日列车》整部剧集生效，可跨设备云同步。</div>' +
          '<div class="card-box" style="margin:0 0 10px;">' +
            '<div style="display:flex;justify-content:space-between;font-size:13px;font-weight:700;"><span>片头长度</span><span style="color:var(--accent);">01:30</span></div>' +
            '<div style="height:6px;border-radius:999px;background:var(--pill-track);margin-top:10px;"><div style="width:45%;height:100%;border-radius:999px;background:var(--accent);"></div></div>' +
          '</div>' +
          '<div class="card-box" style="margin:0 0 14px;">' +
            '<div style="display:flex;justify-content:space-between;font-size:13px;font-weight:700;"><span>片尾提前切集</span><span style="color:var(--accent);">02:10</span></div>' +
            '<div style="height:6px;border-radius:999px;background:var(--pill-track);margin-top:10px;"><div style="width:62%;height:100%;border-radius:999px;background:var(--accent);"></div></div>' +
          '</div>' +
          '<button class="btn-primary" data-action="closeSheet">保存设置</button>'
      };
    }
  };

  Object.assign(P.screens = P.screens || {}, R);
})();
