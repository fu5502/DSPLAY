/* ==========================================================================
   DSPLAY Mobile UI Redesign (v3 CN) — Secondary Screens (Modules 5 to 7, Pages 16-27)
   ========================================================================== */
(function () {
  const P = window.TTMobileProto;
  const ico = P.ico;
  const ART = P.ART;
  const BRAND = P.BRAND;
  const h = P.helpers;
  const esc = h.esc;

  const R = {};

  // 16. servers (Tab 2)
  R['servers'] = function () {
    return (
      '<div class="app-topbar">' +
        '<div class="topbar-left"><span style="font-size:20px;font-weight:800;">媒体服务器</span></div>' +
        '<div class="topbar-actions">' +
          '<button class="icon-btn" title="刷新健康度" data-action="toast" data-msg="已检测 3 台外部服务器状态">' + ico('refresh', 17) + '</button>' +
          '<button class="icon-btn" title="连接外部服务器" data-action="goto" data-page="server-add">' + ico('plus', 18) + '</button>' +
        '</div>' +
      '</div>' +
      '<div style="padding:6px 0 20px;">' +
        P.SERVERS.map(function (srv) {
          return (
            '<div class="card-box" style="cursor:pointer;" data-action="openServer" data-id="' + srv.id + '">' +
              '<div style="display:flex;align-items:center;gap:12px;">' +
                '<div class="drive-badge" style="width:46px;height:46px;"><img src="' + srv.icon + '" alt="' + esc(srv.backend) + '"></div>' +
                '<div style="flex:1;min-width:0;">' +
                  '<div style="display:flex;align-items:center;justify-content:space-between;gap:8px;">' +
                    '<span style="font-size:15.5px;font-weight:800;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + esc(srv.name) + '</span>' +
                    '<span class="sync-pill" style="background:' + (srv.online ? 'var(--good-soft)' : 'var(--danger-soft)') + ';color:' + (srv.online ? 'var(--good)' : 'var(--danger)') + ';">' + (srv.online ? '在线 · ' + srv.ping : '离线') + '</span>' +
                  '</div>' +
                  '<div style="font-size:11.5px;color:var(--text-muted);margin-top:3px;">' + esc(srv.backend) + ' · ' + esc(srv.url) + '</div>' +
                '</div>' +
              '</div>' +
              '<div style="display:flex;flex-wrap:wrap;gap:6px;margin-top:11px;padding-top:10px;border-top:1px solid var(--outline);">' +
                srv.libraries.map(function (lib) {
                  return '<button class="chip" style="padding:4px 10px;font-size:11.5px;" data-action="openServerLib" data-srv="' + srv.id + '" data-lib="' + esc(lib.name) + '">' + esc(lib.name) + ' <span style="opacity:0.65;">' + lib.count + '</span></button>';
                }).join('') +
              '</div>' +
            '</div>'
          );
        }).join('') +
        '<div style="padding:6px 14px;">' +
          '<button class="btn-secondary" data-action="goto" data-page="server-add">' + ico('plus', 16) + '<span>添加新的 Emby / Jellyfin 服务器</span></button>' +
        '</div>' +
      '</div>'
    );
  };

  // 17. server-browse
  R['server-browse'] = function (state) {
    const srv = P.SERVERS.find(function (s) { return s.id === state.activeServerId; }) || P.SERVERS[0];
    const libName = state.activeServerLib || srv.libraries[0].name;
    const tabs = ['推荐', '全部', '合集', '播放列表', '类型'];
    const curTab = state.serverTab || '全部';

    let bodyHtml = '';
    if (curTab === '类型') {
      const genres = [
        { name: '科幻与奇幻', count: 42, color: '#395d8f' },
        { name: '悬疑与犯罪', count: 38, color: '#6b3b5d' },
        { name: '口碑华语剧情', count: 56, color: '#8a5832' },
        { name: '自然纪录片', count: 29, color: '#2b6f5b' }
      ];
      bodyHtml = '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;padding:14px;">' +
        genres.map(function (g) {
          return '<div style="padding:16px 14px;border-radius:16px;background:linear-gradient(135deg,' + g.color + ',rgba(20,22,28,0.85));color:#fff;cursor:pointer;" data-action="setState" data-key="serverTab" data-val="全部"><div style="font-size:14px;font-weight:800;">' + g.name + '</div><div style="font-size:11.5px;opacity:0.8;margin-top:4px;">' + g.count + ' 部作品</div></div>';
        }).join('') +
      '</div>';
    } else {
      bodyHtml = '<div style="padding-top:12px;"><div class="poster-grid-3">' +
        P.MOVIES.concat(P.SERIES.slice(0, 3)).map(function (m) {
          return h.renderPosterCard(m, { showSource: false });
        }).join('') +
      '</div></div>';
    }

    return (
      '<div class="nav-sub-bar">' +
        '<div style="display:flex;align-items:center;gap:8px;min-width:0;">' +
          '<button class="icon-btn" data-action="back">' + ico('back', 18) + '</button>' +
          '<button style="display:flex;align-items:center;gap:6px;min-width:0;" data-action="openSheet" data-sheet="serverLibPicker">' +
            '<img src="' + srv.icon + '" style="width:18px;height:18px;flex-shrink:0;">' +
            '<span class="nav-sub-title" style="max-width:170px;">' + esc(libName) + '</span>' +
            ico('chevronDown', 15) +
          '</button>' +
        '</div>' +
        '<div style="display:flex;gap:6px;">' +
          '<button class="icon-btn" data-action="openSheet" data-sheet="browseFilter">' + ico('tune', 17) + '</button>' +
          '<button class="icon-btn" data-action="toast" data-msg="已随机播放该媒体库">' + ico('sparkle', 17) + '</button>' +
        '</div>' +
      '</div>' +
      '<div class="underline-tabs">' +
        tabs.map(function (tb) {
          return '<button class="underline-tab' + (curTab === tb ? ' active' : '') + '" data-action="setState" data-key="serverTab" data-val="' + tb + '">' + tb + '</button>';
        }).join('') +
      '</div>' +
      bodyHtml
    );
  };

  // 18. server-add
  R['server-add'] = function (state) {
    return (
      h.renderSubHeader('添加外部媒体服务器', '') +
      '<div style="padding:14px 16px 26px;">' +
        '<div style="font-size:12px;font-weight:700;color:var(--text-muted);margin-bottom:8px;">局域网自动发现</div>' +
        '<div class="card-box" style="margin:0 0 16px;display:flex;align-items:center;justify-content:space-between;cursor:pointer;" data-action="toast" data-msg="已自动填入 192.168.1.30:8096">' +
          '<div style="display:flex;align-items:center;gap:10px;">' +
            '<div class="drive-badge"><img src="' + BRAND.emby + '"></div>' +
            '<div><div style="font-size:13.5px;font-weight:700;">客厅 NAS · Emby</div><div style="font-size:11px;color:var(--good);">局域网发现 · 192.168.1.30:8096</div></div>' +
          '</div>' +
          '<span class="mini-action-btn primary" style="flex:0 0 auto;">一键填入</span>' +
        '</div>' +
        '<div style="font-size:12px;font-weight:700;color:var(--text-muted);margin-bottom:8px;">服务器类型与登录方式</div>' +
        '<div style="display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-bottom:14px;">' +
          ['Emby', 'Jellyfin'].map(function (b) {
            const on = state.addServerBrand === b;
            return '<button class="card-box" style="margin:0;padding:11px;display:flex;align-items:center;gap:9px;border-color:' + (on ? 'var(--accent)' : 'var(--outline)') + ';" data-action="setState" data-key="addServerBrand" data-val="' + b + '"><img src="' + (b === 'Emby' ? BRAND.emby : BRAND.jellyfin) + '" style="width:22px;height:22px;"><strong style="font-size:13.5px;">' + b + '</strong></button>';
          }).join('') +
        '</div>' +
        '<div style="margin-bottom:12px;"><label class="cn-field-label">服务器地址</label><input class="cn-input" value="https://emby.home.lan:8096"></div>' +
        '<div style="margin-bottom:12px;"><label class="cn-field-label">用户名</label><input class="cn-input" value="lin"></div>' +
        '<div style="margin-bottom:16px;"><label class="cn-field-label">密码</label><input class="cn-input" type="password" value="••••••"></div>' +
        '<button class="btn-primary" style="margin-bottom:10px;" data-action="toast" data-msg="连接成功，已导入 4 个媒体库">测试连接并保存</button>' +
        '<button class="btn-secondary" data-action="toast" data-msg="已生成 6 位快速连接授权码：849 201">使用快速连接码 (Quick Connect)</button>' +
      '</div>'
    );
  };

  // 19. iptv (Tab 3)
  R['iptv'] = function (state) {
    if (state.iptvSubView === 'sources') {
      return (
        '<div class="nav-sub-bar">' +
          '<div style="display:flex;align-items:center;gap:8px;">' +
            '<button class="icon-btn" data-action="setState" data-key="iptvSubView" data-val="channels">' + ico('back', 18) + '</button>' +
            '<span class="nav-sub-title">IPTV 订阅源管理</span>' +
          '</div>' +
          '<button class="tool-pill active" data-action="toast" data-msg="已打开添加 M3U / TXT 订阅弹窗">+ 添加源</button>' +
        '</div>' +
        '<div style="padding:12px 0 24px;">' +
          '<div class="card-box">' +
            '<div style="display:flex;justify-content:space-between;align-items:center;">' +
              '<div><div style="font-size:15px;font-weight:800;">家庭 IPv6 高清直播源</div><div style="font-size:11.5px;color:var(--text-muted);margin-top:3px;">128 个频道 · EPG 节目单已绑定 · 10分钟前更新</div></div>' +
              '<span class="sync-pill">当前使用</span>' +
            '</div>' +
            '<div class="card-actions-bar">' +
              '<button class="mini-action-btn" data-action="toast" data-msg="正在更新频道列表与 EPG…">' + ico('refresh', 13) + '<span>刷新</span></button>' +
              '<button class="mini-action-btn" data-action="toast" data-msg="编辑 M3U / EPG 地址">' + ico('edit', 13) + '<span>编辑</span></button>' +
              '<button class="mini-action-btn" style="color:var(--danger);" data-action="toast" data-msg="不可删除唯一活跃源">' + ico('trash', 13) + '<span>删除</span></button>' +
            '</div>' +
          '</div>' +
          '<div class="card-box">' +
            '<div style="display:flex;justify-content:space-between;align-items:center;">' +
              '<div><div style="font-size:15px;font-weight:800;">组播内网备用源 (TXT)</div><div style="font-size:11.5px;color:var(--text-muted);margin-top:3px;">46 个频道 · http://192.168.1.1:4022/live.txt</div></div>' +
              '<button class="tool-pill" data-action="toast" data-msg="已切换为备用直播源">切换</button>' +
            '</div>' +
          '</div>' +
        '</div>'
      );
    }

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
      ? '<div class="iptv-empty">' +
          '<div class="iptv-empty-ico">' + ico('tv', 26) + '</div>' +
          '<div class="iptv-empty-title">未找到匹配的频道</div>' +
          '<div class="iptv-empty-sub">换个频道名称、节目关键词，或清除当前筛选条件试试</div>' +
          '<button class="tool-pill active" data-action="resetIptvFilter">清除筛选</button>' +
        '</div>'
      : '<div class="iptv-grid">' +
          list.map(function (ch) {
            const m = ch.now.match(/^(\d{2}:\d{2})\s+(.*)$/);
            const nowHtml = m
              ? '<span class="iptv-epg-time">' + esc(m[1]) + '</span>' + esc(m[2])
              : esc(ch.now);
            const multiLine = ch.lines.length > 1;
            return (
              '<div class="iptv-tile" style="--ch-color:' + esc(ch.color) + ';" data-action="playLive" data-id="' + ch.id + '">' +
                '<div class="iptv-tile-stage">' +
                  '<div class="iptv-stage-top">' +
                    '<span class="iptv-live-badge"><i class="iptv-live-dot"></i><span>' + esc(ch.quality || '1080P') + '</span></span>' +
                    '<button class="iptv-fav-btn' + (ch.fav ? ' fav' : '') + '" title="' + (ch.fav ? '取消收藏' : '收藏频道') + '" data-action="toggleFavChannel" data-id="' + ch.id + '">' + ico(ch.fav ? 'starFill' : 'star', 13) + '</button>' +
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
                    '<span class="iptv-tile-group">' + esc(ch.group) + '</span>' +
                    '<button class="iptv-line-pill' + (multiLine ? ' multi' : '') + '" data-action="openLiveLines" data-id="' + ch.id + '">' + ch.lines.length + ' 线路' + (multiLine ? ' ▾' : '') + '</button>' +
                  '</div>' +
                '</div>' +
              '</div>'
            );
          }).join('') +
        '</div>';

    return (
      '<div class="app-topbar">' +
        '<div class="topbar-left">' +
          '<span style="font-size:20px;font-weight:800;">直播</span>' +
          '<button class="tool-pill" data-action="setState" data-key="iptvSubView" data-val="sources"><span class="iptv-src-dot"></span><span>家庭高清源 ▾</span></button>' +
        '</div>' +
        '<div class="topbar-actions">' +
          '<button class="icon-btn" title="刷新节目单" data-action="toast" data-msg="EPG 节目单已刷新">' + ico('refresh', 17) + '</button>' +
          '<button class="icon-btn" title="订阅源管理" data-action="setState" data-key="iptvSubView" data-val="sources">' + ico('tune', 17) + '</button>' +
        '</div>' +
      '</div>' +
      '<div class="iptv-search-wrap">' +
        '<span class="iptv-search-ico">' + ico('search', 15) + '</span>' +
        '<input class="cn-input iptv-search-input" placeholder="搜索频道或正在播出的节目…" value="' + esc(state.iptvQuery) + '" data-action="iptvSearch">' +
        (q ? '<button class="iptv-search-clear" title="清空搜索" data-action="clearIptvSearch">' + ico('close', 14) + '</button>' : '') +
      '</div>' +
      '<div class="chips-strip">' +
        groups.map(function (g) {
          const active = state.iptvGroup === g;
          return (
            '<button class="chip' + (active ? ' active' : '') + '" data-action="setState" data-key="iptvGroup" data-val="' + g + '">' +
              (g === '收藏' ? '<span style="display:inline-flex;color:' + (active ? 'currentColor' : '#ffb648') + ';">' + ico('starFill', 11) + '</span>' : '') +
              '<span>' + g + '</span>' +
              '<span class="iptv-chip-cnt">' + groupCounts[g] + '</span>' +
            '</button>'
          );
        }).join('') +
      '</div>' +
      '<div class="iptv-grid-bar">' +
        '<span>' + (q ? '找到 ' : '共 ') + list.length + ' 个频道</span>' +
        '<span class="iptv-epg-hint">EPG 已同步 · 20:32</span>' +
      '</div>' +
      cardsHtml
    );
  };

  // 20. search (Tab 4)
  R['search'] = function (state) {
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
      '<div class="app-topbar">' +
        '<div style="flex:1;position:relative;display:flex;align-items:center;">' +
          '<span style="position:absolute;left:12px;color:var(--text-muted);display:flex;">' + ico('search', 16) + '</span>' +
          '<input class="cn-input" style="padding:9px 34px 9px 36px;border-radius:999px;" placeholder="搜索片名、演员、夸克/Emby 片源…" value="' + esc(state.searchQuery) + '" data-action="searchInput">' +
          (q ? '<button style="position:absolute;right:10px;color:var(--text-muted);display:flex;" data-action="clearSearch">' + ico('close', 16) + '</button>' : '') +
        '</div>' +
      '</div>' +
      (!q
        ? '<div style="padding:10px 14px;">' +
            '<div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:9px;">' +
              '<span style="font-size:13px;font-weight:700;">最近搜索</span>' +
              '<button style="font-size:11.5px;color:var(--text-muted);" data-action="toast" data-msg="已清空搜索历史">清空</button>' +
            '</div>' +
            '<div style="display:flex;flex-wrap:wrap;gap:7px;margin-bottom:20px;">' +
              ['山野', '春日列车', '林野', '4K 杜比', '纪录片'].map(function (kw) {
                return '<button class="chip" data-action="fillSearch" data-q="' + kw + '">' + kw + '</button>';
              }).join('') +
            '</div>' +
            '<div style="font-size:13px;font-weight:700;margin-bottom:9px;">快捷找片</div>' +
            '<div style="display:grid;grid-template-columns:1fr 1fr;gap:9px;">' +
              [
                { label: '4K 杜比视界原盘', sub: '夸克 / NAS 精选', q: '山野' },
                { label: '豆瓣 8.5+ 高分', sub: '口碑华语必看', q: '粉墨' },
                { label: '热播连载剧集', sub: '自动追更中', q: '春日' },
                { label: '自然人文纪录片', sub: '60fps 超清', q: '沙丘' }
              ].map(function (box) {
                return '<div class="card-box" style="margin:0;cursor:pointer;" data-action="fillSearch" data-q="' + box.q + '"><div style="font-size:13px;font-weight:700;">' + box.label + '</div><div style="font-size:11px;color:var(--text-muted);margin-top:3px;">' + box.sub + '</div></div>';
              }).join('') +
            '</div>' +
          '</div>'
        : '<div>' +
            '<div class="chips-strip">' +
              ['全部', '电影', '剧集'].map(function (t) {
                return '<button class="chip' + (state.searchType === t ? ' active' : '') + '" data-action="setState" data-key="searchType" data-val="' + t + '">' + t + '</button>';
              }).join('') +
            '</div>' +
            '<div style="padding:0 14px 10px;">' +
              '<div style="font-size:12px;color:var(--text-muted);margin-bottom:8px;">相关演职员</div>' +
              '<div class="cast-rail">' +
                '<div class="cast-item" data-action="goto" data-page="actor-detail"><div class="cast-avatar">林</div><div style="font-size:11.5px;font-weight:600;">林野</div></div>' +
                '<div class="cast-item" data-action="goto" data-page="actor-detail"><div class="cast-avatar">周</div><div style="font-size:11.5px;font-weight:600;">周岑</div></div>' +
              '</div>' +
            '</div>' +
            '<div class="media-list-wrap">' +
              (hits.length === 0
                ? '<div class="card-box" style="margin:12px 0;text-align:center;color:var(--text-muted);">未找到匹配的影视，请尝试切换关键词</div>'
                : hits.map(function (m) {
                    const p = m.kind === '电影' || m.kind === '纪录片' ? 'movie-detail' : 'series-detail';
                    return (
                      '<div class="media-row-card" data-action="openMedia" data-id="' + m.id + '" data-page="' + p + '">' +
                        '<div class="media-row-thumb"><img src="' + esc(m.poster) + '"></div>' +
                        '<div class="media-row-info">' +
                          '<div class="media-row-title">' + esc(m.title) + ' <span class="spec-tag accent">' + esc(m.source) + '</span></div>' +
                          '<div class="media-row-sub">' + esc(m.year) + ' · ' + esc(m.kind) + ' · 豆瓣 ' + esc(m.douban || m.tmdb) + ' · ' + esc(m.spec || '4K') + '</div>' +
                          '<div class="media-row-desc">' + esc(m.summary) + '</div>' +
                        '</div>' +
                      '</div>'
                    );
                  }).join('')) +
            '</div>' +
          '</div>')
    );
  };

  // 21. downloads
  R['downloads'] = function (state) {
    const tab = state.dlTab || 'queue';
    let body = '';
    if (tab === 'queue') {
      body = '<div style="padding:0 14px;">' +
        P.DOWNLOADS.queue.map(function (q) {
          const paused = state.pausedDl[q.id];
          return (
            '<div class="card-box" style="margin:0 0 10px;">' +
              '<div style="display:flex;gap:11px;align-items:center;">' +
                '<img src="' + esc(q.poster) + '" style="width:48px;height:66px;border-radius:9px;object-fit:cover;">' +
                '<div style="flex:1;min-width:0;">' +
                  '<div style="font-size:13.5px;font-weight:700;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;">' + esc(q.title) + '</div>' +
                  '<div style="font-size:11px;color:var(--text-muted);margin-top:2px;">' + esc(q.source) + ' · ' + esc(q.size) + '</div>' +
                  '<div class="epg-bar" style="height:5px;margin-top:8px;"><i style="width:' + q.pct + '%"></i></div>' +
                '</div>' +
                '<button class="icon-btn" data-action="toggleDlPause" data-id="' + q.id + '">' + ico(paused || q.state === 'queued' ? 'play' : 'pause', 16) + '</button>' +
              '</div>' +
              '<div style="display:flex;justify-content:space-between;font-size:11px;color:var(--accent);font-weight:600;margin-top:6px;">' +
                '<span>' + (paused ? '已暂停' : esc(q.speed)) + '</span><span>' + q.pct + '%</span>' +
              '</div>' +
            '</div>'
          );
        }).join('') +
      '</div>';
    } else if (tab === 'series' || tab === 'movies') {
      const arr = tab === 'series' ? P.DOWNLOADS.series : P.DOWNLOADS.movies;
      body = '<div class="media-list-wrap">' + arr.map(function (d) {
        return (
          '<div class="media-row-card" data-action="goto" data-page="player">' +
            '<div class="media-row-thumb"><img src="' + esc(d.poster) + '"><span class="poster-badge-tl">离线</span></div>' +
            '<div class="media-row-info">' +
              '<div class="media-row-title">' + esc(d.title) + '</div>' +
              '<div class="media-row-sub">' + esc(d.source) + '</div>' +
              '<div style="font-size:12px;color:var(--text-secondary);margin-top:6px;">' + esc(d.sub) + '</div>' +
            '</div>' +
          '</div>'
        );
      }).join('') + '</div>';
    } else {
      body = '<div class="media-list-wrap">' + P.DOWNLOADS.music.map(function (a) {
        return (
          '<div class="media-row-card" data-action="goto" data-page="music-now">' +
            '<div class="media-row-thumb" style="width:68px;height:68px;"><img src="' + esc(a.poster) + '"></div>' +
            '<div class="media-row-info"><div class="media-row-title">' + esc(a.title) + '</div><div class="media-row-sub">' + esc(a.sub) + '</div></div>' +
          '</div>'
        );
      }).join('') + '</div>';
    }

    return (
      h.renderSubHeader('离线下载中心', '<button class="tool-pill" data-action="toast" data-msg="已清理 1 部已看完影片缓存">清理已看</button>') +
      '<div class="card-box" style="margin-top:10px;">' +
        '<div style="display:flex;justify-content:space-between;font-size:12px;font-weight:700;"><span>手机已用缓存 28.4 GB</span><span style="color:var(--text-muted);">机身剩余 128 GB</span></div>' +
        '<div class="epg-bar" style="height:6px;margin-top:8px;"><i style="width:22%"></i></div>' +
      '</div>' +
      '<div class="chips-strip">' +
        [
          { id: 'queue', label: '进行中 (2)' },
          { id: 'series', label: '电视剧 (2)' },
          { id: 'movies', label: '电影 (3)' },
          { id: 'music', label: '音乐 (2)' }
        ].map(function (t) {
          return '<button class="chip' + (tab === t.id ? ' active' : '') + '" data-action="setState" data-key="dlTab" data-val="' + t.id + '">' + t.label + '</button>';
        }).join('') +
      '</div>' +
      body
    );
  };

  // 22. settings (Tab 5)
  R['settings'] = function (state) {
    return (
      '<div class="app-topbar">' +
        '<div class="topbar-left"><span style="font-size:20px;font-weight:800;">设置与我的</span></div>' +
        '<div class="topbar-actions">' +
          '<button class="icon-btn" title="扫一扫授权登录" data-action="goto" data-page="auth-qr">' + ico('scan', 17) + '</button>' +
        '</div>' +
      '</div>' +
      '<div style="padding:4px 0 18px;">' +
        '<div class="card-box" style="cursor:pointer;display:flex;align-items:center;gap:13px;" data-action="openSheet" data-sheet="syncInfo">' +
          '<div class="avatar-btn" style="width:48px;height:48px;flex-shrink:0;"><img src="' + BRAND.defaultAvatar + '" alt="默认头像"></div>' +
          '<div style="flex:1;min-width:0;">' +
            '<div style="font-size:15.5px;font-weight:800;">' + (state.loggedIn ? '小林 (lin)' : '未登录 DSPLAY 云账号') + '</div>' +
            '<div style="font-size:11.5px;color:' + (state.loggedIn ? 'var(--good)' : 'var(--text-muted)') + ';margin-top:3px;">' + (state.loggedIn ? '已连接家庭影院 · 同步 328 部影片与 4 个源' : '点击登录，跨手机与电视同步片库和进度') + '</div>' +
          '</div>' +
          ico('chevron', 17) +
        '</div>' +
        '<div class="quick-grid-4">' +
          '<button class="quick-box" data-action="goto" data-page="mounts"><div class="quick-box-ico">' + ico('cloud', 18) + '</div><span>存储挂载</span></button>' +
          '<button class="quick-box" data-action="goto" data-page="downloads"><div class="quick-box-ico">' + ico('download', 18) + '</div><span>离线下载</span></button>' +
          '<button class="quick-box" data-action="goto" data-page="remote"><div class="quick-box-ico">' + ico('remote', 18) + '</div><span>手机遥控</span></button>' +
          '<button class="quick-box" data-action="goto" data-page="scraper"><div class="quick-box-ico">' + ico('sparkle', 18) + '</div><span>刮削中心</span></button>' +
        '</div>' +
        '<div class="m3-group-title">播放与显示</div>' +
        '<div class="m3-group">' +
          '<button class="m3-tile" data-action="openSubSetting" data-sub="appearance"><div class="m3-tile-ico">' + ico('palette', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">外观与主题</div><div class="m3-tile-sub">主题色、海报墙密度、防剧透</div></div>' + ico('chevron', 16) + '</button>' +
          '<button class="m3-tile" data-action="openSubSetting" data-sub="playback"><div class="m3-tile-ico">' + ico('play', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">视频播放</div><div class="m3-tile-sub">硬件解码、HDR、外置播放器、音频直通</div></div>' + ico('chevron', 16) + '</button>' +
          '<button class="m3-tile" data-action="openSubSetting" data-sub="subtitle"><div class="m3-tile-ico">' + ico('subtitle', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">字幕样式（实时预览）</div><div class="m3-tile-sub">字号 38 · 白色描边 · 底部显示</div></div>' + ico('chevron', 16) + '</button>' +
        '</div>' +
        '<div class="m3-group-title">片库与外部设备</div>' +
        '<div class="m3-group">' +
          '<button class="m3-tile" data-action="goto" data-page="library-manage"><div class="m3-tile-ico">' + ico('library', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">管理影视库</div><div class="m3-tile-sub">隐藏/显示分类与排序</div></div>' + ico('chevron', 16) + '</button>' +
          '<button class="m3-tile" data-action="goto" data-page="servers"><div class="m3-tile-ico">' + ico('server', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">外部服务器与 IPTV 源</div><div class="m3-tile-sub">Emby / Jellyfin / M3U 订阅管理</div></div>' + ico('chevron', 16) + '</button>' +
          '<div class="m3-tile"><div class="m3-tile-ico">' + ico('download', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">仅在 Wi-Fi 下离线下载</div></div>' + h.renderSwitch(state.wifiOnlyDl, 'toggle', 'wifiOnlyDl') + '</div>' +
        '</div>' +
        '<div class="m3-group-title">系统</div>' +
        '<div class="m3-group">' +
          '<button class="m3-tile" data-action="openSheet" data-sheet="advancedSettings"><div class="m3-tile-ico">' + ico('shield', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">高级选项、日志与备份</div><div class="m3-tile-sub">配置导入导出、清空图片缓存、诊断日志</div></div>' + ico('chevron', 16) + '</button>' +
          '<button class="m3-tile" data-action="toast" data-msg="当前已是最新版本 DSPLAY v2.26.46"><div class="m3-tile-ico">' + ico('info', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">检查更新与关于</div><div class="m3-tile-sub">v2.26.46 (手机重设计预览)</div></div>' + ico('chevron', 16) + '</button>' +
        '</div>' +
      '</div>'
    );
  };

  // 23. mounts (+ File Browser subview)
  R['mounts'] = function (state) {
    if (state.mountView === 'browser') {
      return (
        h.renderSubHeader('夸克网盘 · 原文件直览', '<button class="tool-pill" data-action="setState" data-key="mountView" data-val="list">返回源列表</button>') +
        '<div style="padding:10px 14px;">' +
          '<div style="font-size:11.5px;color:var(--text-muted);margin-bottom:10px;">路径：/我的网盘 / 影视收藏 / 2025华语</div>' +
          '<div class="m3-group" style="margin:0;">' +
            [
              { name: '4K 杜比视界原盘', sub: '文件夹 · 18 项', isDir: true },
              { name: '山野来信 (2025).mkv', sub: '8.20 GB · 点击直接播放', isDir: false },
              { name: '雨夜回声.4K.HDR.mkv', sub: '12.60 GB · 点击直接播放', isDir: false },
              { name: '春日列车 · 第一季', sub: '文件夹 · 16 集', isDir: true }
            ].map(function (f) {
              return (
                '<button class="m3-tile" data-action="' + (f.isDir ? 'toast' : 'goto') + '" data-msg="已进入子目录" data-page="player">' +
                  '<div class="m3-tile-ico">' + ico(f.isDir ? 'folder' : 'play', 17) + '</div>' +
                  '<div class="m3-tile-body"><div class="m3-tile-title">' + f.name + '</div><div class="m3-tile-sub">' + f.sub + '</div></div>' +
                  ico('chevron', 16) +
                '</button>'
              );
            }).join('') +
          '</div>' +
        '</div>'
      );
    }

    return (
      h.renderSubHeader('存储挂载与网盘', '<button class="tool-pill active" data-action="goto" data-page="mount-add">+ 添加源</button>') +
      '<div style="padding:10px 0 24px;">' +
        '<div class="card-box" style="display:flex;align-items:center;justify-content:space-between;background:var(--accent-soft);border-color:rgba(255,126,87,0.32);">' +
          '<div><div style="font-size:13.5px;font-weight:800;color:var(--accent);">4 个存储源在线</div><div style="font-size:11px;color:var(--text-secondary);margin-top:2px;">共索引 750 部影视 · 上次增量扫描 5 分钟前</div></div>' +
          '<button class="tool-pill active" style="background:var(--accent);color:var(--on-accent);border:none;" data-action="toast" data-msg="已启动全部挂载源增量扫描">一键扫描</button>' +
        '</div>' +
        P.MOUNTS.map(function (mt) {
          return (
            '<div class="card-box">' +
              '<div style="display:flex;align-items:center;gap:12px;">' +
                '<div class="drive-badge">' + (mt.icon ? '<img src="' + mt.icon + '" alt="">' : ico(mt.icoName || 'server', 20)) + '</div>' +
                '<div style="flex:1;min-width:0;">' +
                  '<div style="display:flex;justify-content:space-between;align-items:center;gap:6px;">' +
                    '<strong style="font-size:14.5px;">' + esc(mt.name) + '</strong>' +
                    '<span class="spec-tag' + (mt.warn ? '' : ' accent') + '" style="' + (mt.warn ? 'background:var(--warn-soft);color:var(--warn);border-color:rgba(255,182,72,0.4);' : '') + '">' + esc(mt.kindLabel) + '</span>' +
                  '</div>' +
                  '<div style="font-size:11.5px;color:var(--text-muted);margin-top:2px;">' + esc(mt.path) + ' · ' + mt.videoCount + ' 个视频</div>' +
                  '<div style="font-size:11px;color:' + (mt.warn ? 'var(--warn)' : 'var(--good)') + ';margin-top:2px;">' + esc(mt.status) + '</div>' +
                '</div>' +
              '</div>' +
              '<div class="card-actions-bar">' +
                '<button class="mini-action-btn" data-action="setState" data-key="mountView" data-val="browser">' + ico('folder', 12) + '<span>浏览</span></button>' +
                (mt.supportsIncremental
                  ? '<button class="mini-action-btn" data-action="toast" data-msg="正在增量扫描 ' + esc(mt.name) + '">' + ico('refresh', 12) + '<span>增量扫描</span></button>'
                  : '') +
                '<button class="mini-action-btn" data-action="requestFullScan" data-mount-id="' + esc(mt.id) + '">' + ico('scan', 12) + '<span>全盘扫描</span></button>' +
                '<button class="mini-action-btn' + (mt.warn ? ' primary' : '') + '" data-action="toast" data-msg="' + (mt.warn ? '已跳转 115 令牌续期授权' : '打开源编辑页') + '">' + ico(mt.warn ? 'warn' : 'tune', 12) + '<span>' + (mt.warn ? '去续期' : '设置') + '</span></button>' +
              '</div>' +
            '</div>'
          );
        }).join('') +
      '</div>'
    );
  };

  // 24. mount-add
  R['mount-add'] = function (state) {
    if (state.addingMountName) {
      return (
        h.renderSubHeader('配置 · ' + state.addingMountName, '<button class="tool-pill" data-action="setState" data-key="addingMountName" data-val="">重选类型</button>') +
        '<div style="padding:14px 16px 26px;">' +
          '<div class="card-box" style="margin:0 0 14px;display:flex;align-items:center;gap:12px;">' +
            '<div class="drive-badge"><img src="' + (state.addingMountIcon || BRAND.quark) + '"></div>' +
            '<div><div style="font-size:14.5px;font-weight:800;">' + esc(state.addingMountName) + '</div><div style="font-size:11.5px;color:var(--text-muted);">官方 WebView 安全授权，不保存账号密码</div></div>' +
          '</div>' +
          '<div style="margin-bottom:12px;"><label class="cn-field-label">自定义显示名称</label><input class="cn-input" value="我的' + esc(state.addingMountName) + '"></div>' +
          '<div style="margin-bottom:14px;"><label class="cn-field-label">只扫描指定目录（可选）</label><div style="display:flex;gap:8px;"><input class="cn-input" value="/影视收藏"><button class="tool-pill" style="flex-shrink:0;" data-action="toast" data-msg="已选择网盘根目录下的 /影视收藏">浏览选夹</button></div></div>' +
          '<button class="btn-primary" data-action="toast" data-msg="已授权并添加到存储挂载列表">授权登录并挂载</button>' +
        '</div>'
      );
    }

    const drives = [
      { name: '夸克网盘', sub: '支持 4K 原画流畅直链与快速刮削', icon: BRAND.quark },
      { name: '阿里云盘', sub: 'OpenList OAuth 官方安全授权', icon: BRAND.aliyun },
      { name: '百度网盘', sub: '支持原画目录直接索引播放', icon: BRAND.baidu },
      { name: '115 网盘', sub: '大容量片库首选，支持秒传归档', icon: BRAND.pan115 },
      { name: '123 云盘', sub: '高速不限速直链播放', icon: BRAND.pan123 },
      { name: 'OneDrive', sub: '个人版 Microsoft 账号授权', icon: BRAND.onedrive }
    ];

    return (
      h.renderSubHeader('添加存储源', '') +
      '<div style="padding:10px 0 26px;">' +
        '<div class="m3-group-title">本地与局域网存储</div>' +
        '<div class="m3-group">' +
          '<button class="m3-tile" data-action="toast" data-msg="打开手机本地文件夹选择器"><div class="m3-tile-ico">' + ico('folder', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">本地目录</div><div class="m3-tile-sub">导入手机相册/下载文件夹中的本地视频</div></div>' + ico('chevron', 16) + '</button>' +
          '<button class="m3-tile" data-action="toast" data-msg="配置 SMB 共享主机与凭据"><div class="m3-tile-ico">' + ico('server', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">SMB (Windows / 群晖 / 威联通 NAS)</div><div class="m3-tile-sub">局域网高速直连共享文件夹</div></div>' + ico('chevron', 16) + '</button>' +
          '<button class="m3-tile" data-action="toast" data-msg="配置 WebDAV 服务器地址"><div class="m3-tile-ico">' + ico('cloud', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">WebDAV / Alist</div><div class="m3-tile-sub">通过 HTTPS 或内网穿透访问远程目录</div></div>' + ico('chevron', 16) + '</button>' +
        '</div>' +
        '<div class="m3-group-title">云盘存储（点击体验挂载配置）</div>' +
        '<div class="m3-group">' +
          drives.map(function (d) {
            return (
              '<button class="m3-tile" data-action="pickAddMount" data-name="' + esc(d.name) + '" data-icon="' + esc(d.icon) + '">' +
                '<div class="drive-badge" style="width:36px;height:36px;"><img src="' + d.icon + '" style="width:24px;height:24px;"></div>' +
                '<div class="m3-tile-body"><div class="m3-tile-title">' + esc(d.name) + '</div><div class="m3-tile-sub">' + esc(d.sub) + '</div></div>' +
                ico('chevron', 16) +
              '</button>'
            );
          }).join('') +
        '</div>' +
      '</div>'
    );
  };

  // 25. scraper
  R['scraper'] = function (state) {
    return (
      h.renderSubHeader('刮削与元数据中心', '') +
      '<div style="padding:10px 0 24px;">' +
        '<div class="card-box">' +
          '<div style="display:flex;justify-content:space-between;align-items:center;">' +
            '<div style="font-size:15px;font-weight:800;">DSPLAY 官方元数据服务</div>' +
            '<span class="sync-pill">' + (state.scraperTested ? '连通正常 · 38ms' : '免配密钥直连') + '</span>' +
          '</div>' +
          '<div style="font-size:12px;color:var(--text-secondary);margin-top:6px;line-height:1.5;">TMDB、豆瓣评分、Bangumi 番剧与高清海报转发均由服务端统一加速提供，国内网络开箱即用。</div>' +
          '<div style="display:flex;gap:6px;margin-top:10px;">' +
            '<span class="spec-tag accent">TMDB 正常</span><span class="spec-tag accent">豆瓣正常</span><span class="spec-tag accent">Bangumi 正常</span>' +
          '</div>' +
          '<button class="mini-action-btn primary" style="width:100%;margin-top:12px;" data-action="setState" data-key="scraperTested" data-val="1">' + ico('refresh', 14) + '<span>' + (state.scraperTested ? '测速完成：已缓存 18,420 部影视资料' : '立即检测元数据连通性') + '</span></button>' +
        '</div>' +
        '<div class="m3-group">' +
          '<button class="m3-tile" data-action="cycleScraperLang"><div class="m3-tile-ico">' + ico('sparkle', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">首选元数据语言</div><div class="m3-tile-sub">优先拉取中文片名、海报与剧情简介</div></div><span class="m3-tile-val">' + esc(state.scraperLang) + '</span>' + ico('chevron', 16) + '</button>' +
          '<button class="m3-tile" data-action="goto" data-page="unmatched"><div class="m3-tile-ico">' + ico('warn', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">未匹配文件人工纠偏</div><div class="m3-tile-sub">3 个文件名待确认匹配</div></div>' + ico('chevron', 16) + '</button>' +
        '</div>' +
      '</div>'
    );
  };

  // 26. remote
  R['remote'] = function (state) {
    const tab = state.remoteTab || 'control';
    let body = '';
    if (tab === 'control') {
      body =
        '<div class="card-box">' +
          '<div style="font-size:11.5px;color:var(--accent);font-weight:700;">正在电视上播放</div>' +
          '<div style="font-size:17px;font-weight:800;margin-top:3px;">春日列车 · 第3集 迟来的信</div>' +
          '<div class="epg-bar" style="height:5px;margin-top:12px;"><i style="width:42%"></i></div>' +
          '<div style="display:flex;justify-content:space-between;font-size:11px;color:var(--text-muted);margin-top:5px;"><span>14:22</span><span>40:00</span></div>' +
          '<button class="mini-action-btn primary" style="width:100%;margin-top:10px;" data-action="toast" data-msg="已通知电视端跳过片头">' + ico('forward', 14) + '<span>一键跳过片头</span></button>' +
        '</div>' +
        '<div class="card-box" style="display:flex;align-items:center;justify-content:space-around;padding:16px 10px;">' +
          '<button class="icon-btn" style="width:42px;height:42px;" data-action="toast" data-msg="电视快退 10 秒">' + ico('prev', 18) + '</button>' +
          '<button style="width:62px;height:62px;border-radius:50%;background:var(--accent);color:var(--on-accent);display:inline-flex;align-items:center;justify-content:center;" data-action="toggle" data-key="remotePaused">' + ico(state.remotePaused ? 'play' : 'pause', 26) + '</button>' +
          '<button class="icon-btn" style="width:42px;height:42px;" data-action="toast" data-msg="电视快进 10 秒">' + ico('next', 18) + '</button>' +
        '</div>' +
        '<div class="card-box">' +
          '<div style="display:flex;align-items:center;gap:10px;">' +
            ico('volume', 17) +
            '<div class="epg-bar" style="flex:1;margin:0;height:6px;"><i style="width:68%"></i></div>' +
            '<span style="font-size:12px;font-weight:700;">68%</span>' +
          '</div>' +
          '<div style="display:flex;gap:8px;margin-top:12px;">' +
            '<button class="mini-action-btn" data-action="toast" data-msg="电视切换音轨/字幕">音轨/字幕</button>' +
            '<button class="mini-action-btn" data-action="toast" data-msg="电视切换 1.25x 倍速">倍速 1.0x</button>' +
            '<button class="mini-action-btn" style="color:var(--danger);" data-action="toast" data-msg="已结束电视端播放">停止播放</button>' +
          '</div>' +
        '</div>';
    } else if (tab === 'library') {
      body = '<div style="padding:4px 14px;"><div style="font-size:12px;color:var(--text-muted);margin-bottom:10px;">点击下方影片直接推送到客厅电视大屏播放</div>' +
        P.MOVIES.slice(0, 4).map(function (m) {
          return '<div class="media-row-card" style="margin-bottom:9px;" data-action="toast" data-msg="已推送《' + esc(m.title) + '》到客厅电视"><div class="media-row-thumb" style="width:52px;height:74px;"><img src="' + esc(m.poster) + '"></div><div class="media-row-info"><div class="media-row-title">' + esc(m.title) + '</div><div class="media-row-sub">' + esc(m.spec) + ' · ' + esc(m.source) + '</div></div><span class="mini-action-btn primary" style="flex:0 0 auto;align-self:center;">投屏播</span></div>';
        }).join('') +
      '</div>';
    } else {
      body = '<div style="padding:0 14px;">' +
        '<div style="display:flex;justify-content:center;margin-bottom:10px;">' +
          '<div class="seg-mini">' +
            '<button class="' + (!state.touchpadMode ? 'active' : '') + '" data-action="setState" data-key="touchpadMode" data-val="">五向按键</button>' +
            '<button class="' + (state.touchpadMode ? 'active' : '') + '" data-action="setState" data-key="touchpadMode" data-val="1">滑动触控板</button>' +
          '</div>' +
        '</div>' +
        (state.touchpadMode
          ? '<div class="touchpad-box" data-action="toast" data-msg="触控板轻点：确认选定">' + ico('sparkle', 26) + '<span style="font-size:13px;font-weight:700;">单手滑动切换焦点 · 轻点确认</span></div>'
          : '<div class="dpad-ring">' +
              '<button class="dpad-dir" style="top:10px;left:50%;transform:translateX(-50%);" data-action="toast" data-msg="方向：上">' + ico('chevronUp', 22) + '</button>' +
              '<button class="dpad-dir" style="bottom:10px;left:50%;transform:translateX(-50%);" data-action="toast" data-msg="方向：下">' + ico('chevronDown', 22) + '</button>' +
              '<button class="dpad-dir" style="left:10px;top:50%;transform:translateY(-50%);" data-action="toast" data-msg="方向：左">' + ico('back', 22) + '</button>' +
              '<button class="dpad-dir" style="right:10px;top:50%;transform:translateY(-50%);" data-action="toast" data-msg="方向：右">' + ico('chevron', 22) + '</button>' +
              '<button class="dpad-ok" data-action="toast" data-msg="已发送确认键 (OK)">确认</button>' +
            '</div>') +
        '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;margin-top:14px;">' +
          '<button class="btn-secondary" data-action="toast" data-msg="电视返回上一级">' + ico('back', 16) + '<span>返回</span></button>' +
          '<button class="btn-secondary" data-action="toast" data-msg="电视回到首页">' + ico('library', 16) + '<span>主页</span></button>' +
        '</div>' +
      '</div>';
    }

    return (
      h.renderSubHeader('手机遥控器', '<span class="sync-pill">客厅电视 · 6ms</span>') +
      '<div style="padding:10px 14px;">' +
        '<div class="seg-mini" style="width:100%;display:grid;grid-template-columns:repeat(3,1fr);">' +
          '<button class="' + (tab === 'control' ? 'active' : '') + '" style="padding:7px;" data-action="setState" data-key="remoteTab" data-val="control">播控</button>' +
          '<button class="' + (tab === 'library' ? 'active' : '') + '" style="padding:7px;" data-action="setState" data-key="remoteTab" data-val="library">选片推送</button>' +
          '<button class="' + (tab === 'dpad' ? 'active' : '') + '" style="padding:7px;" data-action="setState" data-key="remoteTab" data-val="dpad">方向键</button>' +
        '</div>' +
      '</div>' +
      body
    );
  };

  // 27. sub-settings (Appearance / Playback / Live Subtitle Preview)
  R['sub-settings'] = function (state) {
    const sub = state.subSettingTab || 'subtitle';
    let body = '';

    if (sub === 'subtitle') {
      const sz = Math.round(13 + (state.subSize - 28) * 0.35);
      const posStyle = state.subPos === '顶部' ? 'top:14px;' : 'bottom:14px;';
      const bgAlpha = (state.subBgAlpha / 100).toFixed(2);
      body =
        '<div class="sub-preview-box">' +
          '<img src="' + ART.ferry + '" alt="字幕实时预览">' +
          '<div class="sub-preview-text" style="' + posStyle + 'font-size:' + sz + 'px;color:' + esc(state.subColor) + ';background:rgba(0,0,0,' + bgAlpha + ');text-shadow:0 1px 3px rgba(0,0,0,0.95);font-weight:' + (state.subBold ? '800' : '500') + ';">' +
            '“下一班渡轮，会在雾散之前靠岸吗？”' +
          '</div>' +
        '</div>' +
        '<div class="m3-group">' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">字号大小 (' + state.subSize + ')</div><div style="display:flex;gap:6px;margin-top:8px;">' +
            [30, 38, 46].map(function (v) {
              return '<button class="chip' + (state.subSize === v ? ' active' : '') + '" style="padding:4px 12px;" data-action="setState" data-key="subSize" data-val="' + v + '">' + v + '</button>';
            }).join('') +
          '</div></div></div>' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">字幕颜色</div><div style="display:flex;gap:8px;margin-top:8px;">' +
            ['#ffffff', '#ffe066', '#8be9fd'].map(function (c) {
              return '<button style="width:26px;height:26px;border-radius:50%;background:' + c + ';border:2.5px solid ' + (state.subColor === c ? 'var(--accent)' : 'var(--outline-strong)') + ';" data-action="setState" data-key="subColor" data-val="' + c + '"></button>';
            }).join('') +
          '</div></div></div>' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">背景半透明底色 (' + state.subBgAlpha + '%)</div><div style="display:flex;gap:6px;margin-top:8px;">' +
            [0, 40, 75].map(function (a) {
              return '<button class="chip' + (state.subBgAlpha === a ? ' active' : '') + '" style="padding:4px 12px;" data-action="setState" data-key="subBgAlpha" data-val="' + a + '">' + a + '%</button>';
            }).join('') +
          '</div></div></div>' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">粗体显示</div></div>' + h.renderSwitch(state.subBold, 'toggle', 'subBold') + '</div>' +
        '</div>';
    } else if (sub === 'appearance') {
      const themes = [
        { id: 'dark', name: '影院深色', bg: '#0e1015', dot: '#ff7e57' },
        { id: 'oled', name: 'OLED 纯黑', bg: '#000000', dot: '#ff7e57' },
        { id: 'light', name: '清透浅色', bg: '#f3f5f8', dot: '#ef6337' }
      ];
      body =
        '<div class="m3-group-title">一键切换预览主题（实时同步外框）</div>' +
        '<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:8px;padding:0 14px 14px;">' +
          themes.map(function (th) {
            const on = state.theme === th.id;
            return '<button class="card-box" style="margin:0;padding:10px;text-align:center;border-color:' + (on ? 'var(--accent)' : 'var(--outline)') + ';" data-action="setTheme" data-theme="' + th.id + '"><div style="width:28px;height:28px;border-radius:50%;margin:0 auto 6px;background:' + th.bg + ';border:3px solid ' + th.dot + ';"></div><div style="font-size:12px;font-weight:700;">' + th.name + '</div></button>';
          }).join('') +
        '</div>' +
        '<div class="m3-group">' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">默认视图模式</div><div class="m3-tile-sub">三列海报墙 / 详情列表</div></div><span class="m3-tile-val">网格</span></div>' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">隐藏未看剧集的剧透内容</div><div class="m3-tile-sub">模糊未看分集缩略图与描述</div></div>' + h.renderSwitch(state.hideSpoilers, 'toggle', 'hideSpoilers') + '</div>' +
        '</div>';
    } else {
      body =
        '<div class="m3-group">' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">硬件解码加速</div><div class="m3-tile-sub">降低手机发热与耗电，推荐开启</div></div>' + h.renderSwitch(true, 'toast', '已开启硬件解码') + '</div>' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">HDR 动态范围匹配</div><div class="m3-tile-sub">播放杜比视界/HDR10 时自动提亮</div></div>' + h.renderSwitch(true, 'toast', '已开启 HDR 匹配') + '</div>' +
          '<div class="m3-tile"><div class="m3-tile-body"><div class="m3-tile-title">音频源码直通</div><div class="m3-tile-sub">外接回音壁或功放时启用</div></div>' + h.renderSwitch(false, 'toast', '已关闭音频直通') + '</div>' +
          '<button class="m3-tile" data-action="toast" data-msg="支持 Infuse / MX Player / VLC"><div class="m3-tile-body"><div class="m3-tile-title">外部播放器</div><div class="m3-tile-sub">当前关闭（使用内置 MPV 内核）</div></div>' + ico('chevron', 16) + '</button>' +
        '</div>';
    }

    return (
      h.renderSubHeader('播放与界面设置', '') +
      '<div style="padding:10px 14px 12px;">' +
        '<div class="seg-mini" style="width:100%;display:grid;grid-template-columns:repeat(3,1fr);">' +
          '<button class="' + (sub === 'subtitle' ? 'active' : '') + '" style="padding:7px;" data-action="setState" data-key="subSettingTab" data-val="subtitle">字幕样式</button>' +
          '<button class="' + (sub === 'appearance' ? 'active' : '') + '" style="padding:7px;" data-action="setState" data-key="subSettingTab" data-val="appearance">外观主题</button>' +
          '<button class="' + (sub === 'playback' ? 'active' : '') + '" style="padding:7px;" data-action="setState" data-key="subSettingTab" data-val="playback">视频播放</button>' +
        '</div>' +
      '</div>' +
      body
    );
  };

  // Secondary Sheets
  P.secondarySheets = {
    accountMenu: function (state) {
      return {
        title: state.loggedIn ? '小林 (lin) · 云同步已开启' : '当前为本地免登录模式',
        html:
          '<div class="m3-group" style="margin:0 0 12px;">' +
            '<button class="m3-tile" data-action="goto" data-page="auth-qr"><div class="m3-tile-ico">' + ico('scan', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">扫一扫授权电视/电脑登录</div></div></button>' +
            '<button class="m3-tile" data-action="goto" data-page="mounts"><div class="m3-tile-ico">' + ico('cloud', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">媒体源管理 (4 个挂载)</div></div></button>' +
            '<button class="m3-tile" data-action="goto" data-page="library-manage"><div class="m3-tile-ico">' + ico('library', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">管理影视库分类</div></div></button>' +
            '<button class="m3-tile" data-action="goto" data-page="remote"><div class="m3-tile-ico">' + ico('remote', 17) + '</div><div class="m3-tile-body"><div class="m3-tile-title">遥控器与局域网设备</div></div></button>' +
          '</div>' +
          (state.loggedIn
            ? '<button class="btn-secondary" style="color:var(--danger);border-color:rgba(255,98,98,0.4);" data-action="requestSignOut">退出当前云账号</button>'
            : '<button class="btn-primary" data-action="goto" data-page="auth-login">立即登录 DSPLAY 云账号</button>')
      };
    },
    syncInfo: function (state) {
      return {
        title: '账号与云端同步状态',
        html:
          '<div class="card-box" style="margin:0 0 12px;">' +
            '<div style="display:flex;align-items:center;gap:12px;">' +
              '<div class="avatar-btn" style="width:42px;height:42px;flex-shrink:0;"><img src="' + BRAND.defaultAvatar + '" alt="默认头像"></div>' +
              '<div>' +
                '<div style="font-size:14px;font-weight:800;">' + (state.loggedIn ? '小林 (lin) · 家庭影院节点' : '当前为本地免登录模式') + '</div>' +
                '<div style="font-size:11.5px;color:' + (state.loggedIn ? 'var(--good)' : 'var(--text-muted)') + ';margin-top:3px;">' + (state.loggedIn ? '云端已对齐 · 上次同步 16:17（328 部影片）' : '本地库模式 · 未登录云同步') + '</div>' +
              '</div>' +
            '</div>' +
            '<div style="font-size:11.5px;color:var(--text-secondary);margin-top:8px;">待同步个人观看记录：0 条 · 待同步媒体源：0 个</div>' +
          '</div>' +
          (state.loggedIn
            ? '<button class="btn-primary" style="margin-bottom:8px;" data-action="triggerSync">立即与云端对齐一次</button><button class="btn-secondary" style="color:var(--danger);border-color:rgba(255,98,98,0.4);" data-action="requestSignOut">退出当前云账号</button>'
            : '<button class="btn-primary" data-action="goto" data-page="auth-login">登录并恢复云端片库</button>')
      };
    },
    signOutConfirm: function () {
      return {
        title: '退出当前云账号',
        html:
          '<div class="card-box" style="margin:0 0 14px;border-color:rgba(255,98,98,0.35);background:var(--danger-soft);">' +
            '<div style="font-size:13.5px;font-weight:700;color:var(--text);">确定要退出当前云账号「小林」吗？</div>' +
            '<div style="font-size:12px;color:var(--text-secondary);margin-top:6px;line-height:1.5;">退出后将切换为本地模式，云端同步会暂停；本地挂载与下载缓存保留。</div>' +
          '</div>' +
          '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">' +
            '<button class="btn-secondary" data-action="closeSheet">取消</button>' +
            '<button class="btn-primary" style="background:var(--danger);color:#fff;" data-action="confirmSignOut">确认退出</button>' +
          '</div>'
      };
    },
    fullScanConfirm: function (state) {
      const mt = P.MOUNTS.find(function (m) { return m.id === state.pendingFullScanMountId; }) || P.MOUNTS[0];
      return {
        title: '确认全盘扫描',
        html:
          '<div class="card-box" style="margin:0 0 14px;">' +
            '<div style="font-size:13.5px;font-weight:700;">将对「' + esc(mt.name) + '」执行全盘扫描</div>' +
            '<div style="font-size:12px;color:var(--text-muted);margin-top:6px;line-height:1.5;">将遍历挂载目录「' + esc(mt.path) + '」并重新校验媒体文件与元数据匹配，网盘目录较大时耗时较长。</div>' +
          '</div>' +
          '<div style="display:grid;grid-template-columns:1fr 1fr;gap:10px;">' +
            '<button class="btn-secondary" data-action="closeSheet">取消</button>' +
            '<button class="btn-primary" data-action="confirmFullScan">开始全盘扫描</button>' +
          '</div>'
      };
    },
    serverLibPicker: function (state) {
      const srv = P.SERVERS.find(function (s) { return s.id === state.activeServerId; }) || P.SERVERS[0];
      return {
        title: srv.name + ' · 切换媒体库',
        html: '<div class="m3-group" style="margin:0;">' +
          srv.libraries.map(function (lib) {
            const on = state.activeServerLib === lib.name;
            return '<button class="m3-tile" data-action="pickServerLib" data-lib="' + esc(lib.name) + '"><div class="m3-tile-body"><div class="m3-tile-title">' + esc(lib.name) + '</div><div class="m3-tile-sub">' + lib.count + ' 部</div></div>' + (on ? ico('check', 16) : '') + '</button>';
          }).join('') +
        '</div>'
      };
    },
    liveLines: function (state) {
      const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];
      return {
        title: ch.name + ' · 选择直播线路',
        html: '<div class="m3-group" style="margin:0;">' +
          ch.lines.map(function (l, idx) {
            return '<button class="m3-tile" data-action="pickLiveLineAndPlay" data-idx="' + idx + '"><div class="m3-tile-body"><div class="m3-tile-title">' + esc(l) + '</div></div>' + (state.activeLineIdx === idx ? ico('check', 16) : '') + '</button>';
          }).join('') +
        '</div>'
      };
    },
    advancedSettings: function () {
      return {
        title: '高级选项与系统日志',
        html: '<div class="m3-group" style="margin:0;">' +
          '<button class="m3-tile" data-action="toast" data-msg="已导出完整配置备份 JSON"><div class="m3-tile-body"><div class="m3-tile-title">导出 / 导入配置备份</div></div>' + ico('chevron', 15) + '</button>' +
          '<button class="m3-tile" data-action="toast" data-msg="已清理 420 MB 海报图片缓存"><div class="m3-tile-body"><div class="m3-tile-title">清空图片缓存</div><div class="m3-tile-sub">当前占用 420 MB</div></div>' + ico('chevron', 15) + '</button>' +
          '<button class="m3-tile" data-action="toast" data-msg="已打开播放器诊断日志"><div class="m3-tile-body"><div class="m3-tile-title">查看调试日志</div></div>' + ico('chevron', 15) + '</button>' +
          '<button class="m3-tile" data-action="toast" data-msg="崩溃上报已开启"><div class="m3-tile-body"><div class="m3-tile-title">崩溃诊断上报</div></div>' + ico('check', 15) + '</button>' +
        '</div>'
      };
    }
  };

  Object.assign(P.screens = P.screens || {}, R);
})();
