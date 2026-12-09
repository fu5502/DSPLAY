/* ==========================================================================
   DSPLAY Desktop & TV UI Redesign (v3 CN) — Icons, Shared Domain Data & 26 Pages
   ========================================================================== */
(function () {
  window.TTWideProto = window.TTWideProto || {};

  const ICO = {
    home: '<path d="m3 10.5 9-7 9 7"/><path d="M5 9.5V20a1 1 0 0 0 1 1h4v-6h4v6h4a1 1 0 0 0 1-1V9.5"/>',
    library: '<path d="M4 6a2 2 0 0 1 2-2h12a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H6a2 2 0 0 1-2-2V6Z"/><path d="m10 9 5 3-5 3V9Z"/>',
    server: '<rect x="3" y="4" width="18" height="7" rx="2"/><rect x="3" y="13" width="18" height="7" rx="2"/><circle cx="7" cy="7.5" r="1"/><circle cx="7" cy="16.5" r="1"/>',
    tv: '<rect x="2" y="6" width="20" height="13" rx="2.5"/><path d="M8 21h8M12 19v2"/><path d="m10 10 5 2.5-5 2.5v-5Z"/>',
    search: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.8-3.8"/>',
    settings: '<circle cx="12" cy="12" r="3"/><path d="M19.4 15a1.65 1.65 0 0 0 .33 1.82l.06.06a2 2 0 1 1-2.83 2.83l-.06-.06a1.65 1.65 0 0 0-1.82-.33 1.65 1.65 0 0 0-1 1.51V21a2 2 0 0 1-4 0v-.09a1.65 1.65 0 0 0-1-1.51 1.65 1.65 0 0 0-1.82.33l-.06.06a2 2 0 1 1-2.83-2.83l.06-.06a1.65 1.65 0 0 0 .33-1.82 1.65 1.65 0 0 0-1.51-1H3a2 2 0 0 1 0-4h.09a1.65 1.65 0 0 0 1.51-1 1.65 1.65 0 0 0-.33-1.82l-.06-.06a2 2 0 1 1 2.83-2.83l.06.06a1.65 1.65 0 0 0 1.82.33H9a1.65 1.65 0 0 0 1-1.51V3a2 2 0 0 1 4 0v.09a1.65 1.65 0 0 0 1 1.51 1.65 1.65 0 0 0 1.82-.33l.06-.06a2 2 0 1 1 2.83 2.83l-.06.06a1.65 1.65 0 0 0-.33 1.82V9c.26.6.85 1 1.51 1H21a2 2 0 0 1 0 4h-.09c-.66 0-1.25.4-1.51 1Z"/>',
    scan: '<path d="M4 8V6a2 2 0 0 1 2-2h2M16 4h2a2 2 0 0 1 2 2v2M4 16v2a2 2 0 0 0 2 2h2M16 20h2a2 2 0 0 0 2-2v-2"/><path d="M7 12h10"/>',
    download: '<path d="M12 3v12"/><path d="m7 11 5 5 5-5"/><path d="M5 20h14"/>',
    play: '<path d="m7 5 12 7-12 7V5Z" fill="currentColor" stroke="none"/>',
    pause: '<rect x="6" y="5" width="4" height="14" rx="1" fill="currentColor" stroke="none"/><rect x="14" y="5" width="4" height="14" rx="1" fill="currentColor" stroke="none"/>',
    back: '<path d="m15 18-6-6 6-6"/>',
    chevron: '<path d="m9 18 6-6-6-6"/>',
    chevronDown: '<path d="m6 9 6 6 6-6"/>',
    chevronUp: '<path d="m18 15-6-6-6 6"/>',
    plus: '<path d="M12 5v14M5 12h14"/>',
    close: '<path d="M18 6 6 18M6 6l12 12"/>',
    check: '<path d="m5 12 5 5L20 7"/>',
    tune: '<path d="M4 6h16M4 12h16M4 18h16"/><circle cx="9" cy="6" r="2" fill="currentColor"/><circle cx="15" cy="12" r="2" fill="currentColor"/><circle cx="10" cy="18" r="2" fill="currentColor"/>',
    grid: '<rect x="3" y="3" width="7" height="7" rx="1.5"/><rect x="14" y="3" width="7" height="7" rx="1.5"/><rect x="3" y="14" width="7" height="7" rx="1.5"/><rect x="14" y="14" width="7" height="7" rx="1.5"/>',
    list: '<path d="M8 6h13M8 12h13M8 18h13"/><circle cx="4" cy="6" r="1" fill="currentColor"/><circle cx="4" cy="12" r="1" fill="currentColor"/><circle cx="4" cy="18" r="1" fill="currentColor"/>',
    star: '<path d="m12 3 2.8 5.7 6.2.9-4.5 4.4 1.1 6.2L12 17.3 6.4 20.2l1.1-6.2L3 9.6l6.2-.9L12 3Z"/>',
    starFill: '<path d="m12 3 2.8 5.7 6.2.9-4.5 4.4 1.1 6.2L12 17.3 6.4 20.2l1.1-6.2L3 9.6l6.2-.9L12 3Z" fill="currentColor"/>',
    more: '<circle cx="12" cy="5" r="1.5" fill="currentColor"/><circle cx="12" cy="12" r="1.5" fill="currentColor"/><circle cx="12" cy="19" r="1.5" fill="currentColor"/>',
    folder: '<path d="M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V7Z"/>',
    cloud: '<path d="M7 18a4 4 0 0 1-.6-7.95A5.5 5.5 0 0 1 17.2 8.5 4 4 0 0 1 17 18H7Z"/>',
    remote: '<rect x="7" y="2" width="10" height="20" rx="3"/><circle cx="12" cy="8" r="2"/><path d="M10 14h4M10 17h4"/>',
    sparkle: '<path d="m12 3 1.8 4.8L18.5 9.5l-4.7 1.7L12 16l-1.8-4.8-4.7-1.7 4.7-1.7L12 3Z"/>',
    refresh: '<path d="M21 12a9 9 0 1 1-2.64-6.36"/><path d="M21 3v6h-6"/>',
    trash: '<path d="M4 7h16M10 11v6M14 11v6M6 7l1 12a2 2 0 0 0 2 2h6a2 2 0 0 0 2-2l1-12M9 7V4a1 1 0 0 1 1-1h4a1 1 0 0 1 1 1v3"/>',
    lock: '<rect x="5" y="11" width="14" height="9" rx="2"/><path d="M8 11V7a4 4 0 0 1 8 0v4"/>',
    next: '<path d="m5 5 9 7-9 7V5Z" fill="currentColor" stroke="none"/><path d="M18 5v14"/>',
    prev: '<path d="m19 5-9 7 9 7V5Z" fill="currentColor" stroke="none"/><path d="M6 5v14"/>',
    danmaku: '<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M7 10h6M10 14h7M7 14h1"/>',
    subtitle: '<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M7 13h4M13 13h4M7 16h10"/>',
    volume: '<path d="M11 5 6 9H3v6h3l5 4V5Z"/><path d="M15.5 8.5a5 5 0 0 1 0 7M18.5 6a8.5 8.5 0 0 1 0 12"/>',
    sun: '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/>',
    edit: '<path d="M12 20h9"/><path d="M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4Z"/>',
    info: '<circle cx="12" cy="12" r="9"/><path d="M12 16v-4M12 8h.01"/>',
    warn: '<path d="M12 3 2 20h20L12 3Z"/><path d="M12 10v4M12 17h.01"/>',
    palette: '<circle cx="12" cy="12" r="9"/><circle cx="9" cy="10" r="1.2" fill="currentColor"/><circle cx="14" cy="9" r="1.2" fill="currentColor"/><circle cx="15" cy="14" r="1.2" fill="currentColor"/>',
    cast: '<path d="M2 16.1A5 5 0 0 1 5.9 20M2 12.05A9 9 0 0 1 9.95 20M2 8V6a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2h-6"/>',
    music: '<path d="M9 18V5l12-2v13"/><circle cx="6" cy="18" r="3"/><circle cx="18" cy="16" r="3"/>',
    shield: '<path d="M12 3 4 6v6c0 5 3.5 8.5 8 10 4.5-1.5 8-5 8-10V6l-8-3Z"/>',
    forward: '<path d="m13 7 6 5-6 5V7Z" fill="currentColor" stroke="none"/><path d="m5 7 6 5-6 5V7Z" fill="currentColor" stroke="none"/>',
    user: '<circle cx="12" cy="8" r="4"/><path d="M4 20c0-3.5 3.6-6 8-6s8 2.5 8 6"/>',
    clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    sidebar: '<rect x="3" y="4" width="18" height="16" rx="2"/><path d="M9 4v16"/>',
    pin: '<path d="M12 17v5"/><path d="M9 10.76a2 2 0 0 1-1.11 1.79l-1.78.9A2 2 0 0 0 5 15.24V16a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-.76a2 2 0 0 0-1.11-1.79l-1.78-.9A2 2 0 0 1 15 10.76V7a1 1 0 0 1 1-1 1 1 0 0 0 1-1V4a1 1 0 0 0-1-1H8a1 1 0 0 0-1 1v1a1 1 0 0 0 1 1 1 1 0 0 1 1 1Z"/>',
    pip: '<rect x="3" y="4" width="18" height="15" rx="2"/><rect x="11" y="10" width="8" height="6" rx="1" fill="currentColor" stroke="none"/>',
    fullscreen: '<path d="M8 3H5a2 2 0 0 0-2 2v3m18 0V5a2 2 0 0 0-2-2h-3m0 18h3a2 2 0 0 0 2-2v-3M3 16v3a2 2 0 0 0 2 2h3"/>',
    keyboard: '<rect x="2" y="5" width="20" height="14" rx="2.5"/><path d="M6 10h.01M10 10h.01M14 10h.01M18 10h.01M6 14h12"/>',
    gamepad: '<rect x="2" y="6" width="20" height="12" rx="4"/><path d="M7 12h4M9 10v4"/><circle cx="15" cy="11" r="1" fill="currentColor"/><circle cx="17" cy="13" r="1" fill="currentColor"/>',
    skipChapterPrev: '<path d="m11 17-5-5 5-5"/><path d="m18 17-5-5 5-5"/>',
    skipChapterNext: '<path d="m6 17 5-5-5-5"/><path d="m13 17 5-5-5-5"/>',
    replay10: '<path d="M3 12a9 9 0 1 0 3-6.7L3 8"/><path d="M3 3v5h5"/><text x="12" y="15.5" text-anchor="middle" font-size="7" font-weight="800" fill="currentColor" stroke="none">10</text>',
    forward10: '<path d="M21 12a9 9 0 1 1-3-6.7L21 8"/><path d="M21 3v5h-5"/><text x="12" y="15.5" text-anchor="middle" font-size="7" font-weight="800" fill="currentColor" stroke="none">10</text>',
    cc: '<rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M10.2 10.2a2 2 0 1 0 0 3.6M16.5 10.2a2 2 0 1 0 0 3.6"/>',
    rotLock: '<rect x="7" y="4" width="10" height="16" rx="2" transform="rotate(-12 12 12)"/><path d="M16 4v4h4"/>',
    moon: '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79Z"/>',
    speed: '<path d="M12 14l4-4"/><path d="M3.34 19a10 10 0 1 1 17.32 0"/>',
    zoom: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5M11 8v6M8 11h6"/>'
  };

  function ico(name, size) {
    const s = size || 18;
    const d = ICO[name] || ICO.info;
    return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + d + '</svg>';
  }

  function esc(str) {
    return String(str == null ? '' : str)
      .replace(/&/g, '&amp;')
      .replace(/</g, '&lt;')
      .replace(/>/g, '&gt;')
      .replace(/"/g, '&quot;');
  }

  const ART = {
    mountains: '../atlas/art/mountains.webp',
    ferry: '../atlas/art/ferry.webp',
    train: '../atlas/art/train.webp',
    rain: '../atlas/art/rain.webp',
    opera: '../atlas/art/opera.webp',
    desert: '../atlas/art/desert.webp',
    sea: '../atlas/art/sea.webp',
    autumn: '../layout-v2/art/autumn.webp',
    hexi: '../layout-v2/art/hexi.webp',
    nightFerry: '../layout-v2/art/night-ferry.webp',
    stranger: '../layout-v2/art/stranger.webp',
    qr: '../atlas/art/demo-qr.png'
  };

  const BRAND = {
    dsplay: '../../assets/dsplay_icon.png',
    defaultAvatar: '../../assets/default_user_avatar.png',
    emby: '../../assets/emby_icon.svg',
    jellyfin: '../../assets/jellyfin_icon.svg',
    plex: '../../assets/plex_chevron.svg',
    quark: '../../assets/drive_icons/quark.png',
    aliyun: '../../assets/drive_icons/aliyun.png',
    baidu: '../../assets/drive_icons/baidu.png',
    pan115: '../../assets/drive_icons/pan115.png',
    pan123: '../../assets/drive_icons/pan123.png',
    onedrive: '../../assets/drive_icons/onedrive.png'
  };

  const MOVIES = [
    {
      id: 'm1',
      title: '山野来信',
      enTitle: 'Letters from the Ridge',
      year: 2025,
      kind: '电影',
      duration: '1小时30分',
      tmdb: '8.2',
      douban: '8.5',
      genre: '剧情 · 悬疑',
      region: '中国大陆',
      poster: ART.mountains,
      backdrop: ART.mountains,
      source: '夸克网盘',
      spec: '4K · 杜比视界',
      codec: 'HEVC Main10 · AAC 5.1 · 8.20 GB',
      path: '/我的网盘/电影/4K原盘/山野来信 (2025).mkv',
      progress: 41,
      resumeText: '37:18',
      remainText: '剩余 53 分钟',
      director: '周岑',
      summary: '一封尘封十年的挂号信，把常年在外的女儿带回雾气弥漫的浙南山村。沿着旧邮路走访，她逐渐拼凑出邮递员替全村人保守秘密的往事。',
      versions: [
        { id: 'v1', name: '夸克网盘 · 4K 杜比视界原盘', detail: '3840×2160 · HEVC · 18.4 Mbps · 8.20 GB', tag: '当前版本' },
        { id: 'v2', name: '家庭 NAS (SMB) · 1080P 蓝光压制', detail: '1920×1080 · H.264 · 6.5 Mbps · 3.40 GB', tag: '省流备用' },
        { id: 'v3', name: '家庭影音 (Emby) · 4K HDR10', detail: '3840×2160 · HEVC · 直连内网', tag: '外部服务器' }
      ],
      cast: [
        { name: '林野', role: '饰 沈青', works: 4 },
        { name: '周岑', role: '导演', works: 3 },
        { name: '陈屿', role: '饰 老邮差', works: 5 },
        { name: '苏禾', role: '饰 阿岚', works: 2 }
      ]
    },
    {
      id: 'm2',
      title: '落日渡口',
      year: 2024,
      kind: '电影',
      duration: '1小时54分',
      tmdb: '7.9',
      douban: '8.1',
      genre: '爱情 · 剧情',
      region: '中国香港',
      poster: ART.ferry,
      backdrop: ART.nightFerry,
      source: '家庭 NAS',
      spec: '1080P',
      codec: 'H.264 · DTS-HD · 6.10 GB',
      path: '//nas.local/Media/Movies/落日渡口.2024.mkv',
      progress: 24,
      resumeText: '27:10',
      remainText: '剩余 86 分钟',
      director: '麦志文',
      summary: '维港最后一班轮渡上，两个准备各自离开香港的年轻人因错拿胶卷相识，在二十四小时的城市漫游里重新确认去留。',
      versions: [{ id: 'v1', name: '家庭 NAS (SMB) · 1080P 蓝光', detail: '1920×1080 · H.264 · 6.10 GB', tag: '当前版本' }],
      cast: [{ name: '林野', role: '饰 嘉禾', works: 4 }, { name: '许颂', role: '饰 阿哲', works: 2 }]
    },
    {
      id: 'm3',
      title: '雨夜回声',
      year: 2025,
      kind: '电影',
      duration: '2小时08分',
      tmdb: '8.4',
      douban: '8.6',
      genre: '犯罪 · 悬疑',
      region: '中国大陆',
      poster: ART.rain,
      backdrop: ART.rain,
      source: '夸克网盘',
      spec: '4K HDR',
      codec: 'HEVC · Atmos · 12.6 GB',
      path: '/电影收藏/悬疑/雨夜回声.4K.HDR.mkv',
      progress: 72,
      resumeText: '01:32:10',
      remainText: '剩余 36 分钟',
      director: '陆川明',
      summary: '老城区连夜暴雨导致监控大面积瘫痪，退休刑警在翻听二十年前的磁带审讯录音时，发现了与现案完全一致的雨声频率。',
      versions: [{ id: 'v1', name: '夸克网盘 · 4K HDR10', detail: '3840×2160 · HEVC · 12.6 GB', tag: '当前版本' }],
      cast: [{ name: '林野', role: '饰 顾探长', works: 4 }]
    },
    {
      id: 'm4',
      title: '粉墨人间',
      year: 2024,
      kind: '电影',
      duration: '2小时02分',
      tmdb: '8.7',
      douban: '8.9',
      genre: '剧情 · 传记',
      region: '中国大陆',
      poster: ART.opera,
      backdrop: ART.opera,
      source: '阿里云盘',
      spec: '4K',
      codec: 'HEVC · FLAC · 9.8 GB',
      path: '/阿里云盘/华语佳片/粉墨人间.mkv',
      progress: 0,
      director: '沈秋',
      summary: '江南小城百年戏班面临拆迁改制，三代旦角演员在最后一场封箱夜里上演戏里戏外的人生对照。',
      versions: [{ id: 'v1', name: '阿里云盘 · 4K 典藏版', detail: '3840×2160 · HEVC · 9.8 GB', tag: '当前版本' }],
      cast: [{ name: '林野', role: '饰 筱月楼', works: 4 }]
    },
    {
      id: 'm5',
      title: '风过沙丘',
      year: 2025,
      kind: '纪录片',
      duration: '1小时28分',
      tmdb: '8.1',
      douban: '8.8',
      genre: '纪录 · 自然',
      region: '中国大陆',
      poster: ART.desert,
      backdrop: ART.hexi,
      source: '115 网盘',
      spec: '4K 60fps',
      codec: 'HEVC · 14.2 GB',
      path: '/115/纪录片/风过沙丘.4K60.mp4',
      progress: 0,
      director: '张戈',
      summary: '历时三年跟拍河西走廊沙尘与绿洲生态博弈，记录守沙人一家三代在戈壁边缘种下百万棵梭梭树的真实影像。',
      versions: [{ id: 'v1', name: '115 网盘 · 4K 60帧', detail: '3840×2160 · 60fps · 14.2 GB', tag: '当前版本' }],
      cast: []
    },
    {
      id: 'm6',
      title: '海岸灯塔',
      year: 2026,
      kind: '电影',
      duration: '1小时46分',
      tmdb: '7.8',
      douban: '8.0',
      genre: '科幻 · 剧情',
      region: '日本',
      poster: ART.sea,
      backdrop: ART.sea,
      source: '家庭影音',
      spec: '1080P',
      codec: 'HEVC · AAC · 4.1 GB',
      path: 'Emby/Movies/海岸灯塔.mkv',
      progress: 0,
      director: '佐藤信',
      summary: '海岛气象观测站守塔人每晚都能收到来自三十年前同频无线电的求救信号，直到台风夜海平面亮起同样的信号灯。',
      versions: [{ id: 'v1', name: '家庭影音 Emby · 1080P', detail: '1920×1080 · HEVC · 4.1 GB', tag: '当前版本' }],
      cast: []
    }
  ];

  const SERIES = [
    {
      id: 's1',
      title: '春日列车',
      year: 2026,
      kind: '电视剧',
      totalEpisodes: 24,
      updatedEpisodes: 16,
      tmdb: '8.8',
      douban: '9.1',
      genre: '剧情 · 年代',
      region: '中国大陆',
      poster: ART.train,
      backdrop: ART.train,
      source: '夸克网盘',
      spec: '4K · 杜比视界',
      codec: 'HEVC · 杜比全景声',
      currentSeason: 1,
      currentEp: 3,
      progress: 36,
      resumeText: 'S1E3 14:22',
      remainText: 'S1E3 剩余 28 分钟',
      summary: '一条穿过江南水乡与群山的绿皮铁路线，串联起三代铁路调度员与乘客三十年的聚散悲欢。',
      seasons: [
        { id: 1, name: '第一季', count: 16 },
        { id: 2, name: '番外特辑', count: 4 }
      ],
      episodes: Array.from({ length: 16 }, function (_, idx) {
        const n = idx + 1;
        const titles = ['启程', '站台', '迟来的信', '雨停时', '夜班调度', '渡口雾', '绿皮车厢', '旧票根', '春分', '山洞回响', '老站长', '归途', '汽笛', '铁道花开', '远方站牌', '下一站春天'];
        return {
          num: n,
          title: titles[idx] || ('第 ' + n + ' 集'),
          duration: (39 + (n % 5)) + ':00',
          watched: n < 3,
          progress: n === 3 ? 36 : (n < 3 ? 100 : 0),
          isNew: n === 16,
          desc: n <= 3
            ? '列车驶过清晨薄雾中的稻田，站台上出现了熟悉却又陌生的身影，一段往事被重新揭开。'
            : '随着春运客流高峰临近，老站调度室迎来意想不到的调令与重逢。'
        };
      })
    },
    {
      id: 's2',
      title: '秋日私语',
      year: 2025,
      kind: '动漫',
      totalEpisodes: 12,
      updatedEpisodes: 12,
      tmdb: '8.6',
      douban: '8.9',
      genre: '动画 · 治愈',
      region: '日本',
      poster: ART.autumn,
      backdrop: ART.autumn,
      source: '夸克网盘',
      spec: '1080P BD',
      currentEp: 8,
      progress: 65,
      resumeText: 'E08 12:04',
      summary: '古都旧书店打工的高中生，通过夹在旧书里的手写便签与三十年前的读者跨时空对话。'
    },
    {
      id: 's3',
      title: '夜渡归舟',
      year: 2025,
      kind: '电视剧',
      totalEpisodes: 18,
      updatedEpisodes: 18,
      tmdb: '8.3',
      douban: '8.4',
      genre: '悬疑 · 民国',
      region: '中国大陆',
      poster: ART.nightFerry,
      backdrop: ART.nightFerry,
      source: '家庭 NAS',
      spec: '4K',
      currentEp: 5,
      progress: 0,
      summary: '民国江城码头夜航船上的暗战迷局。'
    },
    {
      id: 's4',
      title: '异乡客',
      year: 2024,
      kind: '综艺',
      totalEpisodes: 10,
      updatedEpisodes: 10,
      tmdb: '8.0',
      douban: '8.7',
      genre: '旅行 · 纪实',
      region: '中国大陆',
      poster: ART.stranger,
      backdrop: ART.stranger,
      source: '阿里云盘',
      spec: '4K',
      currentEp: 2,
      progress: 0,
      summary: '四位音乐人沿着茶马古道采风十城的纪实音综。'
    }
  ];

  const UNMATCHED = [
    { id: 'u1', filename: 'Shan.Ye.Lai.Xin.2025.2160p.WEB-DL.DDP5.1.H265.mkv', source: '夸克网盘 · /我的网盘/待整理', size: '8.20 GB' },
    { id: 'u2', filename: 'ChunRi.SP01.1080p.AAC.mp4', source: '家庭 NAS · /Downloads/剧集', size: '1.84 GB' },
    { id: 'u3', filename: 'HeXi.Corridor.E04.4K.Remux.mkv', source: '115 网盘 · /纪录片/河西', size: '11.40 GB' }
  ];

  const SERVERS = [
    {
      id: 'srv-emby',
      name: '家庭影音 Emby',
      backend: 'Emby',
      icon: BRAND.emby,
      url: 'emby.home.lan:8096',
      online: true,
      ping: '12ms',
      libraries: [
        { id: 'l1', name: '4K 原盘电影', count: 148 },
        { id: 'l2', name: '热播剧集', count: 64 },
        { id: 'l3', name: '日本番剧', count: 92 },
        { id: 'l4', name: '家庭纪录片', count: 31 }
      ]
    },
    {
      id: 'srv-jf',
      name: '书房 NAS Jellyfin',
      backend: 'Jellyfin',
      icon: BRAND.jellyfin,
      url: 'https://jf.studio.example',
      online: true,
      ping: '28ms',
      libraries: [
        { id: 'l5', name: '高清电影库', count: 215 },
        { id: 'l6', name: '无损音乐', count: 84 }
      ]
    },
    {
      id: 'srv-plex',
      name: '朋友共享 Plex',
      backend: 'Plex',
      icon: BRAND.plex,
      url: 'plex.friend.net',
      online: false,
      ping: '超时',
      libraries: [
        { id: 'l7', name: '电影库', count: 430 },
        { id: 'l8', name: '剧集库', count: 112 }
      ]
    }
  ];

  const IPTV_CHANNELS = [
    { id: 'c1', code: 'CCTV1', color: '#c83434', name: 'CCTV-1 综合', group: '央视频道', now: '20:00 电视剧：人世间（第14集）', next: '21:35 晚间新闻', epgPct: 58, quality: '1080P', lines: ['主线路 · 1080P 电信', '备用线路 · IPv6 4K'], fav: true },
    { id: 'c2', code: 'CCTV5', color: '#276cd6', name: 'CCTV-5 体育', group: '央视频道', now: '19:30 CBA 常规赛直播', next: '22:00 体育世界', epgPct: 72, quality: '50fps', lines: ['主线路 · 1080P 50帧', '备用线路 · HLS'], fav: true },
    { id: 'c3', code: 'CCTV6', color: '#8f47c8', name: 'CCTV-6 电影', group: '央视频道', now: '20:15 佳片有约：流浪地球 2', next: '22:40 影人故事', epgPct: 40, quality: '1080P', lines: ['主线路 · 1080P'], fav: false },
    { id: 'c4', code: 'CCTV9', color: '#1b8e6b', name: 'CCTV-9 纪录', group: '央视频道', now: '20:00 航拍中国 · 第四季', next: '21:00 蔚蓝之境', epgPct: 65, quality: '1080P', lines: ['主线路 · 1080P', '备用线路 · 720P'], fav: false },
    { id: 'c5', code: 'HNTV', color: '#e6652d', name: '湖南卫视', group: '地方卫视', now: '19:45 歌手 2026 现场版', next: '22:00 声生不息', epgPct: 50, quality: '1080P', lines: ['主线路 · 1080P', '备用线路 · 联通'], fav: true },
    { id: 'c6', code: 'ZJTV', color: '#1982b8', name: '浙江卫视', group: '地方卫视', now: '20:20 奔跑吧 · 特别季', next: '22:10 有歌', epgPct: 35, quality: '1080P', lines: ['主线路 · 1080P'], fav: false },
    { id: 'c7', code: '4K', color: '#c4831a', name: 'CCTV-4K 超高清', group: '影视轮播', now: '19:50 国家地理：极限风光', next: '21:20 音乐之声', epgPct: 48, quality: '4K HDR', lines: ['HEVC 4K HDR 50fps', '降级 1080P'], fav: true },
    { id: 'c8', code: 'CHC', color: '#6d45c7', name: 'CHC 家庭影院', group: '影视轮播', now: '20:10 满江红 · 4K 修复版', next: '22:45 影史经典回顾', epgPct: 54, quality: '4K', lines: ['主线路 · 1080P 电信', '备用线路 · 移动 IPv6'], fav: false }
  ];

  const MOUNTS = [
    { id: 'mt1', name: '主力夸克网盘', kindLabel: '夸克网盘', icon: BRAND.quark, status: '已授权 · 剩余 28 天', path: '/影视收藏 (328 部)', speed: '4K 直链正常', synced: true },
    { id: 'mt2', name: '阿里云盘资源库', kindLabel: '阿里云盘', icon: BRAND.aliyun, status: '已授权 · 令牌正常', path: '/阿里云盘/剧集与电影 (142 部)', speed: '令牌有效', synced: true },
    { id: 'mt3', name: '家庭 NAS 影音', kindLabel: 'SMB 局域网', icon: null, icoName: 'server', status: '内网直连 · 192.168.1.20', path: '//nas/Media/4K_Collection (216 部)', speed: '千兆局域网', synced: true },
    { id: 'mt4', name: '115 典藏纪录片', kindLabel: '115 网盘', icon: BRAND.pan115, status: '令牌即将过期（建议刷新）', path: '/纪录片与动画 (64 部)', speed: '需续期', warn: true, synced: false }
  ];

  const DOWNLOADS = {
    queue: [
      { id: 'd1', title: '春日列车 · S1E04 雨停时', source: '夸克网盘', size: '1.24 GB / 1.85 GB', speed: '18.6 MB/s', pct: 67, state: 'downloading', poster: ART.train },
      { id: 'd2', title: '山野来信 · 4K 杜比视界', source: '家庭 NAS', size: '等待中 · 仅限不限速时段', speed: '队列第 2 位', pct: 0, state: 'queued', poster: ART.mountains }
    ],
    movies: [
      { id: 'dm1', title: '落日渡口', sub: '1080P · 3.40 GB · 未看', poster: ART.ferry, source: '家庭 NAS' },
      { id: 'dm2', title: '粉墨人间', sub: '4K · 9.80 GB · 已看 80%', poster: ART.opera, source: '阿里云盘' },
      { id: 'dm3', title: '雨夜回声', sub: '4K HDR · 12.6 GB · 未看', poster: ART.rain, source: '夸克网盘' }
    ],
    series: [
      { id: 'ds1', title: '春日列车', sub: '已缓存 3 集 · 4.82 GB', poster: ART.train, source: '夸克网盘' },
      { id: 'ds2', title: '秋日私语', sub: '已缓存 12 集全 · 9.60 GB', poster: ART.autumn, source: '夸克网盘' }
    ]
  };

  const LYRICS = [
    { t: '01:12', text: '绿皮车厢摇晃在江南晨雾里' },
    { t: '01:28', text: '旧站台的风吹散了昨夜小雨' },
    { t: '01:44', text: '下一班渡轮 会在雾散之前靠岸吗', active: true },
    { t: '02:02', text: '车窗倒映着我们没说完的话' },
    { t: '02:19', text: '汽笛声把山野和远方连在一起' }
  ];

  const DESKTOP_PAGES = [
    {
      id: 'd-auth',
      group: 'dg1',
      groupName: '一 · 启动与账号登录',
      shortTitle: '登录与扫码授权',
      title: '桌面端启动登录与手机扫码授权',
      codeFile: 'lib/screens/auth/device_login_screen.dart · self_hosted_login_screen.dart',
      beforeImg: '../atlas/captures/desktop-auth-device-qr.webp',
      shell: 'bare',
      navId: null,
      logicNote: '保留本地免登录、账号密码登录与跨端扫码登录三种方式，零强制登录门槛。',
      padNote: 'Pad 横屏同构展示，竖屏时自动转为上下分栏卡片。',
      painPoints: [
        '现版桌面扫码登录与账号密码、本地试用分散在不同入口，深黑背景配冷白描边缺少影院仪式感。',
        '自建节点与官方同步节点的区别缺少直观状态说明。'
      ],
      improvements: [
        '左右双栏剧照玻璃登录台：左侧品牌与已挂载设备说明，右侧无缝切换「手机扫码授权 / 账号密码登录」，底部保留「跳过登录 · 进入本地库」。',
        '统一暖珊瑚橙主操作按钮与扫描光束动效，登录态体验与手机端一致。'
      ],
      interactions: [
        '在右侧卡片内切换「手机扫码」与「账号密码」，或点击「模拟扫码登录 / 直接进入本地库」进入桌面首页。'
      ]
    },
    {
      id: 'd-home',
      group: 'dg2',
      groupName: '二 · 发现首页与媒体库',
      shortTitle: '发现首页',
      title: '桌面端发现首页（Hero + 续播横轨 + 海报墙）',
      codeFile: 'lib/screens/discover_screen.dart · main_screen.dart',
      beforeImg: '../atlas/captures/desktop-home.webp',
      shell: 'desktop',
      navId: 'd-home',
      logicNote: '保持左侧固定/可折叠导航栏、顶部片源健康度/全屏切换与首页轮播、继续观看、最近添加、专题片单聚合逻辑不变。',
      padNote: 'Pad 竖屏改为 3-4 列海报墙 + 底部导航，横屏直接复用本页侧栏结构。',
      painPoints: [
        '现版实机图里 Hero 海报占满近 75% 视口高度，把「继续观看」挤在底部边缘只露半截，且中文简介曾出现豆腐块缺字风险！',
        '全黑白灰按钮缺乏视觉焦点，海报卡片缺少 4K/杜比与片源徽章，鼠标悬停反馈弱。'
      ],
      improvements: [
        '将 Hero 高度收束到约 52% 黄金比例并加入左深渐变遮罩，首屏即可完整看到整行「继续观看」宽卡与「最近电影」上沿。',
        '左侧新增可折叠毛玻璃导航栏（支持图标极简模式），顶部整合同步状态胶囊、未匹配纠偏提醒与快捷搜索触发器。',
        '海报卡内置「4K / 杜比视界」左角标、「豆瓣评分 / 更新集数」右角标、底部观看进度条与鼠标悬停轻微上浮放大动效。'
      ],
      interactions: [
        '点击 Hero 切换点或左右箭头切换主推影片；点击顶部「折叠侧栏」切换宽窄导航；点击任意海报进入详情页或播放器。'
      ]
    },
    {
      id: 'd-library',
      group: 'dg2',
      groupName: '二 · 发现首页与媒体库',
      shortTitle: '媒体库浏览与筛选',
      title: '媒体库分类海报墙（全部中文化 + 工具栏升级）',
      codeFile: 'lib/screens/libraries/libraries_screen.dart · library_browse_tab.dart',
      beforeImg: '../atlas/captures/desktop-library-browse.webp',
      shell: 'desktop',
      navId: 'd-library',
      logicNote: '保持媒体库切换、推荐/浏览/合集/播放列表/类型五大标签及排序筛选、密度切换能力。',
      padNote: 'Pad 端自动从 6 列降为 4 列或 3 列网格，工具栏保持单行可横滑。',
      painPoints: [
        '现版实机图里顶部标签栏末尾直接漏翻成英文「Genres」，且缺少当前媒体库切换指示器与总数统计。',
        '缺少筛选来源（夸克/阿里云/NAS）、观看状态与「网格/列表视图」快速切换。'
      ],
      improvements: [
        '全量中文化修复（「推荐 / 全部 / 合集 / 播放列表 / 类型」下划线标签），顶部直接提供媒体库下拉切换与片源总数显示。',
        '集成单行桌面工具条：类型芯片 + 排序下拉 + 复合筛选弹窗 + 网格/详情列表一键切换。'
      ],
      interactions: [
        '切换顶部下划线标签（含「类型」色卡墙）；切换「网格 / 列表」视图；点击「复合筛选」打开条件筛选弹窗。'
      ]
    },
    {
      id: 'd-collection',
      group: 'dg2',
      groupName: '二 · 发现首页与媒体库',
      shortTitle: '合集与片单详情',
      title: '桌面端合集 / 专题片单宽屏视图',
      codeFile: 'lib/screens/collection_detail_screen.dart · playlist_detail_screen.dart',
      beforeImg: '../atlas/captures/desktop-collection-detail.webp',
      shell: 'desktop',
      navId: 'd-library',
      logicNote: '保留合集连续播放、随机播放、本地缓存及内部影片列表跳转逻辑。',
      padNote: 'Pad 端保留顶部拼贴头图与下方多列网格。',
      painPoints: [
        '现版合集页头部信息松散，缺少整体已看进度统计与直观的多部作品拼贴氛围头图。'
      ],
      improvements: [
        '采用宽屏「左侧海报拼贴 + 右侧专题元数据与暖橙连续播放主按钮」头图区，下方接 5 列海报网格并展示观影进度。'
      ],
      interactions: [
        '点击「顺序播放全部」直接进入播放器，或点击合集内任意影片跳转详情页。'
      ]
    },
    {
      id: 'd-movie',
      group: 'dg3',
      groupName: '三 · 详情页、音乐与播放器',
      shortTitle: '电影详情页',
      title: '桌面端电影详情页（剧照头图 + 多版本切源）',
      codeFile: 'lib/screens/media_detail_screen.dart',
      beforeImg: '../atlas/captures/desktop-movie-detail.webp',
      shell: 'desktop',
      navId: 'd-library',
      logicNote: '保持播放/续播、多版本片源切换、离线下载、标记已看、刮削匹配编辑与演职员跳转能力。',
      padNote: 'Pad 横屏同构，竖屏自动将左侧竖版海报收为上方剧照卡。',
      painPoints: [
        '现版实机图里所有操作都是 4 个纯白/黑圆图标（下载、已看、更多全靠猜），桌面宽屏没有充分利用横向空间展示多版本源与编码信息。',
        '缺失演职员横向卡片和快捷相关推荐。'
      ],
      improvements: [
        '经典宽屏电影档案布局：全幅剧照虚化背景 + 左竖版主海报 + 右片名/双评分（豆瓣+TMDB）/规格徽章 + 暖珊瑚橙「继续播放 37:18」胶囊主按钮 + 带中文文字的次要按钮。',
        '直接内联可切换的「片源版本」卡片条（夸克 4K 杜比 vs NAS 1080P vs Emby）与演职员卡片横轨。'
      ],
      interactions: [
        '点击下方「多版本片源」胶囊实时切换当前版本；点击「标记已看」切换状态；点击「继续播放」进入桌面全屏播放器。'
      ]
    },
    {
      id: 'd-series',
      group: 'dg3',
      groupName: '三 · 详情页、音乐与播放器',
      shortTitle: '剧集详情与选集',
      title: '桌面端剧集详情（分季切换 + 宽屏剧照分集卡）',
      codeFile: 'lib/screens/media_detail_screen.dart · season_detail',
      beforeImg: '../atlas/captures/desktop-series-detail.webp',
      shell: 'desktop',
      navId: 'd-library',
      logicNote: '保持分季切换、防剧透模糊未看分集、续播下一集与单集已看状态不变。',
      padNote: 'Pad 端分集网格由 4 列适配为 2-3 列。',
      painPoints: [
        '现版剧集页把分季和单集埋在深层列表，宽屏下分集卡片信息量低，缺少「防剧透模糊」开关。'
      ],
      improvements: [
        '同屏支持「第一季 / 番外特辑」标签切换、右上角一键「防剧透开关」以及「编号方格 / 剧照详情卡」双视图切换。',
        '当前正在追的 E03 高亮暖橙边框与进度条，点选直接起播对应集数。'
      ],
      interactions: [
        '切换「第一季 / 番外特辑」、切换「详情卡 / 数字集号」、开启「防剧透」观察未看集数实时模糊效果。'
      ]
    },
    {
      id: 'd-music',
      group: 'dg3',
      groupName: '三 · 详情页、音乐与播放器',
      shortTitle: '音频正在播放',
      title: '桌面端音乐播放器（黑胶唱片 + 同步滚动歌词）',
      codeFile: 'lib/screens/music/now_playing_screen.dart',
      beforeImg: '../atlas/captures/desktop-music-now.webp',
      shell: 'desktop',
      navId: 'd-library',
      logicNote: '保留播放队列、无损音质展示、歌词同步与播控功能。',
      padNote: 'Pad 横屏保持左右分栏，竖屏上下切换封面与歌词。',
      painPoints: [
        '现版桌面音乐页大面积纯黑留白，封面与歌词未能同屏充分利用宽屏视野。'
      ],
      improvements: [
        '升级为桌面经典左右双栏：左侧专辑封面光晕 + 播放进度与 FLAC 无损音质徽章；右侧同步高亮歌词流与当前待播队列，支持暂停唱片停止旋转动画。'
      ],
      interactions: [
        '点击大圆播放/暂停键控制黑胶封面呼吸动效；点击右侧队列或歌词行模拟切歌定位。'
      ]
    },
    {
      id: 'd-player',
      group: 'dg3',
      groupName: '三 · 详情页、音乐与播放器',
      shortTitle: '桌面视频播放器',
      title: '桌面端 MPV 影院播放器（原版按钮行为 + 新皮肤居中弹窗）',
      codeFile: 'lib/screens/video_player_screen.dart · desktop_video_controls.dart',
      beforeImg: '../atlas/captures/desktop-player.webp',
      shell: 'bare',
      navId: null,
      logicNote: '100% 保留原有按钮布局、图标位置（顶栏返回/片名/置顶/时钟，底栏 7 键播控 + 结束时间 + 音量条 + 弹幕胶囊 + CC + 设置 + 全屏）与居中 OverlaySheet 弹窗行为，方便直接沿用 video_controls 代码调整。',
      padNote: 'Pad 端保留同构按钮位置与居中弹窗交互。',
      painPoints: [
        '现版控制栏与居中弹窗在布局逻辑上已很成熟，主要问题是纯黑弹窗底色、生硬白条进度条和缺乏品牌强调色。'
      ],
      improvements: [
        '严格保持原版全部按钮排列与弹窗触发路径不变（顶栏 📌 置顶 + 时钟；底栏 ⏮ ⏪ ↺ ⏸ ↻ ⏩ ⏭ + 结束时间；右下 🔊 + 弹幕胶囊 + CC + ⚙ + ⛶）。',
        '仅升级视觉皮肤：进度条、音量条、弹幕激活态、居中 OverlaySheet 开关与选中勾选全部采用 DSPLAY 暖珊瑚橙与细腻毛玻璃质感。'
      ],
      interactions: [
        '点击右下角「弹幕调参」「CC（音频和字幕）」「⚙（播放设置）」分别打开对应原版居中 OverlaySheet；点击弹幕图标或暂停键实时切换。'
      ]
    },
    {
      id: 'd-iptv',
      group: 'dg4',
      groupName: '四 · 直播、搜索、下载与挂载',
      shortTitle: 'IPTV 直播频道',
      title: '桌面端 IPTV 直播（分组栏 + 3列氛围卡片网格）',
      codeFile: 'lib/screens/iptv/iptv_screen.dart',
      beforeImg: '../atlas/captures/desktop-iptv-channels.webp',
      shell: 'desktop',
      navId: 'd-iptv',
      logicNote: '保持 M3U/TXT 多订阅源切换、收藏置顶、EPG 节目单进度、搜索与多线路切换弹窗。',
      padNote: 'Pad 横屏 3 列卡片，竖屏无缝降为 2 列卡片（与手机端组件统一）。',
      painPoints: [
        '现版桌面实机图里每个频道卡大面积空黑，下方只显示一行无意义的「live.example」，完全看不到正在播什么节目和播放进度！',
        '多线路入口隐藏过深，频道缺少台标色彩区分。'
      ],
      improvements: [
        '与手机端共享同一套视觉卡片组件升级：左侧保留清晰的高效率分组导航（带数量徽标），右侧扩展为 3 列品牌色氛围直播卡片网格。',
        '每张卡片内置实时红点+画质角标、彩色台标、EPG 进度条、开播时间高亮、右上收藏星标和右下「2 线路 ▾」快速切线弹窗，彻底去除 live.example。'
      ],
      interactions: [
        '切换左侧频道分组、输入搜索词筛选、点击星标实时联动收藏计数、点击「2 线路 ▾」弹出切线框。'
      ]
    },
    {
      id: 'd-search',
      group: 'dg4',
      groupName: '四 · 直播、搜索、下载与挂载',
      shortTitle: '跨服全局搜索',
      title: '桌面端跨库全局搜索（热词 + 聚合结果网格）',
      codeFile: 'lib/screens/search_screen.dart',
      beforeImg: '../atlas/captures/desktop-search.webp',
      shell: 'desktop',
      navId: 'd-search',
      logicNote: '保持跨本机、夸克/阿里网盘与外部 Emby/Jellyfin 的并行检索及类型过滤。',
      padNote: 'Pad 端检索结果自动调整为 3-4 列卡片。',
      painPoints: [
        '现版桌面搜索空闲时大屏中央仅孤立一个放大镜，结果页缺乏清晰的「片源位置」区分。'
      ],
      improvements: [
        '顶部居中大胶囊搜索栏 + 媒体类型筛选芯片，空闲时展示「最近搜索」与「快捷找片专题卡」，有词时即时展示带片源徽章的高清海报与匹配剧集卡。'
      ],
      interactions: [
        '输入关键词（如「山野」「春日」「4K」）或点击最近搜索胶囊实时筛选结果，点击清空按钮查看空闲引导态。'
      ]
    },
    {
      id: 'd-downloads',
      group: 'dg4',
      groupName: '四 · 直播、搜索、下载与挂载',
      shortTitle: '离线下载中心',
      title: '桌面端离线缓存与下载队列管理',
      codeFile: 'lib/screens/downloads/downloads_screen.dart',
      beforeImg: '../atlas/captures/desktop-downloads-queue.webp',
      shell: 'desktop',
      navId: 'd-downloads',
      logicNote: '保留下载队列暂停/继续、已缓存影片/剧集分类浏览与存储空间清理。',
      padNote: 'Pad 端同构标签页 + 多列已缓存海报。',
      painPoints: [
        '现版下载队列缺少存储用量可视化条，进行中任务与已完成片源混排不够直观。'
      ],
      improvements: [
        '顶部放置本机缓存空间占比条（电影 / 剧集 / 可用空间分色展示），队列卡片支持一键暂停/继续与速度显示，已完成部分直接复用海报网格。'
      ],
      interactions: [
        '切换「下载队列 / 已缓存电影 / 已缓存剧集」，点击任务卡片右侧「暂停/继续」按钮。'
      ]
    },
    {
      id: 'd-mounts',
      group: 'dg4',
      groupName: '四 · 直播、搜索、下载与挂载',
      shortTitle: '存储挂载与外部服务器',
      title: '桌面端统一片源管理（网盘 / NAS / Emby / 刮削）',
      codeFile: 'lib/screens/storage/mounts_screen.dart · dsplay_external_servers_screen.dart',
      beforeImg: '../atlas/captures/desktop-storage-mounts.webp',
      shell: 'desktop',
      navId: 'd-mounts',
      logicNote: '保持本地文件夹、SMB、WebDAV、夸克/阿里云/115 网盘挂载及 Emby/Jellyfin 外部服务器连接管理不变。',
      padNote: 'Pad 端由 2 列卡片自适应为 1-2 列。',
      painPoints: [
        '现版桌面挂载页只居中放一条细窄竖列表，左右各浪费 400px 空白，而且网盘挂载和外部 Emby 服务器分散在不同设置深层里。'
      ],
      improvements: [
        '合并为桌面一级「片源与服务器」中心：顶部「云盘/NAS 挂载」与「外部媒体服务器」双分段 + 右上未匹配纠偏快捷入口，2 列高信息密度源卡片铺满宽屏视野。'
      ],
      interactions: [
        '切换「网盘与 NAS 挂载 / 外部 Emby·Jellyfin」标签；点击「扫描 / 浏览目录 / 添加源」查看对应操作。'
      ]
    },
    {
      id: 'd-settings',
      group: 'dg5',
      groupName: '五 · 桌面设置与外观字幕',
      shortTitle: '桌面单页设置中心',
      title: '桌面端平铺式设置中心（去二级子分页）',
      codeFile: 'lib/screens/settings/settings_screen.dart',
      beforeImg: '../atlas/captures/desktop-settings-hub.webp',
      shell: 'desktop',
      navId: 'd-settings',
      logicNote: '保留账号同步、通用、外观、视频播放、下载、刮削、局域网遥控器与更新关于等全部设置项。',
      padNote: '取消桌面端二次分栏后，宽屏使用单列居中分组流（maxWidth: 880），与主侧栏不再重复制造双侧栏。',
      painPoints: [
        '双栏设置会在客户端主侧栏旁边再套一列设置子菜单，且许多项点进去还要进第 3 层甚至第 4 层页面，路径过深。',
        '旧版孤立长条卡片扫描距离过大。'
      ],
      improvements: [
        '彻底取消设置页内的左侧子分页，改为居中单列连续平铺流，进设置一步直达全部常用开关与分段选择器（主题/画质/视图）。',
        '顶部吸顶工具条支持实时关键词过滤与匹配计数提示（如「硬解」「字幕」），并结合 Scrollspy 随滚动自动高亮当前分组锚点。',
        '开关项支持整行点击与键盘焦点导航，仅保留实时字幕预览、MPV 高级配置、未匹配文件等重度交互工具作为第 2 层页面，最高不超过 2 层。'
      ],
      interactions: [
        '在顶部过滤框输入关键词实时筛选（自动显示「找到 N 项」并淡化无关锚点），或滚动页面观察锚点自动联动高亮。',
        '整行点击开关项、行内分段胶囊或点击右上角「立即同步」查看真实动画与反馈。'
      ]
    },
    {
      id: 'd-subtitle',
      group: 'dg5',
      groupName: '五 · 桌面设置与外观字幕',
      shortTitle: '外观主题与字幕预览',
      title: '桌面端外观换肤与实时电影字幕预览',
      codeFile: 'lib/screens/settings/appearance_settings_screen.dart · subtitle_styling_screen.dart',
      beforeImg: '../atlas/captures/desktop-subtitle-style.webp',
      shell: 'desktop',
      navId: 'd-settings',
      logicNote: '保留全端统一的 3 套内置主题、媒体库密度调节，以及字号/颜色/位置/粗体/背景透明度字幕设置。',
      padNote: 'Pad 横屏保持左右分栏预览，竖屏转为上方预览图+下方调节面板。',
      painPoints: [
        '现版「字幕样式」没有实时预览画面，只能盲调数字；「外观主题」缺少直观的视觉色卡。'
      ],
      improvements: [
        '左半屏固定电影剧照字幕实时预览窗（可直接切换白天/夜景画面），右半屏同步调节字号、颜色、位置、粗体与背景半透明底色。',
        '下方一键切换「影院深色 / OLED 纯黑 / 清透浅色」全端统一暖橙主题，同步刷新整个桌面工作台。'
      ],
      interactions: [
        '点击字号、颜色块、底部/顶部位置或粗体开关，左侧电影画面里的中文字幕即时生效；点击主题卡片实时全局换肤！'
      ]
    }
  ];

  const TV_PAGES = [
    {
      id: 't-auth-qr',
      group: 'tg1',
      groupName: '一 · 客厅扫码登录与首屏',
      shortTitle: '电视扫码登录',
      title: 'TV 端 10-foot 扫码授权与免登录入口',
      codeFile: 'lib/screens/auth/device_login_screen.dart',
      beforeImg: '../atlas/captures/tv-auth-device-qr.webp',
      shell: 'bare',
      navId: null,
      logicNote: '保留手机扫码免输入密码登录电视，同时保留账号密码登录和跳过登录进入本地库。',
      padNote: 'TV 专属 10-foot 客厅扫码界面。',
      painPoints: [
        '现版扫码卡片仅占右上角一块普通黑矩形，三米外看不清提示步骤，按钮焦点轮廓不明显。'
      ],
      improvements: [
        '全屏电影氛围背景 + 居中高亮扫码卡：左侧三步图文指导（「打开手机 DSPLAY → 点右上角扫一扫 → 手机确认授权」），右侧带橙色扫描光束动画的超大高对比度二维码。',
        '下方按钮具备醒目 10-foot 暖橙焦点发光框，方向键可直接在「模拟手机扫码授权 / 账号密码 / 本地试用」间切换。'
      ],
      interactions: [
        '使用键盘 ↑↓←→ 或鼠标移动焦点，点击「模拟手机已扫码授权」或「跳过登录直接试用」进入 TV 首页。'
      ]
    },
    {
      id: 't-home',
      group: 'tg1',
      groupName: '一 · 客厅扫码登录与首屏',
      shortTitle: 'TV 沉浸式首页',
      title: 'TV 端客厅大屏首页（焦点联动 Hero + 展开式侧栏）',
      codeFile: 'lib/screens/discover_screen.dart · main_screen.dart',
      beforeImg: '../atlas/captures/tv-home.webp',
      shell: 'tv',
      navId: 't-home',
      logicNote: '保持 D-Pad 全键盘导航体系、左侧侧栏收缩/展开、继续观看与聚合推荐轨道不变。',
      padNote: '仅 TV 大屏模式（Android TV / Apple TV / 强制 TV 模式）启用。',
      painPoints: [
        '现版实机图里首页最下方「最近添加」的文字直接被屏幕底边裁掉一半，视觉杂乱！',
        '焦点选中海报时只有一圈细弱白边，客厅三米外很难快速分辨焦点落点；上方 Hero 也不随焦点片源联动。'
      ],
      improvements: [
        '严格控制首页行高与安全边距（Overscan Safe Area），「继续观看」与「最近添加」排布完整不裁切半截文字。',
        '引入「焦点联动 Hero」：遥控器/鼠标移到不同影片海报上时，顶部全屏剧照、片名、4K/豆瓣标签与一句话简介实时平滑切换！',
        '所有可聚焦卡片配备高辨识度「暖珊瑚橙双环发光焦点框 + 1.05x 微微弹出动效」，左侧导航条支持收起图标/展开中文标签。'
      ],
      interactions: [
        '用键盘方向键 ←→↑↓（或鼠标悬停/点击）切换底部「继续观看」里的影片海报，观察顶部全屏 Hero 剧照与简介实时切换！点击左侧导航条体验展开/切换页面。'
      ]
    },
    {
      id: 't-library',
      group: 'tg1',
      groupName: '一 · 客厅扫码登录与首屏',
      shortTitle: 'TV 媒体库海报墙',
      title: 'TV 端大字体媒体库分类浏览',
      codeFile: 'lib/screens/libraries/libraries_screen.dart · library_browse_tab.dart',
      beforeImg: '../atlas/captures/tv-library-browse.webp',
      shell: 'tv',
      navId: 't-library',
      logicNote: '保持全库浏览、分类过滤、筛选排序与 D-Pad 焦点记忆。',
      padNote: 'TV 端 5 列大海报 + 大间距，确保遥控器上下左右移动无跳跃错位。',
      painPoints: [
        '现版 TV 媒体库文字偏小、顶部英文「Genres」未翻译，焦点移动时缺乏明确的视觉高亮和当前总数反馈。'
      ],
      improvements: [
        '顶部大号「分类标签条（全部 / 电影 / 电视剧 / 动漫 / 类型）」全中文化，配合清晰的暖橙焦点高亮框。',
        '底部 5 列海报采用宽松间距（16px），焦点卡片自动放大弹出并显示底部的规格与片源标签。'
      ],
      interactions: [
        '通过方向键或点击切换顶部分类标签（全部/电影/电视剧/类型）实时过滤海报，点击海报进入 TV 详情页。'
      ]
    },
    {
      id: 't-collection',
      group: 'tg1',
      groupName: '一 · 客厅扫码登录与首屏',
      shortTitle: 'TV 合集片单',
      title: 'TV 端专题合集客厅浏览页',
      codeFile: 'lib/screens/collection_detail_screen.dart',
      beforeImg: '../atlas/captures/tv-collection-detail.webp',
      shell: 'tv',
      navId: 't-library',
      logicNote: '保持合集播放、随机播与片单内选片进入详情页逻辑。',
      padNote: 'TV 大屏专属左右/上下大字布局。',
      painPoints: [
        '现版 TV 合集头图按钮太小，三米外不易辨认当前合集包含多少部以及还剩几部未看。'
      ],
      improvements: [
        '顶部精简展示合集海报拼贴 + 大字标题与进度统计 + 「顺序连播 / 随机播放」大号焦点胶囊，下方直接铺开 5 列剧照大卡。'
      ],
      interactions: [
        '点击「顺序连播」进入 TV 播放器，或选中下方任意影片进入 TV 详情页。'
      ]
    },
    {
      id: 't-movie',
      group: 'tg2',
      groupName: '二 · TV 影视详情与直播',
      shortTitle: 'TV 电影详情页',
      title: 'TV 端电影详情页（大字中文焦点按钮 + 版本/演职员直出）',
      codeFile: 'lib/screens/media_detail_screen.dart',
      beforeImg: '../atlas/captures/tv-movie-detail.webp',
      shell: 'tv',
      navId: 't-library',
      logicNote: '保留播放/续播、标记已看、多版本切换与演职员详情，并遵循 D-Pad 焦点链路。',
      padNote: 'TV 专属远距离可读排版。',
      painPoints: [
        '现版实机图里按钮只有 3 个干巴巴的无字小黑圆圈，三米外根本分不清哪个是标记已看、哪个是更多选项！',
        '演职员与版本信息被挤到下一屏，第一屏大片空白浪费。'
      ],
      improvements: [
        '彻底取消纯图标盲盒按钮！主按钮改为高对比暖橙「继续播放 37:18」，旁配带明确中文文字的大号焦点按钮「已看 / 换源 (3) / 更多」。',
        '首屏下半部分直接出「演职员与更多推荐」大卡片横轨，一键下按遥控器即可浏览。'
      ],
      interactions: [
        '点击「继续播放」进入 TV 全屏播放器；点击「换源 (3)」循环切换夸克/NAS/Emby 片源版本；点击「已看」切换状态。'
      ]
    },
    {
      id: 't-series',
      group: 'tg2',
      groupName: '二 · TV 影视详情与直播',
      shortTitle: 'TV 剧集详情与选集',
      title: 'TV 端剧集详情（剧照选集卡 + 一键分季）',
      codeFile: 'lib/screens/media_detail_screen.dart',
      beforeImg: '../atlas/captures/tv-series-detail.webp',
      shell: 'tv',
      navId: 't-library',
      logicNote: '保持分季切换、继续下一集与单集定位播放。',
      padNote: 'TV 专属大尺寸选集横轨，方便遥控器左右连按。',
      painPoints: [
        '现版剧集页按钮同样无文字说明，分季和选集排版不够适合遥控器横向连续点按。'
      ],
      improvements: [
        '顶部直接展示「继续第 3 集 · 14:22」暖橙主按钮与「第一季 / 番外特辑」大字分季芯片，下方横排 16:9 大号选集剧照卡，进度条与「最新」角标三米外清晰可读。'
      ],
      interactions: [
        '点击分季芯片切换剧集列表，点击任意集数剧照卡即可在下方高亮或直接起播。'
      ]
    },
    {
      id: 't-iptv',
      group: 'tg2',
      groupName: '二 · TV 影视详情与直播',
      shortTitle: 'TV 直播 IPTV 频道墙',
      title: 'TV 端 IPTV 直播（大字分组栏 + 3列 10-foot 视觉大卡）',
      codeFile: 'lib/screens/iptv/iptv_screen.dart',
      beforeImg: '../atlas/captures/tv-iptv-channels.webp',
      shell: 'tv',
      navId: 't-iptv',
      logicNote: '保留左分组焦点栏 + 右侧频道网格、收藏置顶、EPG 节目单与多线路切换弹窗。',
      padNote: 'TV 大屏专属 10-foot 卡片，与手机/桌面共享频道色彩与 EPG 视觉语言。',
      painPoints: [
        '现版 TV 实机图里所有频道卡内部几乎空空如也，只有频道名和毫无用处的「live.example」，完全没有节目单和正在播出进度！'
      ],
      improvements: [
        '保留 TV 遥控器最顺手的「左大字分组焦点栏（全部/收藏/央视/卫视/影视）」结构，右侧升级为 3 列 10-foot 氛围直播大卡。',
        '卡片内置大号台标、发光红点+4K/1080P 徽章、当前热播节目两行大字、底边 EPG 进度条与多线路提示，焦点的橙色边框让遥控器换台一目了然！'
      ],
      interactions: [
        '用方向键在左侧分组与右侧 3 列卡片间切换；点击卡片直接进入 TV 全屏直播，或点右上星标切换收藏。'
      ]
    },
    {
      id: 't-player',
      group: 'tg3',
      groupName: '三 · TV 播放器与换台',
      shortTitle: 'TV 全屏视频播放器',
      title: 'TV 端影院播放器（原版按钮布局 + 暖橙焦点与居中弹窗）',
      codeFile: 'lib/screens/video_player_screen.dart · desktop_video_controls.dart',
      beforeImg: '../atlas/captures/tv-player.webp',
      shell: 'bare',
      navId: null,
      logicNote: '100% 保持现版 TV 播放器按钮结构（顶栏返回/片名/时钟；底栏进度条 + 7 键播控 + 结束时间 + 弹幕胶囊 + CC + ⚙）与居中 OverlaySheet 弹窗交互不变。',
      padNote: 'TV 专属 D-Pad 焦点导航，全按钮与弹窗选项键盘可达。',
      painPoints: [
        '现版 TV 播放器按钮结构已满足遥控器左右连按习惯，但焦点圆环偏弱，进度条与设置弹窗纯黑白略显单调。'
      ],
      improvements: [
        '原封不动保留底栏 7 键播控与右侧弹幕/CC/设置图标布局，仅升级为暖珊瑚橙进度条、毛玻璃质感及醒目 10-foot 暖橙焦点圈。',
        '点击弹幕调参 / CC / ⚙ 弹出同款新皮肤居中 OverlaySheet，方便统一维护。'
      ],
      interactions: [
        '点击或方向键聚焦「弹幕调参 / CC / ⚙」打开居中新样式弹窗；点击播放/暂停或弹幕图标实时切换状态。'
      ]
    },
    {
      id: 't-live-player',
      group: 'tg3',
      groupName: '三 · TV 播放器与换台',
      shortTitle: 'TV 直播全屏换台',
      title: 'TV 端直播全屏播放器（原版布局 + 居中选台/切线弹窗）',
      codeFile: 'lib/screens/video_player_screen.dart · parts/live_tv.dart',
      beforeImg: '../atlas/captures/tv-player-channels.webp',
      shell: 'bare',
      navId: null,
      logicNote: '保持原版直播播放器按钮表现（不常驻遮挡左抽屉），点击换台/线路/设置图标按原逻辑弹出居中 OverlaySheet 切台切线。',
      padNote: 'TV 专属大字居中选台与线路弹窗。',
      painPoints: [
        '原版频道与线路切换弹窗内部缺少台标色块和 EPG 节目进度视觉层次。'
      ],
      improvements: [
        '保持直播播放画面完整无常驻遮挡，顶栏提供返回、频道名、时钟与常用控制图标，左下保留 LIVE 标与当前节目提示。',
        '点击「换台列表」或「线路」时弹出新皮肤居中毛玻璃 OverlaySheet，内嵌彩色台标、EPG 进度与暖橙高亮。'
      ],
      interactions: [
        '点击「频道列表」打开居中换台弹窗实时切台；点击「线路」或「⚙ 设置」打开居中切线/设置弹窗。'
      ]
    },
    {
      id: 't-search',
      group: 'tg4',
      groupName: '四 · TV 搜索、挂载与设置',
      shortTitle: 'TV 遥控器键盘搜索',
      title: 'TV 端大格软键盘与首字母快捷搜索',
      codeFile: 'lib/screens/search_screen.dart · tv_keyboard',
      beforeImg: '../atlas/captures/tv-tv-keyboard.webp',
      shell: 'tv',
      navId: 't-search',
      logicNote: '保留 TV 遥控器屏幕键盘输入、拼音首字母或关键词模糊匹配、热词快捷点击与结果直进详情。',
      padNote: 'TV 专属左侧软键盘 + 右侧即时结果双栏。',
      painPoints: [
        'TV 上用五向键打字极慢，现版键盘与结果区视觉割裂，缺少「热门搜索词一键填入」与退格/清空大按钮。'
      ],
      improvements: [
        '左侧集成 TV 专属「26 字母/数字网格键盘 + 大号退格/清空 + 一键热词胶囊（山野 / 春日 / 4K / 纪录片）」，右侧实时更新 3 列大海报结果。'
      ],
      interactions: [
        '点击左侧大号热词胶囊或字母按键拼出关键词（或点「清空」），右侧结果网格实时联动过滤！'
      ]
    },
    {
      id: 't-mounts',
      group: 'tg4',
      groupName: '四 · TV 搜索、挂载与设置',
      shortTitle: 'TV 存储源与扫码代配',
      title: 'TV 端存储挂载管理（大卡 + 手机扫码代配新源）',
      codeFile: 'lib/screens/storage/mounts_screen.dart',
      beforeImg: '../atlas/captures/tv-storage-mounts.webp',
      shell: 'tv',
      navId: 't-mounts',
      logicNote: '保留查看已挂载网盘/NAS、触发刮削扫描与用手机扫码为电视添加/刷新网盘令牌能力。',
      padNote: 'TV 大屏专属，避免用户在电视上用遥控器输入复杂 WebDAV/网盘账号密码。',
      painPoints: [
        '电视端同样显示一条窄竖列，且在电视上配置夸克/阿里云/SMB 密码极其痛苦。'
      ],
      improvements: [
        '左侧 2 列大字挂载源卡片（带品牌彩色图标、连接速度与一键「立即扫描」按钮），右侧固定「用手机扫码为电视添加新片源 / 续期网盘」卡片，手机端配好自动同步上屏！'
      ],
      interactions: [
        '点击任意源卡片的「立即扫描」模拟同步；查看右侧手机扫码代配指引。'
      ]
    },
    {
      id: 't-settings',
      group: 'tg4',
      groupName: '四 · TV 搜索、挂载与设置',
      shortTitle: 'TV 双栏设置中心',
      title: 'TV 端 10-foot 双栏设置与性能/OLED 推荐',
      codeFile: 'lib/screens/settings/settings_screen.dart',
      beforeImg: '../atlas/captures/tv-settings-hub.webp',
      shell: 'tv',
      navId: 't-settings',
      logicNote: '保留主题模式、低端 TV 动效降级（MonoMotion）、音频源码直通、帧率匹配、遥控被控与 IPTV 管理入口。',
      padNote: 'TV 专属大字号焦点双栏设置。',
      painPoints: [
        '现版设置同样是一整排 1280px 细长黑条，字号在三米外偏小，低端电视动效降级与 OLED 推荐入口不直观。'
      ],
      improvements: [
        '升级为大字号 TV 双栏设置：左侧 5 大焦点分类，右侧大卡片配置项（含「OLED 纯黑客厅推荐」「影院深色」「清透浅色」一键实时换肤，以及「低端 TV 动效档位」切换）。'
      ],
      interactions: [
        '切换左侧设置分类；在右侧一键切换主题或拨动「硬件解码 / 音频源码直通 / 动效降级」选项。'
      ]
    }
  ];

  window.TTWideProto.ICO = ICO;
  window.TTWideProto.ico = ico;
  window.TTWideProto.ART = ART;
  window.TTWideProto.BRAND = BRAND;
  window.TTWideProto.MOVIES = MOVIES;
  window.TTWideProto.SERIES = SERIES;
  window.TTWideProto.UNMATCHED = UNMATCHED;
  window.TTWideProto.SERVERS = SERVERS;
  window.TTWideProto.IPTV_CHANNELS = IPTV_CHANNELS;
  window.TTWideProto.MOUNTS = MOUNTS;
  window.TTWideProto.DOWNLOADS = DOWNLOADS;
  window.TTWideProto.LYRICS = LYRICS;
  window.TTWideProto.DESKTOP_PAGES = DESKTOP_PAGES;
  window.TTWideProto.TV_PAGES = TV_PAGES;
  window.TTWideProto.helpers = { esc: esc };
})();
