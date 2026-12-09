/* ==========================================================================
   DSPLAY Desktop & TV UI Redesign (v3 CN) — State, Scaling, Motion & TV D-Pad
   ========================================================================== */
(function () {
  const P = window.TTWideProto;
  const ico = P.ico;
  const esc = P.helpers.esc;

  const state = {
    platform: 'desktop', // desktop | tv
    desktopPageId: 'd-home',
    tvPageId: 't-home',
    desktopHistory: [],
    tvHistory: [],
    theme: 'dark',       // dark | oled | light
    motionScale: '1',    // 1 | 3.3 | 0
    viewMode: 'single',  // single | compare | gallery
    inspectorCollapsed: false,
    navFilter: '',
    modal: null,
    toastMsg: '',

    // Shared app state
    loggedIn: true,
    syncing: false,
    showUnmatchedBanner: true,
    selectedMovieId: 'm1',
    selectedVersionIdx: 0,
    movieWatched: false,
    currentSeason: 1,
    currentEpNum: 3,
    epViewMode: 'card',
    hideSpoilers: false,
    danmakuOn: true,
    playerPaused: false,
    playerSpeed: '1.0x',
    playerZoom: '适应屏幕',
    iptvGroup: '全部',
    iptvQuery: '',
    activeChannelId: 'c1',
    activeLineIdx: 0,
    searchQuery: '山野',
    searchType: '全部',
    dlTab: 'queue',
    pausedDl: {},
    dlSpeedLimit: '不限速',
    scraperLang: '简体中文 (zh-CN)',
    subSize: 38,
    subColor: '#ffffff',
    subBgAlpha: 40,
    subBold: true,
    subPos: '底部',

    // Desktop-specific state
    dSidebarCollapsed: false,
    dAuthTab: 'qr',
    dHeroIdx: 0,
    dLibTab: '全部',
    dLibView: 'grid',
    dLibName: '全部媒体库 (562)',
    filterStatus: '全部',
    filterSource: '全部',
    musicPaused: false,
    musicTrackIdx: 0,
    dPlayerSheet: '',
    dMountTab: 'mounts',
    dSetCat: 'account',
    dSettingsQuery: '',
    dSettingsAnchor: 'set-account',
    dDefaultQuality: '原画直出',
    startFullscreen: false,
    hwDecode: true,
    hdrMatch: true,
    remoteHostOn: true,
    dSubScene: 'day',

    // TV-specific state
    tvNavExpanded: false,
    tvHomeFocusId: 'm1',
    tvLibCat: '全部',
    tvPlayerSheet: '',
    tvSearchQuery: '',
    tvSetCat: 'appearance',
    audioPassthrough: false,
    frameMatch: true,

    // Shared player overlay sheet state
    sheetDanmakuTab: 'display',
    playerAudioIdx: 0,
    playerSubIdx: 1,
    sheetAutoNext: true,
    sheetPerf: false
  };

  let toastTimer = null;

  function getPages() {
    return state.platform === 'tv' ? P.TV_PAGES : P.DESKTOP_PAGES;
  }

  function currentPageId() {
    return state.platform === 'tv' ? state.tvPageId : state.desktopPageId;
  }

  function setCurrentPageId(id) {
    if (state.platform === 'tv') {
      state.tvPageId = id;
    } else {
      state.desktopPageId = id;
    }
  }

  function currentHistory() {
    return state.platform === 'tv' ? state.tvHistory : state.desktopHistory;
  }

  function getPageMeta(id) {
    const pages = getPages();
    return pages.find(function (p) { return p.id === id; }) || pages[0];
  }

  function showToast(msg) {
    state.toastMsg = msg;
    renderDeviceOnly(false);
    clearTimeout(toastTimer);
    toastTimer = setTimeout(function () {
      state.toastMsg = '';
      const el = document.getElementById('wide-toast-el');
      if (el) el.remove();
    }, 2200);
  }

  function navigateTo(pageId, opts) {
    opts = opts || {};
    if (pageId && pageId.startsWith('t-') && state.platform !== 'tv') {
      state.platform = 'tv';
    } else if (pageId && pageId.startsWith('d-') && state.platform !== 'desktop') {
      state.platform = 'desktop';
    }
    const screens = state.platform === 'tv' ? P.tvScreens : P.desktopScreens;
    if (!screens[pageId]) return;
    const cur = currentPageId();
    if (cur !== pageId && !opts.noHistory) {
      currentHistory().push(cur);
    }
    setCurrentPageId(pageId);
    state.modal = null;
    state.dPlayerSheet = '';
    state.tvPlayerSheet = '';
    if (state.viewMode === 'gallery' && opts.exitGallery) {
      state.viewMode = 'single';
    }
    renderAll(true);
  }

  function navigateBack() {
    if (state.modal) {
      state.modal = null;
      renderDeviceOnly(false);
      return;
    }
    if (state.dPlayerSheet) {
      state.dPlayerSheet = '';
      renderDeviceOnly(false);
      return;
    }
    if (state.tvPlayerSheet) {
      state.tvPlayerSheet = '';
      renderDeviceOnly(false);
      return;
    }
    const hist = currentHistory();
    if (hist.length > 0) {
      setCurrentPageId(hist.pop());
      renderAll(true);
      return;
    }
    const homeId = state.platform === 'tv' ? 't-home' : 'd-home';
    if (currentPageId() !== homeId) {
      setCurrentPageId(homeId);
      renderAll(true);
    } else {
      showToast('已在当前端首页');
    }
  }

  function buildDeviceMarkup(pageId, interactive, animatePage) {
    const isTv = state.platform === 'tv';
    const meta = getPageMeta(pageId);
    const renderer = isTv ? P.tvScreens[pageId] : P.desktopScreens[pageId];
    const rawHtml = renderer ? renderer(state) : '<div style="padding:40px;">页面未定义</div>';

    let contentHtml = rawHtml;
    if (meta.shell === 'desktop') {
      contentHtml = P.renderDesktopShell(state, meta, rawHtml);
    } else if (meta.shell === 'tv') {
      contentHtml = P.renderTvShell(state, meta, rawHtml);
    }

    let modalHtml = '';
    if (interactive && state.modal && P.desktopModals[state.modal]) {
      const m = P.desktopModals[state.modal](state);
      modalHtml =
        '<div class="wide-modal-backdrop" data-action="backdropClose">' +
          '<div class="wide-modal">' +
            '<div class="wide-modal-hdr"><span>' + esc(m.title) + '</span><button class="d-icon-btn sm" data-action="closeModal">' + ico('close', 14) + '</button></div>' +
            '<div class="wide-modal-body">' + m.html + '</div>' +
          '</div>' +
        '</div>';
    }

    const toastHtml = interactive && state.toastMsg
      ? '<div class="wide-toast" id="wide-toast-el">' + esc(state.toastMsg) + '</div>'
      : '';

    return (
      '<div class="device-frame ' + (isTv ? 'tv' : 'desktop') + '" data-theme="' + esc(state.theme) + '" data-motion="' + esc(state.motionScale) + '">' +
        '<div class="' + (animatePage ? 'anim-enter' : '') + '" style="width:100%;height:100%;">' +
          contentHtml +
        '</div>' +
        modalHtml +
        toastHtml +
      '</div>'
    );
  }

  function renderSidebar() {
    const pages = getPages();
    const q = (state.navFilter || '').trim().toLowerCase();
    const groups = [];
    const map = {};
    pages.forEach(function (p, idx) {
      if (q) {
        const hay = (p.shortTitle + ' ' + p.title + ' ' + p.codeFile).toLowerCase();
        if (!hay.includes(q)) return;
      }
      if (!map[p.group]) {
        map[p.group] = { name: p.groupName, items: [] };
        groups.push(map[p.group]);
      }
      map[p.group].items.push({ page: p, num: idx + 1 });
    });

    const curId = currentPageId();
    const container = document.getElementById('wb-nav-list');
    if (!groups.length) {
      container.innerHTML = '<div style="padding:22px 10px;text-align:center;font-size:12px;color:var(--wb-muted);">没有匹配「' + esc(state.navFilter) + '」的页面</div>';
      return;
    }

    container.innerHTML = groups.map(function (g) {
      return (
        '<div class="wb-nav-group">' +
          '<div class="wb-nav-group-hdr"><span>' + esc(g.name) + '</span><span>' + g.items.length + '</span></div>' +
          g.items.map(function (entry) {
            const p = entry.page;
            const active = p.id === curId;
            return (
              '<button type="button" class="wb-nav-item' + (active ? ' active' : '') + '" data-action="navPage" data-page="' + p.id + '" data-exit-gallery="1">' +
                '<span class="wb-nav-num">' + entry.num + '</span>' +
                '<span style="flex:1;overflow:hidden;text-overflow:ellipsis;white-space:nowrap;">' + esc(p.shortTitle) + '</span>' +
                (p.shell === 'bare' ? '<span class="wb-nav-tag">全屏</span>' : '') +
              '</button>'
            );
          }).join('') +
        '</div>'
      );
    }).join('');
  }

  function renderInspector() {
    const pages = getPages();
    const curId = currentPageId();
    const idx = pages.findIndex(function (p) { return p.id === curId; });
    const meta = pages[idx] || pages[0];
    const isTv = state.platform === 'tv';

    document.getElementById('wb-insp-body').innerHTML =
      '<div class="wb-insp-badges">' +
        '<span class="wb-badge accent">第 ' + (idx + 1) + ' / ' + pages.length + ' 页</span>' +
        '<span class="wb-badge good">' + (isTv ? 'TV 1280×720 (10-foot)' : 'Desktop 1280×760') + '</span>' +
        '<span class="wb-badge">底层逻辑不变</span>' +
      '</div>' +
      '<h2 class="wb-insp-title">' + esc(meta.title) + '</h2>' +
      '<div class="wb-insp-file">' + esc(meta.codeFile) + '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>逻辑与复用说明</h4>' +
        '<ul class="wb-insp-list"><li>' + esc(meta.logicNote) + '</li></ul>' +
      '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>现版实机痛点</h4>' +
        '<ul class="wb-insp-list pain">' + meta.painPoints.map(function (t) { return '<li>' + esc(t) + '</li>'; }).join('') + '</ul>' +
      '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>中式易用性优化方案</h4>' +
        '<ul class="wb-insp-list improve">' + meta.improvements.map(function (t) { return '<li>' + esc(t) + '</li>'; }).join('') + '</ul>' +
      '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>本页可交互体验</h4>' +
        '<ul class="wb-insp-list try">' + meta.interactions.map(function (t) { return '<li>' + esc(t) + '</li>'; }).join('') + '</ul>' +
      '</div>' +
      '<div class="wb-insp-sec">' +
        '<h4>Pad 平板断点映射</h4>' +
        '<ul class="wb-insp-list pad"><li>' + esc(meta.padNote) + '</li></ul>' +
      '</div>';

    document.getElementById('wb-prev-btn').disabled = idx <= 0;
    document.getElementById('wb-next-btn').disabled = idx >= pages.length - 1;
    document.getElementById('wb-crumb').innerHTML =
      '<span class="muted">' + (isTv ? '电视端 TV' : '桌面端 Desktop') + '</span>' +
      '<span class="muted">/</span>' +
      '<span class="muted">' + esc(meta.groupName) + '</span>' +
      '<span class="muted">/</span>' +
      '<span class="cur">' + esc(meta.shortTitle) + '</span>';
  }

  function applyDeviceScale() {
    const canvas = document.getElementById('wb-canvas');
    if (!canvas) return;
    const isTv = state.platform === 'tv';
    const natW = 1280;
    const natH = isTv ? 720 : 760;

    if (state.viewMode === 'compare') {
      const availW = Math.max(360, canvas.clientWidth - 48);
      const availH = Math.max(200, (canvas.clientHeight - 118) / 2);
      const scale = Math.min(1, availW / natW, availH / natH);
      const w = Math.round(natW * scale);
      const h = Math.round(natH * scale);
      const beforeEl = canvas.querySelector('.before-wide-frame');
      if (beforeEl) {
        beforeEl.style.width = w + 'px';
        beforeEl.style.height = h + 'px';
      }
      const wrap = canvas.querySelector('.device-scaler-wrap');
      const scaler = canvas.querySelector('.device-scaler');
      if (wrap && scaler) {
        wrap.style.width = w + 'px';
        wrap.style.height = h + 'px';
        scaler.style.width = natW + 'px';
        scaler.style.height = natH + 'px';
        scaler.style.transform = 'scale(' + scale.toFixed(4) + ')';
      }
      return;
    }

    const wrap = canvas.querySelector('.device-scaler-wrap');
    const scaler = canvas.querySelector('.device-scaler');
    if (!wrap || !scaler) return;
    const availW = Math.max(360, canvas.clientWidth - 40);
    const availH = Math.max(240, canvas.clientHeight - 40);
    const scale = Math.min(1, availW / natW, availH / natH);
    wrap.style.width = Math.round(natW * scale) + 'px';
    wrap.style.height = Math.round(natH * scale) + 'px';
    scaler.style.width = natW + 'px';
    scaler.style.height = natH + 'px';
    scaler.style.transform = 'scale(' + scale.toFixed(4) + ')';
  }

  function renderStage(animatePage) {
    const canvas = document.getElementById('wb-canvas');
    const curId = currentPageId();
    const meta = getPageMeta(curId);
    canvas.className = 'wb-canvas';

    if (state.viewMode === 'single') {
      canvas.innerHTML =
        '<div class="device-scaler-wrap">' +
          '<div class="device-scaler">' + buildDeviceMarkup(curId, true, animatePage) + '</div>' +
        '</div>';
      applyDeviceScale();
      bindDesktopScrollSpy();
    } else if (state.viewMode === 'compare') {
      canvas.classList.add('compare-mode');
      canvas.innerHTML =
        '<div class="compare-stack">' +
          '<div class="compare-col">' +
            '<span class="compare-label">现版实机截图（重构前）</span>' +
            '<div class="before-wide-frame"><img src="' + esc(meta.beforeImg) + '" alt="现版实机截图"></div>' +
          '</div>' +
          '<div class="compare-col">' +
            '<span class="compare-label new">新版中式优化（可交互）</span>' +
            '<div class="device-scaler-wrap"><div class="device-scaler">' + buildDeviceMarkup(curId, true, animatePage) + '</div></div>' +
          '</div>' +
        '</div>';
      applyDeviceScale();
      bindDesktopScrollSpy();
    } else {
      canvas.classList.add('gallery-mode');
      const pages = getPages();
      const groups = [];
      const map = {};
      pages.forEach(function (p, idx) {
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
                  return (
                    '<div role="button" tabindex="0" class="gallery-card' + (p.id === curId ? ' active' : '') + '" data-action="navPage" data-page="' + p.id + '" data-exit-gallery="1">' +
                      '<div class="gallery-thumb-stage">' +
                        '<div class="gallery-scale-box">' + buildDeviceMarkup(p.id, false, false) + '</div>' +
                      '</div>' +
                      '<div>' +
                        '<div class="gallery-card-title"><span>' + entry.num + '. ' + esc(p.shortTitle) + '</span>' + (p.shell === 'bare' ? '<span class="wb-nav-tag">全屏</span>' : '') + '</div>' +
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

  function bindDesktopScrollSpy() {
    if (state.platform !== 'desktop' || currentPageId() !== 'd-settings') return;
    const scroller = document.getElementById('stage-scroll-body');
    if (!scroller || scroller._spyBound) return;
    scroller._spyBound = true;
    let rafId = 0;
    scroller.addEventListener('scroll', function () {
      if (rafId) return;
      rafId = requestAnimationFrame(function () {
        rafId = 0;
        if (currentPageId() !== 'd-settings') return;
        const secs = Array.from(document.querySelectorAll('#wb-canvas .d-set-sec'));
        if (!secs.length) return;
        const scTop = scroller.getBoundingClientRect().top + 28;
        let currentId = secs[0].id;
        const atBottom = scroller.scrollTop + scroller.clientHeight >= scroller.scrollHeight - 6;
        if (atBottom) {
          currentId = secs[secs.length - 1].id;
        } else {
          for (let i = 0; i < secs.length; i++) {
            if (secs[i].getBoundingClientRect().top - scTop <= 0) {
              currentId = secs[i].id;
            }
          }
        }
        if (state.dSettingsAnchor !== currentId) {
          state.dSettingsAnchor = currentId;
          document.querySelectorAll('#wb-canvas .d-set-anchor').forEach(function (btn) {
            btn.classList.toggle('active', btn.getAttribute('data-target') === currentId && !btn.classList.contains('dimmed'));
          });
        }
      });
    }, { passive: true });
  }

  function renderDeviceOnly(animatePage) {
    if (state.viewMode === 'gallery') {
      renderStage(false);
      return;
    }
    const scaler = document.querySelector('#wb-canvas .device-scaler');
    if (!scaler) {
      renderStage(animatePage);
      return;
    }
    const scroller = document.getElementById('stage-scroll-body');
    const prevTop = scroller ? scroller.scrollTop : 0;
    scaler.innerHTML = buildDeviceMarkup(currentPageId(), true, !!animatePage);
    applyDeviceScale();
    const nextScroller = document.getElementById('stage-scroll-body');
    if (nextScroller && prevTop) nextScroller.scrollTop = prevTop;
    bindDesktopScrollSpy();
  }

  function syncToolbarSegs() {
    document.querySelectorAll('[data-platform-btn]').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-platform-btn') === state.platform);
    });
    document.querySelectorAll('[data-view-btn]').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-view-btn') === state.viewMode);
    });
    document.querySelectorAll('[data-theme-btn]').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-theme-btn') === state.theme);
    });
    document.querySelectorAll('[data-motion-btn]').forEach(function (b) {
      b.classList.toggle('active', b.getAttribute('data-motion-btn') === String(state.motionScale));
    });
    const appEl = document.getElementById('wb-app');
    if (appEl) {
      appEl.classList.toggle('insp-collapsed', !!state.inspectorCollapsed);
      appEl.setAttribute('data-motion', String(state.motionScale));
    }
    const inspBtn = document.getElementById('wb-toggle-insp');
    if (inspBtn) inspBtn.textContent = state.inspectorCollapsed ? '展开说明' : '收起说明';
    const tvHint = document.getElementById('wb-tv-hint');
    if (tvHint) tvHint.style.display = state.platform === 'tv' ? 'inline-flex' : 'none';
    const themeHint = document.getElementById('wb-theme-hint');
    if (themeHint) themeHint.textContent = state.platform === 'tv' ? 'TV 推荐 OLED 纯黑' : '全端统一 #FF7E57';
  }

  function renderAll(animatePage) {
    syncToolbarSegs();
    renderSidebar();
    renderInspector();
    renderStage(!!animatePage);
  }

  // Event delegation
  document.addEventListener('click', function (e) {
    const el = e.target.closest('[data-action]');
    if (!el) return;
    if (el.getAttribute('data-action') === 'backdropClose' && e.target !== el) return;
    const act = el.getAttribute('data-action');

    if (act === 'goto' || act === 'navPage') {
      navigateTo(el.getAttribute('data-page'), {
        noHistory: act === 'navPage',
        exitGallery: el.getAttribute('data-exit-gallery') === '1'
      });
      return;
    }
    if (act === 'back') {
      navigateBack();
      return;
    }
    if (act === 'toast') {
      e.stopPropagation();
      showToast(el.getAttribute('data-msg') || '操作成功');
      return;
    }
    if (act === 'toggle') {
      e.stopPropagation();
      const k = el.getAttribute('data-key');
      const va = el.getAttribute('data-val-a');
      const vb = el.getAttribute('data-val-b');
      if (va !== null && vb !== null) {
        state[k] = state[k] === va ? vb : va;
      } else {
        state[k] = !state[k];
      }
      renderDeviceOnly(false);
      return;
    }
    if (act === 'setState') {
      e.stopPropagation();
      const k = el.getAttribute('data-key');
      const v = el.getAttribute('data-val');
      const numKeys = ['currentSeason', 'subSize', 'subBgAlpha', 'dHeroIdx', 'musicTrackIdx', 'selectedVersionIdx', 'playerAudioIdx', 'playerSubIdx'];
      state[k] = (v !== '' && !isNaN(Number(v)) && numKeys.includes(k)) ? Number(v) : v;
      renderDeviceOnly(false);
      return;
    }
    if (act === 'setTheme') {
      state.theme = el.getAttribute('data-theme-val') || el.getAttribute('data-theme');
      renderAll(false);
      return;
    }
    if (act === 'setMotion') {
      state.motionScale = el.getAttribute('data-val') || '1';
      renderAll(false);
      showToast(state.motionScale === '0' ? '已关闭动效（低端 TV 性能模式）' : '已恢复正常动效');
      return;
    }
    if (act === 'doLogin') {
      state.loggedIn = true;
      navigateTo(state.platform === 'tv' ? 't-home' : 'd-home');
      showToast('登录成功，已同步云端片库与观看进度');
      return;
    }
    if (act === 'enterLocal') {
      state.loggedIn = false;
      navigateTo(state.platform === 'tv' ? 't-home' : 'd-home');
      showToast('已进入本地免登录媒体库');
      return;
    }
    if (act === 'toggleLogin') {
      state.loggedIn = !state.loggedIn;
      state.modal = null;
      renderDeviceOnly(false);
      showToast(state.loggedIn ? '已登录小林 (lin)' : '已切换为本地免登录模式');
      return;
    }
    if (act === 'triggerSync') {
      if (state.syncing) return;
      state.syncing = true;
      state.modal = null;
      renderDeviceOnly(false);
      setTimeout(function () {
        state.syncing = false;
        renderDeviceOnly(false);
        showToast('云端片库增量同步完成');
      }, 850);
      return;
    }
    if (act === 'openMedia') {
      state.selectedMovieId = el.getAttribute('data-id') || 'm1';
      navigateTo(el.getAttribute('data-page') || (state.platform === 'tv' ? 't-movie' : 'd-movie'));
      return;
    }
    if (act === 'openModal') {
      state.modal = el.getAttribute('data-modal');
      renderDeviceOnly(false);
      return;
    }
    if (act === 'closeModal' || act === 'backdropClose') {
      state.modal = null;
      renderDeviceOnly(false);
      return;
    }
    if (act === 'pickEpisode') {
      state.currentEpNum = Number(el.getAttribute('data-ep') || 1);
      renderDeviceOnly(false);
      showToast('已定位到第 ' + state.currentEpNum + ' 集');
      return;
    }
    if (act === 'pickEpisodeAndPlayTv') {
      state.currentEpNum = Number(el.getAttribute('data-ep') || 1);
      navigateTo('t-player');
      return;
    }
    if (act === 'openPlayerSheet') {
      const s = el.getAttribute('data-sheet');
      if (state.platform === 'tv') {
        state.tvPlayerSheet = state.tvPlayerSheet === s ? '' : s;
      } else {
        state.dPlayerSheet = state.dPlayerSheet === s ? '' : s;
      }
      renderDeviceOnly(false);
      return;
    }
    if (act === 'closePlayerSheet' || (act === 'closePlayerSheetBackdrop' && e.target === el)) {
      state.dPlayerSheet = '';
      state.tvPlayerSheet = '';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'cyclePlayerSpeed') {
      const sp = ['0.75x', '1.0x', '1.25x', '1.5x', '2.0x'];
      state.playerSpeed = sp[(sp.indexOf(state.playerSpeed) + 1) % sp.length];
      renderDeviceOnly(false);
      return;
    }
    if (act === 'cyclePlayerZoom') {
      const zs = ['适应屏幕', '铺满屏幕', '16:9'];
      state.playerZoom = zs[(zs.indexOf(state.playerZoom) + 1) % zs.length];
      renderDeviceOnly(false);
      return;
    }
    if (act === 'pickLiveLineInPlayer') {
      state.activeLineIdx = Number(el.getAttribute('data-idx') || 0);
      state.dPlayerSheet = '';
      state.tvPlayerSheet = '';
      renderDeviceOnly(false);
      showToast('已切换直播线路');
      return;
    }
    if (act === 'playLiveDesktop') {
      state.activeChannelId = el.getAttribute('data-id');
      navigateTo('d-player');
      return;
    }
    if (act === 'playLiveTv') {
      state.activeChannelId = el.getAttribute('data-id');
      navigateTo('t-live-player');
      return;
    }
    if (act === 'openLiveLines') {
      e.stopPropagation();
      state.activeChannelId = el.getAttribute('data-id');
      state.modal = 'liveLines';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'pickLiveLineDesktop') {
      state.activeLineIdx = Number(el.getAttribute('data-idx') || 0);
      state.modal = null;
      renderDeviceOnly(false);
      showToast('已切换直播线路');
      return;
    }
    if (act === 'toggleFavChannel') {
      e.stopPropagation();
      const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === el.getAttribute('data-id'); });
      if (ch) {
        ch.fav = !ch.fav;
        renderDeviceOnly(false);
        showToast(ch.fav ? '已收藏 ' + ch.name : '已取消收藏');
      }
      return;
    }
    if (act === 'pickLiveChannel') {
      state.activeChannelId = el.getAttribute('data-id');
      state.tvPlayerSheet = '';
      state.dPlayerSheet = '';
      renderDeviceOnly(false);
      showToast('已切换频道');
      return;
    }
    if (act === 'cycleLiveLine') {
      const ch = P.IPTV_CHANNELS.find(function (c) { return c.id === state.activeChannelId; }) || P.IPTV_CHANNELS[0];
      state.activeLineIdx = (state.activeLineIdx + 1) % ch.lines.length;
      renderDeviceOnly(false);
      showToast('已切换线路：' + ch.lines[state.activeLineIdx]);
      return;
    }
    if (act === 'clearIptvSearch') {
      state.iptvQuery = '';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'resetIptvFilter') {
      state.iptvQuery = '';
      state.iptvGroup = '全部';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'fillSearch') {
      state.searchQuery = el.getAttribute('data-q') || '';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'clearSearch') {
      state.searchQuery = '';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'toggleDlPause') {
      const id = el.getAttribute('data-id');
      state.pausedDl[id] = !state.pausedDl[id];
      renderDeviceOnly(false);
      return;
    }
    if (act === 'cycleScraperLang') {
      const langs = ['简体中文 (zh-CN)', '繁體中文 (zh-TW)', '日本語 (ja-JP)', 'English (en-US)'];
      state.scraperLang = langs[(langs.indexOf(state.scraperLang) + 1) % langs.length];
      renderDeviceOnly(false);
      return;
    }
    if (act === 'focusTvHomeItem') {
      const id = el.getAttribute('data-id');
      if (state.tvHomeFocusId === id) {
        state.selectedMovieId = id;
        navigateTo(el.getAttribute('data-page') || 't-movie');
      } else {
        state.tvHomeFocusId = id;
        renderDeviceOnly(false);
      }
      return;
    }
    if (act === 'cycleTvVersion') {
      const m = P.MOVIES.find(function (x) { return x.id === state.selectedMovieId; }) || P.MOVIES[0];
      const len = (m.versions || P.MOVIES[0].versions).length;
      state.selectedVersionIdx = (state.selectedVersionIdx + 1) % len;
      renderDeviceOnly(false);
      showToast('已切换片源版本');
      return;
    }
    if (act === 'tvTypeKey') {
      state.tvSearchQuery = (state.tvSearchQuery || '') + (el.getAttribute('data-key') || '');
      renderDeviceOnly(false);
      return;
    }
    if (act === 'tvBackspace') {
      state.tvSearchQuery = (state.tvSearchQuery || '').slice(0, -1);
      renderDeviceOnly(false);
    }
    if (act === 'clearSettingsFilter') {
      state.dSettingsQuery = '';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'scrollSettingsAnchor') {
      const target = el.getAttribute('data-target');
      if (!target) return;
      state.dSettingsAnchor = target;
      document.querySelectorAll('#wb-canvas .d-set-anchor').forEach(function (btn) {
        btn.classList.toggle('active', btn.getAttribute('data-target') === target && !btn.classList.contains('dimmed'));
      });
      const sec = document.getElementById(target);
      if (sec) sec.scrollIntoView({ behavior: 'smooth', block: 'start' });
      return;
    }
    if (act === 'dismissUnmatchedBanner') {
      state.showUnmatchedBanner = false;
      renderDeviceOnly(false);
      showToast('已隐藏首页未匹配提示，可在「片源与服务器」随时处理');
      return;
    }
    if (act === 'resetLibFilter') {
      state.filterSource = '全部';
      state.filterStatus = '全部';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'resetSearchType') {
      state.searchType = '全部';
      renderDeviceOnly(false);
      return;
    }
    if (act === 'cycleDlSpeedLimit') {
      const limits = ['不限速', '20 MB/s', '10 MB/s'];
      const cur = state.dlSpeedLimit || '不限速';
      state.dlSpeedLimit = limits[(limits.indexOf(cur) + 1) % limits.length];
      renderDeviceOnly(false);
      showToast('下载限速已设为：' + state.dlSpeedLimit);
      return;
    }
    if (act === 'resetSubtitleStyle') {
      state.subSize = 38;
      state.subColor = '#ffffff';
      state.subPos = '底部';
      state.subBgAlpha = 40;
      state.subBold = true;
      renderDeviceOnly(false);
      showToast('已恢复默认字幕样式');
    }
  });

  // Input bindings inside device
  document.addEventListener('input', function (e) {
    const act = e.target.getAttribute('data-action');
    if (act === 'searchInput') {
      state.searchQuery = e.target.value;
      const pos = e.target.selectionStart;
      renderDeviceOnly(false);
      const inp = document.querySelector('#wb-canvas [data-action="searchInput"]');
      if (inp) { inp.focus(); inp.setSelectionRange(pos, pos); }
    } else if (act === 'iptvSearch') {
      state.iptvQuery = e.target.value;
      const pos = e.target.selectionStart;
      renderDeviceOnly(false);
      const inp = document.querySelector('#wb-canvas [data-action="iptvSearch"]');
      if (inp) { inp.focus(); inp.setSelectionRange(pos, pos); }
    } else if (act === 'settingsFilter') {
      state.dSettingsQuery = e.target.value;
      const pos = e.target.selectionStart;
      renderDeviceOnly(false);
      const inp = document.querySelector('#wb-canvas [data-action="settingsFilter"]');
      if (inp) { inp.focus(); inp.setSelectionRange(pos, pos); }
    }
  });

  // TV D-Pad Spatial Navigation Simulator & Global Shortcuts / Esc Close
  document.addEventListener('keydown', function (e) {
    if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k' && state.platform === 'desktop' && state.viewMode !== 'gallery') {
      e.preventDefault();
      state.modal = null;
      if (currentPageId() !== 'd-search') navigateTo('d-search');
      const inp = document.querySelector('#wb-canvas [data-action="searchInput"]');
      if (inp) inp.focus();
      return;
    }

    if (document.activeElement && (document.activeElement.tagName === 'INPUT' || document.activeElement.tagName === 'TEXTAREA')) return;

    if ((e.key === 'Enter' || e.key === ' ') && document.activeElement) {
      const activeEl = document.activeElement;
      if (activeEl.closest && activeEl.closest('#wb-canvas') && activeEl.getAttribute('role') === 'button' && activeEl.hasAttribute('data-action') && activeEl.tagName !== 'BUTTON') {
        e.preventDefault();
        activeEl.click();
        return;
      }
    }

    if (e.key === 'Escape' && (state.modal || state.dPlayerSheet || state.tvPlayerSheet)) {
      e.preventDefault();
      state.modal = null;
      state.dPlayerSheet = '';
      state.tvPlayerSheet = '';
      renderDeviceOnly(false);
      return;
    }

    if (state.platform !== 'tv' || state.viewMode === 'gallery' || state.modal) return;

    if (e.key === 'Escape') {
      e.preventDefault();
      navigateBack();
      return;
    }

    const focusables = Array.from(document.querySelectorAll('#wb-canvas [data-tv-focus]'));
    if (!focusables.length) return;
    let cur = document.querySelector('#wb-canvas .tv-focused');
    if (!cur || !focusables.includes(cur)) cur = focusables[0];

    if (e.key === 'Enter') {
      e.preventDefault();
      cur.click();
      return;
    }

    const dirMap = { ArrowUp: [0, -1], ArrowDown: [0, 1], ArrowLeft: [-1, 0], ArrowRight: [1, 0] };
    const dir = dirMap[e.key];
    if (!dir) return;
    e.preventDefault();

    const r0 = cur.getBoundingClientRect();
    const cx0 = r0.left + r0.width / 2;
    const cy0 = r0.top + r0.height / 2;
    let best = null;
    let bestScore = Infinity;

    focusables.forEach(function (cand) {
      if (cand === cur) return;
      const r = cand.getBoundingClientRect();
      if (r.width === 0 || r.height === 0) return;
      const dx = (r.left + r.width / 2) - cx0;
      const dy = (r.top + r.height / 2) - cy0;
      const primary = dx * dir[0] + dy * dir[1];
      if (primary <= 6) return;
      const cross = Math.abs(dx * dir[1] + dy * dir[0]);
      const score = primary + cross * 2.2;
      if (score < bestScore) {
        bestScore = score;
        best = cand;
      }
    });

    if (best) {
      cur.classList.remove('tv-focused');
      best.classList.add('tv-focused');
      const tvId = best.getAttribute('data-tv-id');
      if (currentPageId() === 't-home' && tvId) {
        state.tvHomeFocusId = tvId;
        renderDeviceOnly(false);
      }
    }
  });

  // Workbench toolbar wiring
  document.addEventListener('DOMContentLoaded', function () {
    document.querySelectorAll('[data-platform-btn]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.platform = btn.getAttribute('data-platform-btn');
        state.modal = null;
        renderAll(true);
      });
    });

    document.querySelectorAll('[data-view-btn]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.viewMode = btn.getAttribute('data-view-btn');
        renderAll(false);
      });
    });

    document.querySelectorAll('[data-theme-btn]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.theme = btn.getAttribute('data-theme-btn');
        renderAll(false);
      });
    });

    document.querySelectorAll('[data-motion-btn]').forEach(function (btn) {
      btn.addEventListener('click', function () {
        state.motionScale = btn.getAttribute('data-motion-btn');
        renderAll(false);
      });
    });

    document.getElementById('wb-toggle-insp').addEventListener('click', function () {
      state.inspectorCollapsed = !state.inspectorCollapsed;
      syncToolbarSegs();
      applyDeviceScale();
    });

    const canvasEl = document.getElementById('wb-canvas');
    if (window.ResizeObserver && canvasEl) {
      new ResizeObserver(function () {
        applyDeviceScale();
      }).observe(canvasEl);
    }

    document.getElementById('wb-home-btn').addEventListener('click', function () {
      navigateTo(state.platform === 'tv' ? 't-home' : 'd-home', { exitGallery: true });
    });

    document.getElementById('wb-nav-filter').addEventListener('input', function (e) {
      state.navFilter = e.target.value;
      renderSidebar();
    });

    document.getElementById('wb-prev-btn').addEventListener('click', function () {
      const pages = getPages();
      const idx = pages.findIndex(function (p) { return p.id === currentPageId(); });
      if (idx > 0) navigateTo(pages[idx - 1].id, { noHistory: true, exitGallery: true });
    });

    document.getElementById('wb-next-btn').addEventListener('click', function () {
      const pages = getPages();
      const idx = pages.findIndex(function (p) { return p.id === currentPageId(); });
      if (idx >= 0 && idx < pages.length - 1) navigateTo(pages[idx + 1].id, { noHistory: true, exitGallery: true });
    });

    window.addEventListener('resize', applyDeviceScale);
    renderAll(true);
  });
})();
