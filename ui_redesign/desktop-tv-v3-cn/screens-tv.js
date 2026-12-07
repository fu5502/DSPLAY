/* ==========================================================================
   TTPlay TV UI Redesign (v3 CN) — 12 10-foot客厅大屏 Screens (1280x720)
   ========================================================================== */
(function () {
  const P = window.TTWideProto;
  const ico = P.ico;
  const ART = P.ART;
  const BRAND = P.BRAND;
  const esc = P.helpers.esc;

  function renderTvPosterCard(item, opts) {
    opts = opts || {};
    const isSeries = item.kind && item.kind !== '电影' && item.kind !== '纪录片';
    const gotoPage = isSeries ? 't-series' : 't-movie';
    const focused = opts.focusedId === item.id;
    const action = opts.focusAction || 'openMedia';
    return (
      '<button class="tv-poster-card' + (focused ? ' tv-focused' : '') + '" data-tv-focus="1" data-tv-id="' + esc(item.id) + '" data-action="' + action + '" data-id="' + esc(item.id) + '" data-page="' + gotoPage + '">' +
        '<div class="tv-poster-art">' +
          '<img src="' + esc(item.poster) + '" alt="' + esc(item.title) + '">' +
          (item.spec ? '<span class="poster-badge-tl">' + esc(item.spec.includes('4K') ? '4K' : item.spec) + '</span>' : '') +
          (item.douban ? '<span class="poster-badge-tr">豆 ' + esc(item.douban) + '</span>' : '') +
          (item.progress > 0 ? '<div class="poster-prog"><i style="width:' + item.progress + '%"></i></div>' : '') +
        '</div>' +
        '<div class="tv-poster-title">' + esc(item.title) + '</div>' +
        '<div class="tv-poster-sub">' + esc(item.year) + ' · ' + esc(item.source) + '</div>' +
      '</button>'
    );
  }

  function renderTvShell(state, meta, bodyHtml) {
    const expanded = !!state.tvNavExpanded;
    const navItems = [
      { id: 't-home', icon: 'home', label: '首页' },
      { id: 't-library', icon: 'library', label: '影视库' },
      { id: 't-iptv', icon: 'tv', label: '直播' },
      { id: 't-search', icon: 'search', label: '搜索' },
      { id: 't-mounts', icon: 'cloud', label: '存储源' },
      { id: 't-settings', icon: 'settings', label: '设置' }
    ];
    const activeNav = meta.navId || meta.id;

    return (
      '<div class="tv-shell' + (expanded ? ' expanded' : '') + '">' +
        '<aside class="tv-rail">' +
          '<button class="tv-rail-brand" data-tv-focus="1" data-action="toggle" data-key="tvNavExpanded" title="展开/收起侧栏">' +
            '<img src="' + BRAND.ttplay + '" alt="TTPlay">' +
            '<span class="tv-rail-lbl">TTPlay TV</span>' +
          '</button>' +
          '<nav class="tv-rail-nav">' +
            navItems.map(function (n) {
              const on = activeNav === n.id;
              return (
                '<button class="tv-rail-item' + (on ? ' active' : '') + '" data-tv-focus="1" data-action="goto" data-page="' + n.id + '">' +
                  ico(n.icon, 21) +
                  '<span class="tv-rail-lbl">' + n.label + '</span>' +
                '</button>'
              );
            }).join('') +
          '</nav>' +
          '<button class="tv-rail-item" data-tv-focus="1" data-action="goto" data-page="t-auth-qr" title="扫码账号">' +
            '<span class="tv-avatar-dot"><img src="' + BRAND.defaultAvatar + '" alt="默认头像"></span>' +
            '<span class="tv-rail-lbl">' + (state.loggedIn ? '小林 (lin)' : '未登录') + '</span>' +
          '</button>' +
        '</aside>' +
        '<div class="tv-stage">' +
          '<div class="tv-top-hud">' +
            '<div class="tv-top-left">' +
              '<span class="tv-page-pill">' + esc(meta.shortTitle) + '</span>' +
              '<span class="sync-pill"><i class="dot-good"></i><span>' + (state.loggedIn ? '云端同步就绪' : '本机媒体库') + '</span></span>' +
            '</div>' +
            '<div class="tv-top-right">' +
              '<button class="tv-top-chip" data-tv-focus="1" data-action="toggle" data-key="tvNavExpanded">' + (expanded ? '收起菜单' : '展开菜单') + '</button>' +
              '<span class="tv-clock">20:26</span>' +
            '</div>' +
          '</div>' +
          '<div class="tv-viewport" id="stage-scroll-body">' + bodyHtml + '</div>' +
          '<div class="tv-remote-bar">' +
            '<span><kbd>↑↓←→</kbd> 移动焦点</span>' +
            '<span><kbd>OK / Enter</kbd> 确认选择</span>' +
            '<span><kbd>Esc / 返回</kbd> 上一级</span>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  }

  const T = {};

  // 1. t-auth-qr
  T['t-auth-qr'] = function () {
    return (
      '<div class="tv-auth-stage">' +
        '<img class="tv-auth-bg" src="' + ART.mountains + '" alt="">' +
        '<div class="tv-auth-scrim"></div>' +
        '<div class="tv-auth-card">' +
          '<div class="tv-auth-left">' +
            '<div class="tv-auth-logo"><img src="' + BRAND.ttplay + '" alt=""><span>TTPlay 电视端</span></div>' +
            '<h1>用手机扫一扫，登录这台电视</h1>' +
            '<div class="tv-auth-steps">' +
              '<div><span>1</span>打开手机端 TTPlay（无需与电视同一网络也可扫码）</div>' +
              '<div><span>2</span>点击媒体库右上角「扫一扫」图标对准右侧二维码</div>' +
              '<div><span>3</span>手机端确认授权，立即同步夸克/阿里网盘与观看记录</div>' +
            '</div>' +
            '<div class="tv-auth-btns">' +
              '<button class="tv-btn primary tv-focused" data-tv-focus="1" data-action="doLogin">' + ico('scan', 18) + '<span>模拟手机扫码授权</span></button>' +
              '<button class="tv-btn" data-tv-focus="1" data-action="enterLocal">' + ico('library', 18) + '<span>跳过登录 · 直接试用</span></button>' +
            '</div>' +
          '</div>' +
          '<div class="tv-auth-right">' +
            '<div class="tv-qr-box">' +
              '<img src="' + ART.qr + '" alt="电视登录二维码">' +
              '<div class="scan-beam"></div>' +
            '</div>' +
            '<div style="font-size:15px;font-weight:700;margin-top:12px;">二维码有效期 03:54</div>' +
            '<div style="font-size:12.5px;color:var(--text-muted);margin-top:4px;">设备：客厅 Sony Bravia Android TV</div>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 2. t-home
  T['t-home'] = function (state) {
    const pool = [P.MOVIES[0], P.SERIES[0], P.MOVIES[2], P.MOVIES[1], P.MOVIES[3]];
    const focusId = state.tvHomeFocusId || 'm1';
    const hero = pool.find(function (x) { return x.id === focusId; }) || pool[0];
    const isSeries = hero.kind === '电视剧';

    return (
      '<div class="tv-home-wrap">' +
        '<div class="tv-hero">' +
          '<img class="tv-hero-bg" src="' + esc(hero.backdrop) + '" alt="' + esc(hero.title) + '">' +
          '<div class="tv-hero-scrim"></div>' +
          '<div class="tv-hero-info">' +
            '<div class="d-hero-tags">' +
              '<span class="spec-tag accent">' + esc(hero.spec) + '</span>' +
              '<span class="spec-tag">' + esc(hero.source) + '</span>' +
              '<span class="spec-tag">豆瓣 ' + esc(hero.douban) + '</span>' +
              '<span class="spec-tag">' + esc(hero.year) + ' · ' + esc(hero.genre) + '</span>' +
            '</div>' +
            '<h1 class="tv-hero-title">' + esc(hero.title) + '</h1>' +
            '<p class="tv-hero-desc">' + esc(hero.summary) + '</p>' +
            '<div style="display:flex;gap:12px;margin-top:14px;">' +
              '<button class="tv-btn primary" data-tv-focus="1" data-action="goto" data-page="t-player">' + ico('play', 17) + '<span>' + esc(hero.resumeText ? '继续播放 ' + hero.resumeText : '立即播放') + '</span></button>' +
              '<button class="tv-btn" data-tv-focus="1" data-action="openMedia" data-id="' + esc(hero.id) + '" data-page="' + (isSeries ? 't-series' : 't-movie') + '">' + ico('info', 17) + '<span>查看详情</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        '<div class="tv-rail-sec">' +
          '<div class="tv-sec-title"><span>继续观看 · 遥控器选中海报实时切换上方简介</span><span style="font-size:12px;color:var(--accent);">当前焦点：' + esc(hero.title) + '</span></div>' +
          '<div class="tv-poster-row">' +
            pool.map(function (item) {
              return renderTvPosterCard(item, { focusedId: hero.id, focusAction: 'focusTvHomeItem' });
            }).join('') +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 3. t-library
  T['t-library'] = function (state) {
    const cats = ['全部', '电影', '电视剧', '动漫', '类型'];
    const curCat = state.tvLibCat || '全部';
    const list = P.MOVIES.concat(P.SERIES).filter(function (item) {
      if (curCat === '全部' || curCat === '类型') return true;
      return item.kind === curCat;
    });

    return (
      '<div class="tv-pad-body">' +
        '<div class="tv-cat-bar">' +
          '<div style="display:flex;gap:10px;align-items:center;">' +
            cats.map(function (c) {
              const on = curCat === c;
              return '<button class="tv-chip' + (on ? ' active tv-focused' : '') + '" data-tv-focus="1" data-action="setState" data-key="tvLibCat" data-val="' + c + '">' + c + '</button>';
            }).join('') +
          '</div>' +
          '<div style="display:flex;gap:10px;align-items:center;">' +
            '<span style="font-size:13px;color:var(--text-muted);">共 ' + list.length + ' 部影片</span>' +
            '<button class="tv-chip" data-tv-focus="1" data-action="goto" data-page="t-collection">专题合集</button>' +
          '</div>' +
        '</div>' +
        (curCat === '类型'
          ? '<div class="tv-genre-grid">' +
              [
                { name: '科幻与奇幻', cnt: '42 部', bg: '#395d8f' },
                { name: '悬疑与犯罪', cnt: '38 部', bg: '#6b3b5d' },
                { name: '华语口碑剧情', cnt: '56 部', bg: '#8a5832' },
                { name: '自然人文纪录片', cnt: '29 部', bg: '#2b6f5b' }
              ].map(function (g, i) {
                return '<button class="tv-genre-card' + (i === 0 ? ' tv-focused' : '') + '" style="background:linear-gradient(135deg,' + g.bg + ',rgba(15,17,22,0.92));" data-tv-focus="1" data-action="setState" data-key="tvLibCat" data-val="全部"><strong>' + g.name + '</strong><span>' + g.cnt + '</span></button>';
              }).join('') +
            '</div>'
          : '<div class="tv-poster-grid-5">' +
              list.slice(0, 10).map(function (item, idx) {
                return renderTvPosterCard(item, { focusedId: idx === 0 ? item.id : null });
              }).join('') +
            '</div>') +
      '</div>'
    );
  };

  // 4. t-collection
  T['t-collection'] = function () {
    const list = [P.MOVIES[0], P.MOVIES[2], P.MOVIES[3], P.SERIES[0], P.MOVIES[4]];
    return (
      '<div class="tv-pad-body">' +
        '<div class="tv-col-head">' +
          '<img class="tv-col-cover" src="' + ART.opera + '" alt="">' +
          '<div style="flex:1;">' +
            '<span class="spec-tag accent">TV 专题合集</span>' +
            '<h1 style="margin:8px 0 6px;font-size:26px;">华语高分口碑佳片单</h1>' +
            '<p style="margin:0 0 14px;font-size:14px;color:var(--text-secondary);">共 5 部 4K / HDR 精选影片 · 豆瓣均分 8.6 · 已看 2 部</p>' +
            '<div style="display:flex;gap:12px;">' +
              '<button class="tv-btn primary tv-focused" data-tv-focus="1" data-action="goto" data-page="t-player">' + ico('play', 17) + '<span>顺序连播全部</span></button>' +
              '<button class="tv-btn" data-tv-focus="1" data-action="toast" data-msg="已按随机顺序加入电视连播队列">' + ico('sparkle', 17) + '<span>随机播放</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        '<div class="tv-poster-grid-5">' +
          list.map(function (m) { return renderTvPosterCard(m); }).join('') +
        '</div>' +
      '</div>'
    );
  };

  // 5. t-movie
  T['t-movie'] = function (state) {
    const m = P.MOVIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.MOVIES[0];
    const versions = m.versions || P.MOVIES[0].versions;
    const vIdx = state.selectedVersionIdx % versions.length;
    const curVer = versions[vIdx];

    return (
      '<div class="tv-detail-wrap">' +
        '<img class="tv-detail-bg" src="' + esc(m.backdrop) + '" alt="">' +
        '<div class="tv-detail-scrim"></div>' +
        '<div class="tv-detail-content">' +
          '<div class="tv-detail-top">' +
            '<img class="tv-detail-poster" src="' + esc(m.poster) + '" alt="' + esc(m.title) + '">' +
            '<div style="flex:1;min-width:0;">' +
              '<div class="d-hero-tags">' +
                '<span class="spec-tag accent">' + esc(m.spec) + '</span>' +
                '<span class="spec-tag">豆瓣 ' + esc(m.douban) + '</span>' +
                '<span class="spec-tag">' + esc(m.year) + ' · ' + esc(m.duration) + '</span>' +
                '<span class="spec-tag">' + esc(curVer.name) + '</span>' +
              '</div>' +
              '<h1 style="font-size:34px;margin:8px 0 8px;">' + esc(m.title) + '</h1>' +
              '<p style="font-size:14.5px;line-height:1.55;color:var(--text-secondary);max-width:760px;margin:0 0 16px;">' + esc(m.summary) + '</p>' +
              '<div style="display:flex;gap:12px;flex-wrap:wrap;">' +
                '<button class="tv-btn primary tv-focused" data-tv-focus="1" data-action="goto" data-page="t-player">' + ico('play', 18) + '<span>' + (m.progress > 0 ? '继续播放 · ' + esc(m.resumeText) : '立即播放') + '</span></button>' +
                '<button class="tv-btn" data-tv-focus="1" data-action="toggle" data-key="movieWatched">' + ico('check', 17) + '<span>' + (state.movieWatched ? '已标记看完' : '标记已看') + '</span></button>' +
                '<button class="tv-btn" data-tv-focus="1" data-action="cycleTvVersion">' + ico('server', 17) + '<span>切换片源 (' + (vIdx + 1) + '/' + versions.length + ')</span></button>' +
                '<button class="tv-btn" data-tv-focus="1" data-action="toast" data-msg="已支持在详情页查看编码与音轨参数">' + ico('info', 17) + '<span>片源信息</span></button>' +
              '</div>' +
            '</div>' +
          '</div>' +
          '<div class="tv-detail-bottom">' +
            '<div style="font-size:14px;font-weight:700;margin-bottom:10px;color:var(--text-secondary);">演职员与主创</div>' +
            '<div class="tv-cast-row">' +
              (m.cast && m.cast.length ? m.cast : P.MOVIES[0].cast).map(function (c) {
                return '<button class="tv-cast-chip" data-tv-focus="1" data-action="toast" data-msg="' + esc(c.name) + ' · ' + esc(c.role) + '"><span class="tv-cast-dot">' + esc(c.name[0]) + '</span><span><strong>' + esc(c.name) + '</strong><small>' + esc(c.role) + '</small></span></button>';
              }).join('') +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 6. t-series
  T['t-series'] = function (state) {
    const s = P.SERIES[0];
    const season = state.currentSeason || 1;
    const eps = season === 2 ? s.episodes.slice(0, 4) : s.episodes.slice(0, 6);

    return (
      '<div class="tv-detail-wrap">' +
        '<img class="tv-detail-bg" src="' + esc(s.backdrop) + '" alt="">' +
        '<div class="tv-detail-scrim"></div>' +
        '<div class="tv-detail-content">' +
          '<div style="max-width:860px;">' +
            '<div class="d-hero-tags">' +
              '<span class="spec-tag accent">' + esc(s.spec) + '</span>' +
              '<span class="spec-tag">更新至 ' + s.updatedEpisodes + ' 集</span>' +
              '<span class="spec-tag">豆瓣 ' + esc(s.douban) + '</span>' +
              '<span class="spec-tag">' + esc(s.source) + '</span>' +
            '</div>' +
            '<h1 style="font-size:34px;margin:8px 0 6px;">' + esc(s.title) + '</h1>' +
            '<p style="font-size:14px;line-height:1.5;color:var(--text-secondary);margin:0 0 14px;">' + esc(s.summary) + '</p>' +
            '<div style="display:flex;gap:12px;align-items:center;flex-wrap:wrap;">' +
              '<button class="tv-btn primary tv-focused" data-tv-focus="1" data-action="goto" data-page="t-player">' + ico('play', 18) + '<span>继续第 ' + state.currentEpNum + ' 集 · 14:22</span></button>' +
              s.seasons.map(function (ss) {
                return '<button class="tv-chip' + (season === ss.id ? ' active' : '') + '" data-tv-focus="1" data-action="setState" data-key="currentSeason" data-val="' + ss.id + '">' + esc(ss.name) + '</button>';
              }).join('') +
            '</div>' +
          '</div>' +
          '<div style="margin-top:24px;">' +
            '<div style="font-size:14px;font-weight:700;margin-bottom:10px;color:var(--text-secondary);">剧集选集（遥控器左右选择）</div>' +
            '<div class="tv-ep-row">' +
              eps.map(function (ep) {
                const cur = ep.num === state.currentEpNum;
                return (
                  '<button class="tv-ep-card' + (cur ? ' tv-focused' : '') + '" data-tv-focus="1" data-action="pickEpisodeAndPlayTv" data-ep="' + ep.num + '">' +
                    '<div class="tv-ep-thumb">' +
                      '<img src="' + ART.train + '" alt="">' +
                      '<span class="poster-badge-tl">第 ' + ep.num + ' 集</span>' +
                      (ep.progress > 0 ? '<div class="poster-prog"><i style="width:' + ep.progress + '%"></i></div>' : '') +
                    '</div>' +
                    '<div class="tv-ep-title">' + ep.num + '. ' + esc(ep.title) + '</div>' +
                    '<div class="tv-ep-sub">' + esc(ep.duration) + (cur ? ' · 正在追' : '') + '</div>' +
                  '</button>'
                );
              }).join('') +
            '</div>' +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 7. t-iptv
  T['t-iptv'] = function (state) {
    const groups = ['全部', '收藏', '央视频道', '地方卫视', '影视轮播'];
    const groupCounts = {
      '全部': P.IPTV_CHANNELS.length,
      '收藏': P.IPTV_CHANNELS.filter(function (c) { return c.fav; }).length,
      '央视频道': P.IPTV_CHANNELS.filter(function (c) { return c.group === '央视频道'; }).length,
      '地方卫视': P.IPTV_CHANNELS.filter(function (c) { return c.group === '地方卫视'; }).length,
      '影视轮播': P.IPTV_CHANNELS.filter(function (c) { return c.group === '影视轮播'; }).length
    };
    const list = P.IPTV_CHANNELS.filter(function (c) {
      if (state.iptvGroup === '收藏') return c.fav;
      if (state.iptvGroup !== '全部' && c.group !== state.iptvGroup) return false;
      return true;
    });

    return (
      '<div class="tv-iptv-split">' +
        '<aside class="tv-iptv-groups">' +
          '<div class="tv-iptv-src"><span class="iptv-src-dot"></span><span>家庭 IPv6 高清源</span></div>' +
          groups.map(function (g) {
            const on = state.iptvGroup === g;
            return (
              '<button class="tv-iptv-gbtn' + (on ? ' active' : '') + '" data-tv-focus="1" data-action="setState" data-key="iptvGroup" data-val="' + g + '">' +
                '<span>' + (g === '收藏' ? '★ ' : '') + g + '</span>' +
                '<span class="d-cnt">' + groupCounts[g] + '</span>' +
              '</button>'
            );
          }).join('') +
        '</aside>' +
        '<div class="tv-iptv-main">' +
          '<div class="tv-iptv-grid">' +
            list.slice(0, 6).map(function (ch, idx) {
              const m = ch.now.match(/^(\d{2}:\d{2})\s+(.*)$/);
              const nowHtml = m ? '<span class="iptv-epg-time">' + esc(m[1]) + '</span>' + esc(m[2]) : esc(ch.now);
              return (
                '<div class="iptv-tile tv-iptv-tile' + (idx === 0 ? ' tv-focused' : '') + '" style="--ch-color:' + esc(ch.color) + ';" data-tv-focus="1" data-action="playLiveTv" data-id="' + ch.id + '">' +
                  '<div class="iptv-tile-stage">' +
                    '<div class="iptv-stage-top">' +
                      '<span class="iptv-live-badge"><i class="iptv-live-dot"></i><span>' + esc(ch.quality) + '</span></span>' +
                      '<button class="iptv-fav-btn' + (ch.fav ? ' fav' : '') + '" data-action="toggleFavChannel" data-id="' + ch.id + '">' + ico(ch.fav ? 'starFill' : 'star', 14) + '</button>' +
                    '</div>' +
                    '<div class="iptv-stage-mid">' +
                      '<div class="iptv-emblem" style="background:' + esc(ch.color) + ';font-size:12px;">' + esc(ch.code) + '</div>' +
                      '<span class="iptv-play-orb">' + ico('play', 12) + '</span>' +
                    '</div>' +
                    '<div class="iptv-stage-prog"><i style="width:' + ch.epgPct + '%"></i></div>' +
                  '</div>' +
                  '<div class="iptv-tile-body" style="padding:11px 12px;">' +
                    '<div class="iptv-tile-name" style="font-size:15.5px;">' + esc(ch.name) + '</div>' +
                    '<div class="iptv-tile-now" style="font-size:12.5px;min-height:34px;">' + nowHtml + '</div>' +
                    '<div class="iptv-tile-foot">' +
                      '<span class="iptv-tile-group">' + esc(ch.group) + '</span>' +
                      '<span class="iptv-line-pill' + (ch.lines.length > 1 ? ' multi' : '') + '">' + ch.lines.length + ' 线路</span>' +
                    '</div>' +
                  '</div>' +
                '</div>'
              );
            }).join('') +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 8. t-player (Original TV controls layout + New v3 styling & OverlaySheet)
  T['t-player'] = function (state) {
    const sheetHtml = P.renderPlayerOverlaySheet(state, { sheet: state.tvPlayerSheet, isTv: true });
    return (
      '<div class="player-stage">' +
        '<img class="player-video-bg" src="' + ART.mountains + '" alt="">' +
        (state.danmakuOn
          ? '<div class="danmaku-layer">' +
              '<span class="dm-item" style="top:18%;animation-duration:11s;font-size:18px;">客厅电视大屏看 4K 杜比视界真震撼</span>' +
              '<span class="dm-item" style="top:29%;animation-duration:9s;animation-delay:-3s;font-size:18px;color:#ffe066;">这山谷远景配乐起鸡皮疙瘩了</span>' +
            '</div>'
          : '') +
        '<div class="player-scrim-top"></div>' +
        '<div class="player-scrim-bot"></div>' +
        '<div class="player-hud-top">' +
          '<div style="display:flex;align-items:center;gap:14px;">' +
            '<button class="player-icon-btn" data-tv-focus="1" data-action="back">' + ico('back', 22) + '</button>' +
            '<div>' +
              '<div style="font-size:17px;font-weight:700;line-height:1.25;">山野来信</div>' +
              '<div style="font-size:12.5px;color:rgba(255,255,255,0.78);">1小时 30分</div>' +
            '</div>' +
          '</div>' +
          '<span style="font-size:16px;font-weight:600;font-family:var(--font-mono);">16:23</span>' +
        '</div>' +
        '<div class="player-hud-bot" style="padding:0 28px 20px;">' +
          '<div class="player-timeline" style="margin-bottom:12px;">' +
            '<span style="font-size:13.5px;font-family:var(--font-mono);">37:18</span>' +
            '<div class="player-track bar-v3" style="height:6px;"><div class="player-track-fill bar-v3"></div></div>' +
            '<span style="font-size:13.5px;font-family:var(--font-mono);color:rgba(255,255,255,0.86);">-52:42</span>' +
          '</div>' +
          '<div class="player-controls-row">' +
            '<div style="display:flex;align-items:center;gap:6px;">' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="toast" data-msg="已是第一项">' + ico('prev', 20) + '</button>' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="toast" data-msg="跳至上一章节">' + ico('skipChapterPrev', 20) + '</button>' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="toast" data-msg="快退 10 秒">' + ico('replay10', 21) + '</button>' +
              '<button class="player-icon-btn' + (!state.tvPlayerSheet ? ' tv-focused' : '') + '" data-tv-focus="1" data-action="toggle" data-key="playerPaused">' + ico(state.playerPaused ? 'play' : 'pause', 23) + '</button>' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="toast" data-msg="快进 10 秒">' + ico('forward10', 21) + '</button>' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="toast" data-msg="跳至下一章节">' + ico('skipChapterNext', 20) + '</button>' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="toast" data-msg="已切换下一集">' + ico('next', 20) + '</button>' +
              '<span style="font-size:13.5px;color:rgba(255,255,255,0.82);margin-left:10px;">结束时间：17:16</span>' +
            '</div>' +
            '<div style="display:flex;align-items:center;gap:6px;">' +
              '<div class="player-dm-pill">' +
                '<button class="player-icon-btn sm' + (state.danmakuOn ? ' accent-active' : '') + '" data-tv-focus="1" data-action="toggle" data-key="danmakuOn">' + ico('danmaku', 19) + '</button>' +
                '<i class="player-v-sep inner"></i>' +
                '<button class="player-icon-btn sm" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="danmaku">' + ico('tune', 17) + '</button>' +
              '</div>' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="tracks">' + ico('cc', 21) + '</button>' +
              '<i class="player-v-sep"></i>' +
              '<button class="player-icon-btn" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="settings">' + ico('settings', 20) + '</button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        sheetHtml +
      '</div>'
    );
  };

  // 9. t-live-player (Original TV live controls + centered OverlaySheet for channel/line pick)
  T['t-live-player'] = function (state) {
    const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];
    const lineName = ch.lines[state.activeLineIdx % ch.lines.length];
    const sheetHtml = P.renderPlayerOverlaySheet(state, { sheet: state.tvPlayerSheet, isTv: true });

    return (
      '<div class="player-stage">' +
        '<img class="player-video-bg" src="' + ART.sea + '" alt="">' +
        '<div class="player-scrim-top"></div>' +
        '<div class="player-scrim-bot"></div>' +
        '<div class="player-hud-top">' +
          '<div style="display:flex;align-items:center;gap:14px;">' +
            '<button class="player-icon-btn" data-tv-focus="1" data-action="back">' + ico('back', 22) + '</button>' +
            '<div>' +
              '<div style="font-size:17px;font-weight:700;display:flex;align-items:center;gap:8px;"><span>' + esc(ch.name) + '</span><span class="tv-live-code" style="background:' + esc(ch.color) + ';font-size:10px;">' + esc(ch.code) + '</span></div>' +
              '<div style="font-size:12.5px;color:rgba(255,255,255,0.78);">正在播出：' + esc(ch.now) + '</div>' +
            '</div>' +
          '</div>' +
          '<div style="display:flex;align-items:center;gap:8px;">' +
            '<span style="font-size:16px;font-weight:600;font-family:var(--font-mono);margin-right:6px;">16:23</span>' +
            '<button class="player-icon-btn" title="频道列表" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="channels">' + ico('list', 20) + '</button>' +
            '<button class="player-icon-btn" title="选择线路" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="liveLines">' + ico('server', 19) + '</button>' +
            '<button class="player-icon-btn' + (ch.fav ? ' accent-active' : '') + '" title="收藏" data-tv-focus="1" data-action="toggleFavChannel" data-id="' + ch.id + '">' + ico(ch.fav ? 'starFill' : 'star', 19) + '</button>' +
            '<i class="player-v-sep"></i>' +
            '<button class="player-icon-btn" title="播放设置" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="settings">' + ico('settings', 19) + '</button>' +
          '</div>' +
        '</div>' +
        '<div class="player-hud-bot" style="padding:0 28px 22px;">' +
          '<div class="player-controls-row">' +
            '<div style="display:flex;align-items:center;gap:10px;">' +
              '<button class="player-icon-btn' + (!state.tvPlayerSheet ? ' tv-focused' : '') + '" data-tv-focus="1" data-action="toggle" data-key="playerPaused">' + ico(state.playerPaused ? 'play' : 'pause', 22) + '</button>' +
              '<span class="iptv-live-badge" style="padding:3px 9px;font-size:11px;"><i class="iptv-live-dot"></i><span>LIVE</span></span>' +
              '<span style="font-size:13.5px;color:rgba(255,255,255,0.88);">下档：' + esc(ch.next) + '</span>' +
            '</div>' +
            '<div style="display:flex;align-items:center;gap:8px;">' +
              '<button class="tv-osd-btn" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="channels">' + ico('tv', 15) + '<span>换台列表</span></button>' +
              '<button class="tv-osd-btn" data-tv-focus="1" data-action="openPlayerSheet" data-sheet="liveLines">' + ico('refresh', 15) + '<span>' + esc(lineName) + '</span></button>' +
            '</div>' +
          '</div>' +
        '</div>' +
        sheetHtml +
      '</div>'
    );
  };

  // 10. t-search
  T['t-search'] = function (state) {
    const q = (state.tvSearchQuery || '').trim().toUpperCase();
    const pinyinMap = {
      m1: 'SYLX SHANYELAIXIN', m2: 'LRDK LUORIDUKOU', m3: 'YYHS YUYEHUISHENG',
      m4: 'FMRJ FENMORENJIAN', m5: 'FGSQ FENGGUOSHAQIU', m6: 'HADT HAIANDENGTA',
      s1: 'CRLC CHUNRILIECHE', s2: 'QRSY QIURISIYU', s3: 'YDGZ YEDUGUIZHOU', s4: 'YXK YIXIANGKE'
    };
    const pool = P.MOVIES.concat(P.SERIES);
    const hits = q
      ? pool.filter(function (x) {
          const hay = (x.title + ' ' + x.genre + ' ' + x.source + ' ' + (x.spec || '') + ' ' + (pinyinMap[x.id] || '')).toUpperCase();
          return hay.includes(q);
        })
      : pool.slice(0, 6);
    const keys = ['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'J', 'K', 'L', 'M', 'N', 'P', 'Q', 'R', 'S', 'T', 'W', 'X', 'Y', 'Z', '4', 'K'];

    return (
      '<div class="tv-search-split">' +
        '<div class="tv-kbd-panel">' +
          '<div class="tv-search-box">' + ico('search', 18) + '<span>' + (q || '点击热词或字母输入搜索…') + '</span></div>' +
          '<div class="tv-hot-words">' +
            ['山野', '春日', '4K', '夸克网盘'].map(function (w) {
              return '<button class="tv-chip' + (q === w ? ' active' : '') + '" data-tv-focus="1" data-action="setState" data-key="tvSearchQuery" data-val="' + w + '">' + w + '</button>';
            }).join('') +
          '</div>' +
          '<div class="tv-kbd-grid">' +
            keys.map(function (k) {
              return '<button class="tv-key-btn" data-tv-focus="1" data-action="tvTypeKey" data-key="' + k + '">' + k + '</button>';
            }).join('') +
          '</div>' +
          '<div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-top:10px;">' +
            '<button class="tv-btn" style="justify-content:center;" data-tv-focus="1" data-action="tvBackspace">退格</button>' +
            '<button class="tv-btn" style="justify-content:center;" data-tv-focus="1" data-action="setState" data-key="tvSearchQuery" data-val="">清空</button>' +
          '</div>' +
        '</div>' +
        '<div class="tv-search-results">' +
          '<div style="font-size:14px;font-weight:700;color:var(--text-secondary);margin-bottom:12px;">' + (q ? '「' + esc(q) + '」匹配结果 (' + hits.length + ')' : '客厅热门片源推荐') + '</div>' +
          '<div class="tv-poster-grid-3">' +
            hits.slice(0, 6).map(function (m) { return renderTvPosterCard(m); }).join('') +
          '</div>' +
        '</div>' +
      '</div>'
    );
  };

  // 11. t-mounts
  T['t-mounts'] = function () {
    return (
      '<div class="tv-mounts-split">' +
        '<div style="flex:1;min-width:0;">' +
          '<div style="font-size:18px;font-weight:800;margin-bottom:12px;">已挂载网盘与局域网存储源</div>' +
          '<div class="tv-mounts-grid">' +
            P.MOUNTS.map(function (mt, i) {
              return (
                '<div class="tv-mount-card' + (i === 0 ? ' tv-focused' : '') + '" data-tv-focus="1" data-action="toast" data-msg="正在增量扫描 ' + esc(mt.name) + '">' +
                  '<div style="display:flex;align-items:center;gap:12px;">' +
                    '<div class="drive-badge" style="width:46px;height:46px;">' + (mt.icon ? '<img src="' + mt.icon + '" alt="">' : ico(mt.icoName || 'server', 22)) + '</div>' +
                    '<div style="min-width:0;flex:1;">' +
                      '<strong style="font-size:16px;">' + esc(mt.name) + '</strong>' +
                      '<div style="font-size:12px;color:' + (mt.warn ? 'var(--warn)' : 'var(--good)') + ';margin-top:3px;">' + esc(mt.status) + '</div>' +
                    '</div>' +
                  '</div>' +
                  '<div style="font-size:12.5px;color:var(--text-muted);margin-top:10px;">' + esc(mt.path) + '</div>' +
                  '<div style="margin-top:12px;display:flex;justify-content:space-between;align-items:center;">' +
                    '<span class="spec-tag">' + esc(mt.kindLabel) + '</span>' +
                    '<span style="font-size:12px;font-weight:700;color:var(--accent);">确认键立即扫描 ›</span>' +
                  '</div>' +
                '</div>'
              );
            }).join('') +
          '</div>' +
        '</div>' +
        '<div class="tv-mount-qr-side">' +
          '<span class="spec-tag accent">手机扫码免输密码</span>' +
          '<h3 style="margin:10px 0 6px;font-size:17px;">添加新网盘或续期令牌</h3>' +
          '<p style="font-size:12px;color:var(--text-muted);line-height:1.5;margin:0 0 14px;">电视遥控器不方便输账号密码，用手机 TTPlay 扫一扫即可代配夸克 / 阿里云盘 / SMB 并同步上屏。</p>' +
          '<div class="tv-qr-box sm"><img src="' + ART.qr + '" alt=""></div>' +
        '</div>' +
      '</div>'
    );
  };

  // 12. t-settings
  T['t-settings'] = function (state) {
    const cat = state.tvSetCat || 'appearance';
    const cats = [
      { id: 'appearance', icon: 'palette', label: '外观主题与动效' },
      { id: 'playback', icon: 'play', label: '电视播放与直通' },
      { id: 'account', icon: 'user', label: '云同步与账号' },
      { id: 'iptv', icon: 'tv', label: 'IPTV 直播设置' }
    ];
    const themes = [
      { id: 'oled', name: 'OLED 纯黑（客厅推荐）', bg: '#000000', dot: '#ff7e57' },
      { id: 'dark', name: '影院深色', bg: '#0e1015', dot: '#ff7e57' },
      { id: 'light', name: '清透浅色', bg: '#f3f5f8', dot: '#ef6337' }
    ];

    let panel = '';
    if (cat === 'appearance') {
      panel =
        '<div class="d-set-card" style="margin-bottom:14px;">' +
          '<div style="font-size:15px;font-weight:800;margin-bottom:12px;">全端统一品牌主题（推荐客厅电视使用 OLED 纯黑）</div>' +
          '<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:10px;">' +
            themes.map(function (th) {
              const on = state.theme === th.id;
              return '<button class="d-theme-chip' + (on ? ' active tv-focused' : '') + '" data-tv-focus="1" data-action="setTheme" data-theme-val="' + th.id + '"><span class="d-theme-ball" style="background:' + th.bg + ';border-color:' + th.dot + ';"></span><strong style="font-size:13px;">' + th.name + '</strong></button>';
            }).join('') +
          '</div>' +
        '</div>' +
        '<div class="d-set-card">' +
          '<button class="tv-set-row" data-tv-focus="1" data-action="setMotion" data-val="' + (state.motionScale === '0' ? '1' : '0') + '"><div><strong>低端电视动效降级 (MonoMotion)</strong><small>关闭焦点放大与抽屉平滑动画，提升老电视流畅度</small></div><span class="spec-tag accent">' + (state.motionScale === '0' ? '已开启降级（无动画）' : '正常动效中') + '</span></button>' +
        '</div>';
    } else if (cat === 'playback') {
      panel =
        '<div class="d-set-card">' +
          '<button class="tv-set-row" data-tv-focus="1" data-action="toggle" data-key="hwDecode"><div><strong>电视硬解加速 (MediaCodec)</strong><small>硬解 4K HEVC / 杜比视界，避免卡顿掉帧</small></div><span class="spec-tag accent">' + (state.hwDecode ? '已开启' : '已关闭') + '</span></button>' +
          '<button class="tv-set-row" data-tv-focus="1" data-action="toggle" data-key="audioPassthrough"><div><strong>HDMI eARC 音频源码直通</strong><small>将 TrueHD Atmos / DTS-HD 直传功放或回音壁</small></div><span class="spec-tag">' + (state.audioPassthrough ? '已开启' : '未开启') + '</span></button>' +
          '<button class="tv-set-row" data-tv-focus="1" data-action="toggle" data-key="frameMatch"><div><strong>自动匹配电视刷新率</strong><small>电影播放时自动切为 24Hz / 50Hz</small></div><span class="spec-tag accent">' + (state.frameMatch ? '已开启' : '未开启') + '</span></button>' +
        '</div>';
    } else if (cat === 'account') {
      panel =
        '<div class="d-set-card">' +
          '<button class="tv-set-row" data-tv-focus="1" data-action="goto" data-page="t-auth-qr"><div><strong>当前账号：' + (state.loggedIn ? '小林 (lin)' : '未登录') + '</strong><small>点击打开扫码页更换账号或重新授权</small></div><span class="spec-tag accent">扫码登录 ›</span></button>' +
        '</div>';
    } else {
      panel =
        '<div class="d-set-card">' +
          '<button class="tv-set-row" data-tv-focus="1" data-action="goto" data-page="t-iptv"><div><strong>开机自动进入上次观看的直播频道</strong><small>适合长辈打开电视直接看央视/卫视</small></div><span class="spec-tag">前往直播 ›</span></button>' +
        '</div>';
    }

    return (
      '<div class="tv-settings-split">' +
        '<aside class="tv-set-nav">' +
          cats.map(function (c) {
            return '<button class="tv-set-cat' + (cat === c.id ? ' active' : '') + '" data-tv-focus="1" data-action="setState" data-key="tvSetCat" data-val="' + c.id + '">' + ico(c.icon, 18) + '<span>' + c.label + '</span></button>';
          }).join('') +
        '</aside>' +
        '<div class="tv-set-body">' + panel + '</div>' +
      '</div>'
    );
  };

  P.tvScreens = T;
  P.renderTvShell = renderTvShell;
})();
