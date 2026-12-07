/* ==========================================================================
   TTPlay Mobile UI Redesign (v3 CN) — Icons, Mock Domain Data & 27 Pages
   ========================================================================== */
(function () {
  window.TTMobileProto = window.TTMobileProto || {};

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
    eyeOff: '<path d="M3 3l18 18"/><path d="M10.6 10.6a2 2 0 0 0 2.8 2.8"/><path d="M9.9 5.1A10.4 10.4 0 0 1 12 5c6 0 10 7 10 7a16.8 16.8 0 0 1-3.2 4.1M6.6 6.6C4 8.4 2 12 2 12s4 7 10 7a10.2 10.2 0 0 0 4.4-1"/>',
    photo: '<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="8.5" cy="9" r="1.5"/><path d="m21 16-5-5L5 20"/>',
    user: '<circle cx="12" cy="8" r="4"/><path d="M4 20c0-3.5 3.6-6 8-6s8 2.5 8 6"/>',
    clock: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/>',
    cc: '<rect x="2.5" y="5" width="19" height="14" rx="2.5"/><path d="M10.2 10.2a2 2 0 1 0 0 3.6M16.5 10.2a2 2 0 1 0 0 3.6"/>',
    rotLock: '<rect x="7" y="4" width="10" height="16" rx="2" transform="rotate(-12 12 12)"/><path d="M16 4v4h4"/>',
    moon: '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79Z"/>',
    speed: '<path d="M12 14l4-4"/><path d="M3.34 19a10 10 0 1 1 17.32 0"/>',
    zoom: '<circle cx="11" cy="11" r="7"/><path d="m20 20-3.5-3.5M11 8v6M8 11h6"/>',
    hardDrive: '<rect x="3" y="13" width="18" height="8" rx="2"/><path d="M5.45 5.11 2 13v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.45-7.89A2 2 0 0 0 16.76 4H7.24a2 2 0 0 0-1.79 1.11Z"/><circle cx="7.5" cy="17" r="1" fill="currentColor"/><circle cx="11.5" cy="17" r="1" fill="currentColor"/>',
    sidebarToggle: '<rect x="3" y="4" width="18" height="16" rx="2.5"/><path d="M9 4v16"/>',
    fullscreen: '<path d="M8 3H5a2 2 0 0 0-2 2v3M21 8V5a2 2 0 0 0-2-2h-3M3 16v3a2 2 0 0 0 2 2h3M16 21h3a2 2 0 0 0 2-2v-3"/>',
    devices: '<rect x="2" y="4" width="14" height="10" rx="2"/><path d="M6 18h6M9 14v4"/><rect x="15" y="9" width="7" height="12" rx="1.8"/>'
  };

  function ico(name, size) {
    const s = size || 18;
    const d = ICO[name] || ICO.info;
    return '<svg width="' + s + '" height="' + s + '" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + d + '</svg>';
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
    ttplay: '../../assets/ttplay_icon.png',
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
      progress: 0,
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
      resumeText: 'S1E3 14:22',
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
      summary: '四位音乐人沿着茶马古道采风十城的纪实音综。'
    }
  ];

  const UNMATCHED = [
    {
      id: 'u1',
      filename: 'Shan.Ye.Lai.Xin.2025.2160p.WEB-DL.DDP5.1.H265.mkv',
      source: '夸克网盘 · /我的网盘/待整理',
      size: '8.20 GB',
      reason: '文件名含过多压制组后缀，未能自动匹配'
    },
    {
      id: 'u2',
      filename: 'ChunRi.SP01.1080p.AAC.mp4',
      source: '家庭 NAS · /Downloads/剧集',
      size: '1.84 GB',
      reason: '特辑编号与正片季数不符'
    },
    {
      id: 'u3',
      filename: 'HeXi.Corridor.E04.4K.Remux.mkv',
      source: '115 网盘 · /纪录片/河西',
      size: '11.40 GB',
      reason: '缺少剧名年份，候选存在多个同名纪录片'
    }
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
        { id: 'l7', name: 'Movies', count: 430 },
        { id: 'l8', name: 'TV Shows', count: 112 }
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
    {
      id: 'mt1',
      name: '主力夸克网盘',
      kindLabel: '夸克网盘 · 会员',
      icon: BRAND.quark,
      status: '在线 · 令牌剩余 28 天',
      path: '/影视收藏',
      usedLabel: '已用 4.70 TB / 总容量 6.00 TB',
      quotaPct: 78,
      videoCount: 328,
      speed: '4K 直链正常',
      supportsIncremental: true,
      synced: true,
      files: [
        { name: '4K 杜比视界原盘', isDir: true, meta: '文件夹 · 18 项', date: '今天 16:08' },
        { name: '山野来信 (2025).2160p.DV.mkv', isDir: false, meta: '8.20 GB · HEVC · 4K', date: '今天 14:22', page: 'p-movie', mediaId: 'm1' },
        { name: '春日列车 · 第一季', isDir: true, meta: '文件夹 · 16 集', date: '昨天 22:10', page: 'p-series', mediaId: 's1' },
        { name: '雨夜回声.4K.HDR.mkv', isDir: false, meta: '12.60 GB · HEVC · 4K', date: '12-05', page: 'p-movie', mediaId: 'm3' },
        { name: '海岸灯塔.2026.Remux.mkv', isDir: false, meta: '16.40 GB · 杜比全景声', date: '12-03', page: 'p-movie', mediaId: 'm6' }
      ]
    },
    {
      id: 'mt2',
      name: '阿里云盘资源库',
      kindLabel: '阿里云盘 · 授权',
      icon: BRAND.aliyun,
      status: '在线 · 令牌正常',
      path: '/阿里云盘/剧集与电影',
      usedLabel: '已用 517.15 GB / 总容量 3.79 TB',
      quotaPct: 14,
      videoCount: 142,
      speed: '不支持增量扫描',
      supportsIncremental: false,
      synced: true,
      files: [
        { name: '粉墨人间 (2024).2160p.mkv', isDir: false, meta: '9.80 GB · HEVC · 4K', date: '昨天 19:30', page: 'p-movie', mediaId: 'm4' },
        { name: '夜渡归舟 · 完整全集', isDir: true, meta: '文件夹 · 18 集', date: '12-04', page: 'p-series', mediaId: 's3' },
        { name: '国语经典老电影收藏', isDir: true, meta: '文件夹 · 42 项', date: '11-28' }
      ]
    },
    {
      id: 'mt3',
      name: '家庭 NAS 影音',
      kindLabel: 'SMB 局域网',
      icon: null,
      icoName: 'server',
      status: '内网直连 · 192.168.1.20',
      path: '//nas/Media/4K_Collection',
      usedLabel: '共享空间 11.2 TB / 16.0 TB',
      quotaPct: 70,
      videoCount: 216,
      speed: '千兆局域网直连',
      supportsIncremental: false,
      synced: true,
      files: [
        { name: '落日渡口.1080p.BluRay.mkv', isDir: false, meta: '6.10 GB · H.264 · 1080P', date: '今天 09:40', page: 'p-movie', mediaId: 'm2' },
        { name: '江南铁路纪录片合集', isDir: true, meta: '文件夹 · 10 集', date: '12-01', page: 'p-series', mediaId: 's4' },
        { name: '原盘无损音轨演示包', isDir: true, meta: '文件夹 · 24 项', date: '11-19' }
      ]
    },
    {
      id: 'mt4',
      name: '115 典藏纪录片',
      kindLabel: '115 网盘',
      icon: BRAND.pan115,
      status: '令牌即将过期（建议刷新）',
      path: '/纪录片与动画',
      usedLabel: '已用 2.15 TB / 总容量 8.00 TB',
      quotaPct: 27,
      videoCount: 64,
      speed: '需续期 · 仅全盘扫描',
      supportsIncremental: false,
      warn: true,
      synced: false,
      files: [
        { name: '风过沙丘.4K.60fps.mkv', isDir: false, meta: '14.20 GB · 60fps', date: '12-02', page: 'p-movie', mediaId: 'm5' },
        { name: '秋日私语 · 番剧收藏', isDir: true, meta: '文件夹 · 12 集', date: '11-26', page: 'p-series', mediaId: 's2' }
      ]
    }
  ];

  const DOWNLOADS = {
    queue: [
      { id: 'd1', title: '春日列车 · S1E04 雨停时', source: '夸克网盘', size: '1.24 GB / 1.85 GB', speed: '18.6 MB/s', pct: 67, state: 'downloading', poster: ART.train },
      { id: 'd2', title: '山野来信 · 4K 杜比视界', source: '家庭 NAS', size: '等待中 · 仅 Wi-Fi 下载', speed: '队列第 2 位', pct: 0, state: 'queued', poster: ART.mountains }
    ],
    series: [
      { id: 'ds1', title: '春日列车', sub: '已缓存 3 集 · 4.82 GB', poster: ART.train, source: '夸克网盘' },
      { id: 'ds2', title: '秋日私语', sub: '已缓存 12 集全 · 9.60 GB', poster: ART.autumn, source: '夸克网盘' }
    ],
    movies: [
      { id: 'dm1', title: '落日渡口', sub: '1080P · 3.40 GB · 未看', poster: ART.ferry, source: '家庭 NAS' },
      { id: 'dm2', title: '粉墨人间', sub: '4K · 9.80 GB · 已看 80%', poster: ART.opera, source: '阿里云盘' },
      { id: 'dm3', title: '雨夜回声', sub: '4K HDR · 12.6 GB · 未看', poster: ART.rain, source: '夸克网盘' }
    ],
    music: [
      { id: 'da1', title: '江南铁路原声带 OST', sub: '14 首 · FLAC 无损 · 620 MB', poster: ART.train },
      { id: 'da2', title: '山村旧事电影配乐集', sub: '11 首 · FLAC · 410 MB', poster: ART.mountains }
    ]
  };

  const PAGES = [
    // 模块一：启动与账号扫码
    {
      id: 'auth-entry',
      group: 'm1',
      groupName: '一 · 启动与账号扫码',
      shortTitle: '欢迎引导页',
      title: '启动欢迎与模式引导',
      codeFile: 'lib/screens/auth_screen.dart',
      beforeImg: '../atlas/captures/phone-auth-entry.webp',
      orientation: 'portrait',
      activeTab: null,
      logicNote: '保留本机独立使用与云账号同步双路径，零强制登录门槛。',
      painPoints: [
        '现版纯黑背景 + 孤立白胶囊按钮，首次打开像命令行工具，缺乏私人影院质感。',
        '两个入口文案与下方小字分离，新用户不容易理解「本机库 vs 云同步」的区别。'
      ],
      improvements: [
        '采用电影海报微光氛围背景 + TTPlay 品牌视觉锚点，第一印象更有质感。',
        '将「立即本地使用（免登录）」与「登录 TTPlay 云同步」做成两张带说明徽章的清晰路径卡。',
        '支持在入口直接点击「扫一扫电视/电脑端登录码」或查看隐私说明。'
      ],
      interactions: [
        '点击「直接进入本机媒体库」可直接进入手机首页。',
        '点击「登录 / 注册 TTPlay 账号」前往登录表单页。'
      ]
    },
    {
      id: 'auth-login',
      group: 'm1',
      groupName: '一 · 启动与账号扫码',
      shortTitle: '登录与注册',
      title: '账号密码登录 / 注册',
      codeFile: 'lib/screens/auth/self_hosted_login_screen.dart',
      beforeImg: '../atlas/captures/phone-auth-password.webp',
      orientation: 'portrait',
      activeTab: null,
      logicNote: '保持自建节点地址 + 账号密码登录/注册校验逻辑不变。',
      painPoints: [
        '现版实机截图中「用户名」浮动标签直接压在圆角输入框左上角边框上，视觉割裂。',
        '节点连接状态卡片、分段开关和输入框圆角/间距不够统一，底部缺乏快捷找回/演示提示。'
      ],
      improvements: [
        '改为独立外置标签（用户名 / 密码），彻底解决 Material 浮动 label 压框问题。',
        '顶部精简节点胶囊展示当前服务器（支持切换自定义服务器地址），分段切换更顺手。',
        '加入密码可见切换、报错温和提示条及「一键填充演示账号」体验按钮。'
      ],
      interactions: [
        '切换顶部「登录账号 / 注册新账号」查看对应表单项。',
        '点击「立即登录」将切换为已登录态并跳转到首页。'
      ]
    },
    {
      id: 'auth-qr',
      group: 'm1',
      groupName: '一 · 启动与账号扫码',
      shortTitle: '扫一扫授权登录',
      title: '扫一扫授权电视 / 电脑登录',
      codeFile: 'lib/screens/auth/account_qr_screen.dart',
      beforeImg: '../atlas/captures/phone-auth-consent.webp',
      orientation: 'portrait',
      activeTab: null,
      logicNote: '保持相机扫码 / 相册选图识别二维码，并弹出设备确认 Sheet 的完整链路。',
      painPoints: [
        '现版把相册选图藏在右上角小图标，扫码取景框周边缺乏中国人熟悉的微信式视觉提示。',
        '确认弹窗顶部标题「登录这台电视？」与下方服务器列表全靠纯文本堆叠，缺乏重点设备徽章。'
      ],
      improvements: [
        '微信式四角高亮扫描取景框，底部直接提供「手电筒」与「从相册选二维码」大按钮。',
        '识别成功后弹出高对比毛玻璃设备确认单，高亮显示设备图标（客厅电视 Android TV）、服务器与账号。'
      ],
      interactions: [
        '点击页面中的「模拟识别电视二维码」或取景框，立即弹出设备授权确认底栏。',
        '点击「确认授权登录」触发成功反馈并返回。'
      ]
    },
    {
      id: 'home-empty',
      group: 'm1',
      groupName: '一 · 启动与账号扫码',
      shortTitle: '首次空状态引导',
      title: '未挂载任何源的空状态首页',
      codeFile: 'lib/screens/phone/phone_library_screen.dart',
      beforeImg: '../atlas/captures/phone-home.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '当本地与云端挂载均为空时展示，引导添加网盘/本地存储或连接外部服务器。',
      painPoints: [
        '现版只给一个「添加媒体源」单按钮，想连 Emby/Jellyfin 的用户不知道要去第二个 Tab 找。',
        '缺乏网盘品牌图标暗示，新用户不知道 TTPlay 支持夸克/阿里/115/SMB 等主流国内存储。'
      ],
      improvements: [
        '借鉴参考图3（VidHub 空态）：双路径主按钮「添加网盘 / 本地文件源」与「连接 Emby / Jellyfin 服务器」。',
        '上方横排展示支持的官方彩色存储图标（夸克、阿里、百度、115、SMB、WebDAV），一目了然。'
      ],
      interactions: [
        '点击「添加网盘 / 本地文件源」直接跳往添加存储页。',
        '点击「连接 Emby / Jellyfin」直接跳往添加外部服务器页。'
      ]
    },

    // 模块二：首页与影视库浏览
    {
      id: 'home',
      group: 'm2',
      groupName: '二 · 首页与影视库浏览',
      shortTitle: '影视库首页·全部',
      title: '影视库首页（Tab 1）',
      codeFile: 'lib/screens/phone/phone_library_screen.dart',
      beforeImg: '../atlas/captures/phone-home.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持顶栏操作、横向分类胶囊（全部/电影/电视剧/动漫/综艺/未匹配）、继续观看与 Hub 分组逻辑不变。',
      painPoints: [
        '现版实机图里首页经常直接从「最近添加」开始，缺少「扫一扫」快捷入口；扫一扫藏在头像二级菜单里太深。',
        '原版底部导航栏是死板纯黑底，底部安全区利用率低，海报下文字紧贴图片底边缺乏呼吸感。',
        '「未匹配」放在横向分类胶囊末尾被截断成「未匹」，刮削失败的文件极易被用户忽略。'
      ],
      improvements: [
        '顶栏右侧重构为高频三联：「扫一扫」（直达电视扫码授权）+「下载」（带进行中角标）+「头像菜单」。',
        '「继续观看」改为 16:9 露出右侧下一张卡片 15% 的横滑流，直觉提示可左右滑动，带片源小标与直观进度条。',
        '未匹配数量超过 0 时，在首页出现轻量可关闭琥珀色提醒条「有 3 个文件未匹配影视信息 · 去人工纠偏」。',
        '海报下方增加 6px 呼吸间距，片名加粗、年份弱化，采用底部悬浮圆角毛玻璃 Dock。'
      ],
      interactions: [
        '点击顶栏「扫一扫」图标、下载图标、右上角头像弹出相应页面/菜单。',
        '点击横向分类胶囊（电影/电视剧）进入分类浏览；点击琥珀提醒条进入未匹配纠偏。',
        '点击「继续观看」卡片或任一海报进入电影/剧集详情。'
      ]
    },
    {
      id: 'category',
      group: 'm2',
      groupName: '二 · 首页与影视库浏览',
      shortTitle: '分类网格浏览',
      title: '电影 / 电视剧分类浏览页',
      codeFile: 'lib/screens/libraries/tabs/library_browse_tab.dart',
      beforeImg: '../atlas/captures/phone-phone-category.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持现有分组/筛选/排序/视图切换/字母跳转逻辑不变，仅提升信息直露度与抽屉交互效率。',
      painPoints: [
        '现版「电影」页看不到当前共多少部影片，也不知道当前按什么排序、有没有开过滤，全靠点右上角小图标盲猜。',
        '排序/筛选/分组被拆成 3 层菜单点来点去，不符合国内爱奇艺/腾讯视频/VidHub 单屏条件筛选习惯。'
      ],
      improvements: [
        '分类胶囊下方直露单行工具条：左侧显示总数与当前排序（如「共 148 部 · 最近添加 ▾」），右侧一键切换「复合筛选」「网格/列表视图」。',
        '点击「筛选」弹出单屏复合条件抽屉（排序、观看状态、片源类型、年份、地区一屏全选），无需三级跳转。',
        '右侧增加轻量化 A–Z 拼音/字母悬浮索引条（仅展示字母，不遮挡海报操作）。'
      ],
      interactions: [
        '点击「复合筛选」按钮弹出单屏中式复合筛选抽屉，支持实时勾选并应用。',
        '点击「视图切换」按钮可在三列海报墙与图文详情列表间实时切换。'
      ]
    },
    {
      id: 'unmatched',
      group: 'm2',
      groupName: '二 · 首页与影视库浏览',
      shortTitle: '未匹配人工纠偏',
      title: '未匹配文件与手动匹配',
      codeFile: 'lib/screens/storage/manual_match_dialog.dart',
      beforeImg: '../atlas/captures/phone-plex-match.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持手动搜索 TMDB/Bangumi 候选片源并绑定文件的原有数据流。',
      painPoints: [
        '现版未匹配入口隐蔽，手机小屏上直接看超长英文压制文件名（如 2160p.WEB-DL...）很难看清属于哪部片和哪个网盘。',
        '匹配搜索框与结果列表缺乏海报缩略图对比，容易选错同名翻拍剧。'
      ],
      improvements: [
        '以卡片高亮展示原始文件名、文件大小及完整网盘/NAS 所在目录，支持一键复制关键词。',
        '点击「搜索匹配」弹出半屏图文候选列表，展示海报、年份、导演与来源（TMDB/豆瓣），点选即完成绑定并移出队列。'
      ],
      interactions: [
        '点击任一条目右侧「匹配剧名」弹出图文候选搜索底栏，点击候选即可完成纠偏演示。'
      ]
    },
    {
      id: 'collection',
      group: 'm2',
      groupName: '二 · 首页与影视库浏览',
      shortTitle: '合集与片单详情',
      title: '合集 / 播放列表详情页',
      codeFile: 'lib/screens/collection_detail_screen.dart',
      beforeImg: '../atlas/captures/phone-collection-detail.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持合集播放、随机连播、批量下载与排序管理功能不变。',
      painPoints: [
        '现版合集页顶部仅靠纯色背景配小图标，缺少电影专题片单的仪式感与整体观看进度统计。'
      ],
      improvements: [
        '采用电影剧照渐变模糊头图 + 片单统计胶囊（共 6 部 · 已看 2 部 · 约 10.5 小时）。',
        '主操作区直露「顺序连播」「随机播放」「整单离线」三联按钮，下方片单列表展示清晰片源与进度。'
      ],
      interactions: [
        '点击片单内任一影片可跳转到电影详情页，点击「顺序连播」直接打开横屏播放器。'
      ]
    },
    {
      id: 'library-manage',
      group: 'm2',
      groupName: '二 · 首页与影视库浏览',
      shortTitle: '影视库显示管理',
      title: '影视库分类管理与排序',
      codeFile: 'lib/widgets/library_management_sheet.dart',
      beforeImg: '../atlas/captures/phone-library-picker.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持隐藏/显示媒体库、调整各库排列顺序逻辑不变。',
      painPoints: [
        '现版作为小弹窗列表展示，难以分辨「本机/云盘库」和「外部 Emby 服务器库」。'
      ],
      improvements: [
        '清晰按「我的本机与网盘库」「外部服务器库」分组，右侧提供大尺寸拖拽把手与 iOS 风格显示开关。'
      ],
      interactions: [
        '可点击右侧开关实时开启/隐藏对应媒体库分类。'
      ]
    },

    // 模块三：影视详情、选集与演职员
    {
      id: 'movie-detail',
      group: 'm3',
      groupName: '三 · 影视详情与演职员',
      shortTitle: '电影详情页',
      title: '电影详情页（多版本与规格）',
      codeFile: 'lib/screens/media_detail_screen.dart',
      beforeImg: '../atlas/captures/phone-movie-detail.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保留播放、下载、已看标记、评分、添加片单、多版本切换与文件信息全套能力。',
      painPoints: [
        '现版顶部剧照 + 居中大字 + 一排无文字纯圆形图标按钮（下载/已看/更多），在手机上辨识成本高，不知是否支持 4K 或来自哪个网盘。',
        '文件信息、外部播放器、跳过片头等常用项全部堆在「⋮ 更多」十行长菜单里。'
      ],
      improvements: [
        '左对齐电影感 Hero：背景渐变剧照 + 左侧带阴影小海报 + 右侧片名与精简「年份 · 时长 · 类型」单行信息。',
        '评分独立呈现：TMDB + 豆瓣双评分徽章 + 「我来打分」快捷入口。',
        '大主按钮明确标出「继续播放 · 37:18」，下方四联均带中文短标签（下载 / 已看 / 加片单 / 更多）。',
        'Play 下方新增显性「片源与规格胶囊条」：直接显示「夸克网盘 · 4K 杜比视界 · 8.20 GB · 3 个版本 ▾」，一键弹窗对比并切换版本或看文件详情。'
      ],
      interactions: [
        '点击「继续播放」直接进入横屏播放器；点击「片源与版本条」弹出多版本对比与中文化文件参数抽屉。',
        '点击「已看」「下载」「更多」或演职员头像均有真实交互响应。'
      ]
    },
    {
      id: 'series-detail',
      group: 'm3',
      groupName: '三 · 影视详情与演职员',
      shortTitle: '剧集详情与选集',
      title: '电视剧详情页（中式选集格）',
      codeFile: 'lib/screens/media_detail_screen.dart',
      beforeImg: '../atlas/captures/phone-series-detail.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持多季切换、分集列表、已看进度、跳过片头片尾设置与防剧透隐藏逻辑不变。',
      painPoints: [
        '现版剧集页每集都用占满整屏宽度的横图+两行简介纵向排开，如果是 40 集国产剧要滑到天荒地老！',
        '主播放按钮只写了「S1E3」，对普通国内用户不如「继续观看 第3集 · 14:22」直观。'
      ],
      improvements: [
        '专为中文追剧习惯增加「数字选集格 / 图文详情」双视图默认切为「数字选集格」，一屏显示 15~20 集，已看变灰、在看高亮带进度条、新更集带角标。',
        '选集栏右侧直露「跳过片头/片尾」快捷胶囊和「防剧透模糊」开关，无需翻菜单。',
        '季切换采用轻量胶囊（第一季 · 16集 / 番外特辑），多版本来源清晰可见。'
      ],
      interactions: [
        '点击「数字网格 / 图文详情」可实时切换选集排版；点击任意集数直接定位或进入播放。',
        '点击「跳过片头片尾」胶囊弹出秒级滑块设置。'
      ]
    },
    {
      id: 'actor-detail',
      group: 'm3',
      groupName: '三 · 影视详情与演职员',
      shortTitle: '演职员详情页',
      title: '演职员主页与参演作品',
      codeFile: 'lib/screens/actor_media_screen.dart',
      beforeImg: '../atlas/captures/phone-actor-detail.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持展示演职员资料及本库/外部服务器关联作品列表逻辑不变。',
      painPoints: [
        '现版「4 个标题」属于英文 "4 titles" 的直译机翻，中文极其生硬；出生信息字段缺少分隔导致排版紧凑。'
      ],
      improvements: [
        '修正机翻文案为「库内共 4 部作品」，出生日期与出生地整理为清晰的胶囊标签。',
        '支持按「全部 / 电影 / 电视剧」快速过滤该演员参演的库内作品。'
      ],
      interactions: [
        '点击下方类型过滤胶囊或任意作品海报可跳转详情。'
      ]
    },
    {
      id: 'music-now',
      group: 'm3',
      groupName: '三 · 影视详情与演职员',
      shortTitle: '音频正在播放',
      title: '音乐 / 原声带播放页',
      codeFile: 'lib/screens/music/now_playing_screen.dart',
      beforeImg: '../atlas/captures/phone-music-now.webp',
      orientation: 'portrait',
      activeTab: null,
      logicNote: '保持专辑封面/歌词视图、循环模式、音质标识与播放队列逻辑不变。',
      painPoints: [
        '现版音乐播放页仅在纯黑底上堆叠控件，缺乏沉浸式专辑流光氛围，歌词入口不够明显。'
      ],
      improvements: [
        '提取封面暖色氛围径向渐变背景，支持点击封面与动态滚动歌词页平滑切换。',
        '底部明确标注音频格式（FLAC 24bit/96kHz）与「播放队列」上拉入口。'
      ],
      interactions: [
        '点击唱片封面可在「封面视图」与「逐行歌词视图」间切换；支持切换播放暂停与队列抽屉。'
      ]
    },

    // 模块四：手机全屏播放器（横屏）
    {
      id: 'player',
      group: 'm4',
      groupName: '四 · 手机全屏横屏播放器',
      shortTitle: '横屏视频播放器',
      title: '横屏播放器（原版按钮布局 + 新皮肤居中弹窗）',
      codeFile: 'lib/widgets/video_controls/mobile_video_controls.dart',
      beforeImg: '../atlas/captures/phone-player.webp',
      orientation: 'landscape',
      activeTab: null,
      logicNote: '100% 保留现版手机横屏播放器按钮布局（顶栏返回/片名/时钟/弹幕胶囊/CC/设置/旋转锁/屏幕锁；屏中上个/暂停/下个三圆钮；底部全宽进度条与结束时间）及居中 OverlaySheet 弹窗行为。',
      painPoints: [
        '现版播放器的手势、控制布局与居中 OverlaySheet 已高度成熟，唯独进度条、圆钮质感与纯黑弹窗缺乏品牌暖橙与毛玻璃统一感。'
      ],
      improvements: [
        '完全保留原有全部按钮位置与触发逻辑不变，方便后续沿用 mobile_video_controls 代码直接微调。',
        '统一视觉皮肤：暖珊瑚橙进度条与竖杆滑块、毛玻璃悬浮圆钮、以及品牌暖橙高亮的居中 OverlaySheet（弹幕三标签 / 音频字幕双栏 / 播放设置列表）。'
      ],
      interactions: [
        '点击右上角「弹幕开关 / 弹幕调参」「CC（音频和字幕）」「⚙（播放设置）」体验对应居中 OverlaySheet 弹窗；点击屏幕中央三圆钮控制暂停播放。'
      ]
    },
    {
      id: 'live-player',
      group: 'm4',
      groupName: '四 · 手机全屏横屏播放器',
      shortTitle: '直播全屏播放器',
      title: 'IPTV 直播横屏播放器（原版布局 + 居中选台切线）',
      codeFile: 'lib/screens/video_player_screen.dart',
      beforeImg: '../atlas/captures/phone-player-channels.webp',
      orientation: 'landscape',
      activeTab: null,
      logicNote: '保持原版直播播放器按钮表现与居中 OverlaySheet 选台/切线交互不变，仅升级暖橙视觉与毛玻璃弹窗样式。',
      painPoints: [
        '原版直播换台与切线弹窗样式略显单调，缺少频道彩色台标与 EPG 进度提示。'
      ],
      improvements: [
        '保持顶栏控制、屏幕中央播放暂停圆钮与左下 LIVE + 当前节目/线路入口不变。',
        '点击换台或线路时弹出新皮肤居中 OverlaySheet，内嵌彩色台标与 EPG 节目单，不常驻遮挡直播画面。'
      ],
      interactions: [
        '点击右上角「频道列表」或左下「线路」打开居中弹窗切换频道与线路；点击星标收藏当前频道。'
      ]
    },

    // 模块五：服务器与直播
    {
      id: 'servers',
      group: 'm5',
      groupName: '五 · 外部服务器与 IPTV 直播',
      shortTitle: '外部服务器列表',
      title: '外部服务器页（Tab 2）',
      codeFile: 'lib/screens/phone/phone_servers_screen.dart',
      beforeImg: '../atlas/captures/phone-server-connections.webp',
      orientation: 'portrait',
      activeTab: 'servers',
      logicNote: '保持 Emby / Jellyfin / Plex 外部媒体服务器连接、在线检测、管理与添加逻辑。',
      painPoints: [
        '现版卡片仅显示服务器名字和灰白小标签，媒体库名称只能挤成一行小字，想看「4K 原盘电影」必须先点进去再选库。'
      ],
      improvements: [
        '使用官方彩色 Emby / Jellyfin / Plex 品牌角标 + 带在线延迟呼吸灯的状态胶囊（已连接 · 12ms）。',
        '卡片底部直露该服务器下的媒体库快捷胶囊（如「4K 原盘电影 148」「热播剧集 64」），点胶囊直接一步直达该库浏览！'
      ],
      interactions: [
        '点击服务器卡片或其中任意一个「媒体库快捷胶囊」直接进入服务器浏览页。',
        '点击右上角「+」跳往添加外部服务器页。'
      ]
    },
    {
      id: 'server-browse',
      group: 'm5',
      groupName: '五 · 外部服务器与 IPTV 直播',
      shortTitle: '服务器媒体库浏览',
      title: '服务器库内部分类与标签页',
      codeFile: 'lib/screens/phone/phone_servers_screen.dart',
      beforeImg: '../atlas/captures/phone-browse-options.webp',
      orientation: 'portrait',
      activeTab: 'servers',
      logicNote: '保持媒体库切换、推荐/浏览/合集/播放列表/类型（Genres）五大视图及筛选排序不变。',
      painPoints: [
        '现版实机图里顶部同时堆了两排外观完全一样的圆角胶囊（上排选库、下排选推荐/浏览），视觉极易混淆！',
        '下排最后一个标签直接漏翻成英文「Genres」，与旁边中文「合集 / 播放列表」混排。'
      ],
      improvements: [
        '彻底解决双排撞脸胶囊：顶栏标题直接做成可点击下拉选择器「家庭影音 · 4K原盘电影 ▾」，释放一行宝贵屏幕高度。',
        '二级视图统一改为清晰下划线标签栏：「推荐 / 全部 / 合集 / 播放列表 / 类型」，全部中文化。'
      ],
      interactions: [
        '点击顶栏「4K 原盘电影 ▾」可下拉切换同服务器的其它媒体库；点击下划线标签切换推荐/全部/类型视图。'
      ]
    },
    {
      id: 'server-add',
      group: 'm5',
      groupName: '五 · 外部服务器与 IPTV 直播',
      shortTitle: '添加外部服务器',
      title: '连接 Emby / Jellyfin 向导',
      codeFile: 'lib/screens/settings/add_connection_screen.dart',
      beforeImg: '../atlas/captures/phone-server-picker.webp',
      orientation: 'portrait',
      activeTab: 'servers',
      logicNote: '保持服务器地址连接、账号密码登录与快速连接（Quick Connect）双方式。',
      painPoints: [
        '现版先给一张空荡荡的二选一黑屏页，点进去再填长表单；局域网已有的 Emby/Jellyfin 也缺少自动扫描提示。'
      ],
      improvements: [
        '顶置「局域网自动发现」扫描卡片，一键点击即可自动填好内网 IP 与端口。',
        '下方直接集成 Emby / Jellyfin 品牌切换芯片 + 服务器地址/账号密码表单，并支持切换「快速连接授权码」登录。'
      ],
      interactions: [
        '可切换 Emby / Jellyfin 类型、一键填充局域网发现的服务器地址或切换快速连接方式。'
      ]
    },
    {
      id: 'iptv',
      group: 'm5',
      groupName: '五 · 外部服务器与 IPTV 直播',
      shortTitle: 'IPTV 直播频道',
      title: 'IPTV 直播页与源管理（Tab 3）',
      codeFile: 'lib/screens/iptv/iptv_screen.dart',
      beforeImg: '../atlas/captures/phone-iptv-channels.webp',
      orientation: 'portrait',
      activeTab: 'iptv',
      logicNote: '保持 M3U/TXT 多订阅源切换、收藏分组、EPG 节目单、多线路选择与搜索功能不变。',
      painPoints: [
        '现版手机端照搬平板双栏，左侧固定占掉 136px 宽的分组栏，导致右侧频道卡只剩两百像素宽，频道名和 EPG 节目单几乎全被挤没！',
        '现版每个频道卡里强行展示「live.example」域名，既浪费高度又暴露无意义链接；多线路只能长按弹框选。'
      ],
      improvements: [
        '彻底移除手机端挤压视角的左侧边栏！改为顶部「直播源下拉条 + 横向分组胶囊（带数量徽标：全部/收藏/央视频道/地方卫视/影视轮播）」。',
        '频道展示升级为双列视觉卡片网格：上半部分采用频道品牌色氛围头图，集成实时直播红点、清晰度标签（4K HDR / 1080P）、台标徽章、播放图标、右上角一键收藏与底边 EPG 节目进度条；下半部分展示频道名、双行 EPG 正在播出内容（高亮开播时间）、所属分组与多线路切线胶囊。',
        '顶部带一键清空搜索栏与频道数/EPG 同步状态条，并内嵌「订阅源管理」入口，随时增删改刷新 M3U 与 EPG。'
      ],
      interactions: [
        '点击横向带数字分组胶囊或搜索频道/节目关键词实时筛选双列卡片，空结果支持一键「清除筛选」。',
        '点击卡片右上角星标实时收藏/取消收藏并联动「收藏」数量；点击右下角「2 线路 ▾」弹出切线底栏；点击卡片主区直接进入全屏直播。'
      ]
    },

    // 模块六：全局搜索与离线下载
    {
      id: 'search',
      group: 'm6',
      groupName: '六 · 全局搜索与离线下载',
      shortTitle: '跨服全局搜索',
      title: '全局搜索（Tab 4）',
      codeFile: 'lib/screens/search_screen.dart',
      beforeImg: '../atlas/captures/phone-search.webp',
      orientation: 'portrait',
      activeTab: 'search',
      logicNote: '保持跨本地库、夸克网盘与外部 Emby/Jellyfin 的并行聚合检索，以及类型/演职员筛选。',
      painPoints: [
        '现版未输入关键词时，整个屏幕中央只有一个大放大镜，极度空旷，不支持搜索历史与快速找片标签。',
        '有结果时，每张结果卡片缺少清晰的「片源位置徽章」（不知道搜出来的是夸克里的还是 NAS 里的）。'
      ],
      improvements: [
        '空闲态升级为国内视频 App 标配：带可清空的「最近搜索历史胶囊」+「快捷类型找片入口（4K 电影 / 豆瓣高分 / 热门国剧 / 动画番剧）」。',
        '结果态增加「全部 / 电影 / 剧集 / 演职员」筛选条 + 横向演职员头像栏 + 每条结果明确标注片源（夸克网盘 / 家庭 NAS / Emby）与规格。'
      ],
      interactions: [
        '支持在搜索框直接打字实时搜索，点击「清空」可切换到空闲态查看历史与快捷找片。'
      ]
    },
    {
      id: 'downloads',
      group: 'm6',
      groupName: '六 · 全局搜索与离线下载',
      shortTitle: '离线下载中心',
      title: '离线下载与空间管理',
      codeFile: 'lib/screens/downloads/downloads_screen.dart',
      beforeImg: '../atlas/captures/phone-downloads-films.webp',
      orientation: 'portrait',
      activeTab: 'discover',
      logicNote: '保持下载队列、电视剧/电影/音乐分类管理、仅 Wi-Fi 下载与同步规则入口不变。',
      painPoints: [
        '现版「管理」Tab 里只列出一行文件名配绿色对勾和垃圾桶图标，看不到每个任务的下载速度、剩余体积，也不知道手机还剩多少存储空间。',
        '「电影」Tab 下未生成海报缩略图时满屏电影场记板占位图，缺少集数与占用体积提示。'
      ],
      improvements: [
        '顶部常驻「手机本地存储空间进度条（已用 28.4 GB / 可用 128 GB）+ 一键清理已看完缓存」。',
        '把原来的「管理」Tab 明确为「正在下载 (2)」，带实时下载速度、百分比进度条与暂停/继续按钮；已下载卡片清晰展示封面、片源与文件体积。'
      ],
      interactions: [
        '可切换「进行中 / 电视剧 / 电影 / 音乐」4 个分段标签，并测试暂停/继续下载任务。'
      ]
    },

    // 模块七：设置、存储挂载与遥控器
    {
      id: 'settings',
      group: 'm7',
      groupName: '七 · 设置、存储挂载与遥控器',
      shortTitle: '设置与我的主页',
      title: '设置 / 我的（Tab 5）',
      codeFile: 'lib/screens/settings/settings_screen.dart',
      beforeImg: '../atlas/captures/phone-settings-hub.webp',
      orientation: 'portrait',
      activeTab: 'settings',
      logicNote: '保持账号云同步、扫码授权、存储挂载、服务器/IPTV管理、刮削、下载、遥控与系统设置全入口。',
      painPoints: [
        '现版设置页从头到尾 16 项列表一滑到底，高频入口（存储挂载、下载、遥控器、刮削）与低频开发者选项（日志、Sentry、崩溃上报）混在一起，没有优先级。',
        '实机截图中甚至存在测试按钮泄露感，且「未登录」卡片点击直接弹出一大段纯文字 AlertDialog。'
      ],
      improvements: [
        '借鉴参考图1（VidHub 设置页）：顶部固定标题 + 右上角独立「扫一扫」圆形按钮（方便随时扫电视登录）。',
        '账号与云同步大卡直接呈现头像、当前同步状态（已同步 328 部影片）与一键「立即同步 / 登录」入口，点开弹出结构化同步详情底栏。',
        '紧接着提供「4 宫格高频快捷入口」：存储挂载 / 离线下载 / 手机遥控 / 刮削中心，常用能力一触即达。',
        '常规设置按「内容与源 / 播放与外观 / 下载与设备 / 高级与关于」清爽分组，开发者与日志选项收拢至二级抽屉。'
      ],
      interactions: [
        '点击右上角「扫一扫」跳转扫码页；点击账号大卡查看云同步明细并可切换已登录/未登录态；点击 4 宫格直达对应功能页。'
      ]
    },
    {
      id: 'mounts',
      group: 'm7',
      groupName: '七 · 设置、存储挂载与遥控器',
      shortTitle: '存储挂载与网盘直览',
      title: '存储挂载管理 & 文件浏览器',
      codeFile: 'lib/screens/storage/mounts_screen.dart',
      beforeImg: '../atlas/captures/phone-storage-mounts.webp',
      orientation: 'portrait',
      activeTab: 'settings',
      logicNote: '保持多网盘/SMB/WebDAV/本地存储管理、增量/全量扫描、OAuth 续期与原文件直览浏览。',
      painPoints: [
        '现版「存储挂载」全部用黑白通用图标（云朵/文件夹），夸克、阿里、115 分辨不出来，操作全藏在最右边小小的「⋮」里。',
        '无法直接一眼看清网盘 OAuth 令牌还有几天过期、已收录多少部影片。'
      ],
      improvements: [
        '全部替换为官方彩色网盘图标（assets/drive_icons），每张卡片展示授权状态、已收录数量与直连状态。',
        '每张源卡底部直露高频三键：「浏览原文件」「增量扫描」「设置」，令牌临期源高亮橙色一键续期。',
        '点击「浏览原文件」可切换至带面包屑与文件夹/视频体积的文件直览模式。'
      ],
      interactions: [
        '点击任意网盘卡片的「浏览文件」可切换进网盘目录直览视图，点击「全部增量扫描」触发扫描进度反馈。'
      ]
    },
    {
      id: 'mount-add',
      group: 'm7',
      groupName: '七 · 设置、存储挂载与遥控器',
      shortTitle: '添加存储源向导',
      title: '添加网盘 / NAS / 本地存储',
      codeFile: 'lib/screens/storage/mount_edit_screen.dart',
      beforeImg: '../atlas/captures/phone-storage-kind.webp',
      orientation: 'portrait',
      activeTab: 'settings',
      logicNote: '保留本地目录、SMB、WebDAV、夸克网盘及阿里云盘/百度/115/123/OneDrive 全部分类挂载能力。',
      painPoints: [
        '现版类型选择页全部是单调黑白图标列表，云盘只有夸克展示在图集里，新加的多网盘缺少统一高质感视觉。'
      ],
      improvements: [
        '吸收参考图2（VidHub 添加存储）的圆角分段质感：清晰划分「本地存储」「网络存储（SMB / WebDAV）」「云盘存储（夸克 · 阿里云盘 · 百度网盘 · 115 · 123 · OneDrive）」。',
        '使用仓库真实官方彩色图标 + 一句话适用场景说明；点击任意类型可就地展开精简配置与选扫描目录表单。'
      ],
      interactions: [
        '点击任意存储类型（如夸克网盘、阿里云盘或 SMB）可进入对应的简洁表单配置状态。'
      ]
    },
    {
      id: 'scraper',
      group: 'm7',
      groupName: '七 · 设置、存储挂载与遥控器',
      shortTitle: '刮削中心设置',
      title: '官方元数据服务与刮削语言',
      codeFile: 'lib/screens/storage/scraper_settings_screen.dart',
      beforeImg: '../atlas/captures/phone-storage-metadata-service.webp',
      orientation: 'portrait',
      activeTab: 'settings',
      logicNote: '保持官方元数据服务端（TMDB/豆瓣/Bangumi 统一代理与图片转发，本地免配密钥）与首选语言设置。',
      painPoints: [
        '现版仅一张大黑框文字+测速按钮，底部空白过多，也无法直接跳转到「未匹配纠偏队列」。'
      ],
      improvements: [
        '重构为可视化服务状态卡：并排展示「TMDB」「豆瓣」「Bangumi」三源连通徽章与库缓存统计，支持一键测速反馈。',
        '直接挂载「未匹配文件纠偏 (3)」入口和「元数据首选语言（简体中文 zh-CN）」选择器。'
      ],
      interactions: [
        '点击「立即检测连通性」可演示实时测速结果反馈；点击「元数据语言」可切换语言。'
      ]
    },
    {
      id: 'remote',
      group: 'm7',
      groupName: '七 · 设置、存储挂载与遥控器',
      shortTitle: '手机遥控器',
      title: '遥控电视（播控 / 选片 / 触控板）',
      codeFile: 'lib/screens/companion_remote/mobile_remote_screen.dart',
      beforeImg: '../atlas/captures/phone-remote-control.webp',
      orientation: 'portrait',
      activeTab: 'settings',
      logicNote: '保持局域网/服务端遥控连接、播放控制、向电视推片与方向键/返回/主页按键发送能力。',
      painPoints: [
        '现版遥控页把大滑块、按钮和选集列表塞得非常满，按钮间缺乏明确区分，单手按方向键缺少滑动触控板切换。'
      ],
      improvements: [
        '顶部连接状态胶囊展示已配对大屏设备（客厅电视 Android TV · 延迟 6ms）与快捷断连/切设备。',
        '三段式切换「播控」「选片推送」「方向键」：播控整合进度条、一键跳过片头、大圆暂停与音量条；方向键支持在「五向实体按键」与「单手滑动触控板」间切换。'
      ],
      interactions: [
        '切换「播控 / 选片推送 / 方向键」分段标签，并在方向键视图里切换五向键与滑动触控板。'
      ]
    },
    {
      id: 'sub-settings',
      group: 'm7',
      groupName: '七 · 设置、存储挂载与遥控器',
      shortTitle: '外观 · 播放 · 字幕样式',
      title: '外观主题 / 视频播放 / 实时字幕预览',
      codeFile: 'lib/screens/settings/appearance_settings_screen.dart · subtitle_styling_screen.dart',
      beforeImg: '../atlas/captures/phone-subtitle-style.webp',
      orientation: 'portrait',
      activeTab: 'settings',
      logicNote: '保留 8 套主题配色、视图密度、硬件解码/音轨直通/外置播放器、以及字幕字号/颜色/描边/背景透明度设置。',
      painPoints: [
        '现版「字幕样式」页只是一堆干巴巴的选项文字，调字号 38、边框 3、透明度 0% 时完全不知道在电影画面上长什么样！',
        '主题选择与密度调节分离，选主题时缺少直观的配色卡片感。'
      ],
      improvements: [
        '本页通过顶部分段整合了三大高频子设置，其中「字幕样式」创新加入「顶部固定剧照实时预览窗」：调节字号、颜色、位置、粗体、背景透明度时，上方剧照字幕即时变化！',
        '「外观主题」以双色球预览卡展示全部 8 套内置主题并同步全局换肤演示；「视频播放」采用中文通俗副标题解释硬件解码与音频直通。'
      ],
      interactions: [
        '切换「字幕样式 / 外观主题 / 视频播放」子页；在字幕样式页拖动字号滑块、点击色块或开关，上方剧照中的中文字幕实时联动变化！'
      ]
    }
  ];

  const PAD_PAGES = [
    {
      id: 'p-home',
      group: 'p1',
      groupName: '一 · 首页与影视库',
      shortTitle: 'Pad 影视库首页',
      title: 'Pad 发现首页（横屏可折叠侧栏 / 竖屏浮岛底栏）',
      codeFile: 'lib/screens/main_screen.dart · discover_screen.dart',
      orientation: 'both',
      activeTab: 'discover',
      logicNote: '沿用触摸版 Desktop 风格：横屏左侧可折叠 Rail（左下角集成几何红狐头像与同步状态）、顶栏居中搜索框+直达存储挂载。',
      painPoints: [
        '现版 Pad 仍按放大版手机渲染，大屏横向空间被单个 Hero 和 2 列海报浪费。',
        '缺乏像 Desktop V3 一样的可折叠侧栏、居中搜索与快捷存储挂载入口。'
      ],
      improvements: [
        '横屏（1180×820）采用可折叠精简 Rail + 居中搜索框 + 5 列高密度海报墙；竖屏（820×1180）自动切换 4 列海报墙 + 悬浮底栏。',
        '左下角登录卡集成几何红狐头像与实时同步胶囊（云端已对齐 / 同步中… / 本地库模式），顶部栏保持轻量清爽。'
      ],
      interactions: [
        '点击左上角折叠图标切换侧栏展开/收起态（收起时头像右下角显示同步圆点）。',
        '点击顶栏居中搜索胶囊跳聚合搜索，点击硬盘图标一键直达存储挂载。'
      ]
    },
    {
      id: 'p-library',
      group: 'p1',
      groupName: '一 · 首页与影视库',
      shortTitle: 'Pad 影视库分类浏览',
      title: 'Pad 影视库分类与筛选浏览',
      codeFile: 'lib/screens/libraries/tabs/library_browse_tab.dart',
      orientation: 'both',
      activeTab: 'discover',
      logicNote: '保留分类胶囊、排序、状态/片源过滤与网格/列表视图切换，横屏展示 5 列、竖屏展示 4 列。',
      painPoints: [
        '现版平板分类页海报过少、筛选控件偏小，触控切换筛选和排序需要多次弹窗。'
      ],
      improvements: [
        '分类胶囊与工具条同行平铺，直露总数与排序，点击右侧「复合筛选」可弹出 Pad 居中模态框。',
        '支持在 5 列/4 列紧凑海报墙与图文详情列表间切换，触控点击热区增大到 40px+。'
      ],
      interactions: [
        '切换「电影 / 电视剧 / 动漫 / 综艺」分类胶囊及右侧「网格 / 列表」视图。',
        '点击「复合筛选」打开居中筛选弹窗。'
      ]
    },
    {
      id: 'p-movie',
      group: 'p2',
      groupName: '二 · 详情与触控播放',
      shortTitle: 'Pad 电影详情页',
      title: 'Pad 电影详情与多片源切换',
      codeFile: 'lib/screens/media_detail_screen.dart',
      orientation: 'both',
      activeTab: 'discover',
      logicNote: '横向宽幅 Hero + 4K/杜比版本横排切换卡 + 演职员与同系列推荐。',
      painPoints: [
        '现版平板把手机竖版布局直接居中拉宽，Hero 区域纵向占满一屏，多版本选择还要再弹窗。'
      ],
      improvements: [
        '采用 Desktop 同款横向 Hero 布局（左海报右简介与大号触控播放/下载/收藏按钮）。',
        '片源版本以横排触控卡片直出在 Hero 下方，点一下即可切换 4K 原盘 / NAS 1080P / Emby 版本。'
      ],
      interactions: [
        '直接点击多版本横排卡切换当前待播片源；点击「立即播放」进入 Pad 全屏播放器。'
      ]
    },
    {
      id: 'p-series',
      group: 'p2',
      groupName: '二 · 详情与触控播放',
      shortTitle: 'Pad 剧集详情与分集',
      title: 'Pad 剧集详情与 4 列剧照卡 / 6 列集号方格',
      codeFile: 'lib/screens/media_detail_screen.dart',
      orientation: 'both',
      activeTab: 'discover',
      logicNote: '分季胶囊、防剧透模糊保护以及「剧照卡 / 集号方格」双视图触控切换。',
      painPoints: [
        '平板端 30 集大剧用手机单列或宽卡片一屏只看得到 2 集，选集非常费力。'
      ],
      improvements: [
        '剧照卡采用横屏 4 列 / 竖屏 3 列紧凑排版；切到「集号方格」展示横屏 6 列 / 竖屏 4 列超高效率选集矩阵。',
        '支持防剧透模糊开关与「第一季 / 番外特辑」大触控胶囊切换。'
      ],
      interactions: [
        '切换「剧照卡 / 集号方格」与「防剧透模糊」，点击任意集卡片直接进入播放器。'
      ]
    },
    {
      id: 'p-player',
      group: 'p2',
      groupName: '二 · 详情与触控播放',
      shortTitle: 'Pad 触控全屏播放器',
      title: 'Pad 全屏播放与右侧不遮挡抽屉',
      codeFile: 'lib/screens/video_player_screen.dart',
      orientation: 'both',
      activeTab: null,
      logicNote: '大屏触控手势（左侧亮度/右侧音量、双指/长按倍速）+ 弹幕 + 右侧抽屉（选集/字幕/弹幕/换源）。',
      painPoints: [
        '平板端如果沿用手机底部遮盖式弹窗选集，会挡住大半画面且手指需要上下跨区操作。'
      ],
      improvements: [
        '复用 Desktop 的右侧滑出式轻量抽屉（选集、音轨字幕、弹幕调节、倍速画质），不遮挡左侧主画面。',
        '底部触控条放大拖动热区与跳过片头/下一集按钮，兼顾双手握持与支架桌面点击。'
      ],
      interactions: [
        '点击右上或底部「选集 / 字幕 / 弹幕 / 音轨」切换右侧滑出抽屉内容；点选集数或关闭抽屉查看大屏画面。'
      ]
    },
    {
      id: 'p-iptv',
      group: 'p3',
      groupName: '三 · 直播、搜索与下载',
      shortTitle: 'Pad 直播 TV（双栏）',
      title: 'Pad 直播频道与即时预览（双栏主从）',
      codeFile: 'lib/screens/iptv/iptv_screen.dart',
      orientation: 'both',
      activeTab: 'iptv',
      logicNote: '横屏采用左频道表（分组+搜索+EPG 进度）+ 右高清实时预览与线路切换；竖屏自适应上下布局。',
      painPoints: [
        '现版平板直播全屏只有一条频道列表，换台前看不到画面和接下来播什么。'
      ],
      improvements: [
        '借鉴 Desktop V3 双栏电视墙：左侧 360px 频道索引支持搜索与分组筛选，右侧即时显示直播预览画面、当前/下节 EPG 与主备线路切换。'
      ],
      interactions: [
        '在左侧点击切换频道、分组或输入关键词搜索；在右侧切换「主线路 / 备用线路」或进入全屏播放。'
      ]
    },
    {
      id: 'p-search',
      group: 'p3',
      groupName: '三 · 直播、搜索与下载',
      shortTitle: 'Pad 聚合搜索',
      title: 'Pad 全库跨源聚合搜索',
      codeFile: 'lib/screens/search_screen.dart',
      orientation: 'both',
      activeTab: 'search',
      logicNote: '顶栏「Ctrl K / 搜索」直达，实时过滤本机挂载与外部 Emby/Jellyfin 影片及演职员。',
      painPoints: [
        '现版平板搜索页仅靠窄长输入框+单列卡片，大量结果展示效率低。'
      ],
      improvements: [
        '顶部居中大搜索框配合类型胶囊（全部/电影/剧集/演职员），下方直接以 5 列（竖屏 4 列）海报墙展示命中片源。'
      ],
      interactions: [
        '在搜索框输入关键词（如「山野」「列车」）或点击类型胶囊过滤结果，点击卡片进详情页。'
      ]
    },
    {
      id: 'p-downloads',
      group: 'p3',
      groupName: '三 · 直播、搜索与下载',
      shortTitle: 'Pad 离线下载中心',
      title: 'Pad 离线缓存队列与已缓存片库',
      codeFile: 'lib/screens/downloads/downloads_screen.dart',
      orientation: 'both',
      activeTab: 'downloads',
      logicNote: '保留存储占用统计、仅 Wi-Fi 下载开关、队列暂停/继续与分类型已缓存库。',
      painPoints: [
        '平板外出观影缓存量大，手机单列排队列表和已缓卡片在大屏上非常松散。'
      ],
      improvements: [
        '顶部容量分布条与「仅 Wi-Fi 下载」开关并排；队列任务双列卡片排布，已缓存剧集/电影采用 4 列高密度海报墙。'
      ],
      interactions: [
        '切换「下载队列 / 已缓存剧集 / 已缓存电影 / 音乐」，点击队列任务「暂停 / 继续」。'
      ]
    },
    {
      id: 'p-mounts',
      group: 'p4',
      groupName: '四 · 存储挂载与系统设置',
      shortTitle: 'Pad 存储挂载（双栏）',
      title: 'Pad 存储挂载管理与文件浏览器（双栏主从）',
      codeFile: 'lib/screens/storage/mounts_screen.dart · storage_browser_screen.dart',
      orientation: 'both',
      activeTab: 'mounts',
      logicNote: '严格区分扫描能力：仅夸克网盘提供「增量扫描 + 全盘扫描」，阿里云盘/115/SMB 仅显示「全盘扫描」；所有全盘扫描先弹确认框。',
      painPoints: [
        '现版平板查看文件必须离开挂载列表进入全屏目录页，切换网盘查看目录来回跳转繁琐。'
      ],
      improvements: [
        '横屏左栏（380px）管理网盘授权与容量配额，右栏直接显示选中存储源的目录与原文件表格，点击视频文件即播。',
        '同步最新扫描规范：阿里云盘/115/SMB 隐藏不支持的增量扫描按钮；点击「全盘扫描」先弹居中确认模态框。'
      ],
      interactions: [
        '在左侧点击切换「主力夸克网盘 / 阿里云盘 / 家庭 NAS / 115 网盘」查看右侧文件树，并体验夸克独有的「增量扫描」与各源「全盘扫描」确认弹窗。'
      ]
    },
    {
      id: 'p-settings',
      group: 'p4',
      groupName: '四 · 存储挂载与系统设置',
      shortTitle: 'Pad 系统设置（双栏）',
      title: 'Pad 扁平分组设置与账号安全（左目录右详情）',
      codeFile: 'lib/screens/settings/desktop_flat_settings_view.dart · settings_screen.dart',
      orientation: 'both',
      activeTab: 'settings',
      logicNote: '采用 Desktop 同款 7 大目录锚点 + 几何红狐云账号卡 + 退出云账号二次确认弹窗 + 片源与服务器独立大区。',
      painPoints: [
        '现版平板设置仍使用手机的多级跳转页，在 11 寸屏幕上点来点去效率低；退出账号过去也缺少确认。'
      ],
      improvements: [
        '横屏左侧轻量 TOC 目录（账号、片源与服务器、播放、外观、刮削、下载、控制）快速定位，右侧扁平设置卡片支持点击直接开关与切换三套实时主题。',
        '「退出当前云账号」统一触发居中二次确认弹窗，提示待同步记录数并防止误触。'
      ],
      interactions: [
        '点击左侧目录锚点切换/定位，点击右侧「退出当前云账号」体验确认弹窗，点击主题卡片实时切换影院深色/OLED/浅色。'
      ]
    }
  ];

  window.TTMobileProto.ICO = ICO;
  window.TTMobileProto.ico = ico;
  window.TTMobileProto.ART = ART;
  window.TTMobileProto.BRAND = BRAND;
  window.TTMobileProto.MOVIES = MOVIES;
  window.TTMobileProto.SERIES = SERIES;
  window.TTMobileProto.UNMATCHED = UNMATCHED;
  window.TTMobileProto.SERVERS = SERVERS;
  window.TTMobileProto.IPTV_CHANNELS = IPTV_CHANNELS;
  window.TTMobileProto.MOUNTS = MOUNTS;
  window.TTMobileProto.DOWNLOADS = DOWNLOADS;
  window.TTMobileProto.PAGES = PAGES;
  window.TTMobileProto.PAD_PAGES = PAD_PAGES;
})();
