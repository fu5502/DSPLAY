import type { DeviceModeItem, PreviewTabItem } from '../types'

export const REPO_URL = 'https://github.com/fu5502/DSPLAY'
export const RELEASES_URL = 'https://github.com/fu5502/DSPLAY/releases'
export const ISSUES_URL = 'https://github.com/fu5502/DSPLAY/issues'
export const BUILD_WORKFLOW_URL = 'https://github.com/fu5502/DSPLAY/actions/workflows/build.yml'
export const SOURCE_BUILD_URL = 'https://github.com/fu5502/DSPLAY#building-from-source'

export const DOWNLOAD_LINKS = {
  windowsInstaller:
    'https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-windows-installer.exe',
  windowsPortableX64:
    'https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-windows-x64-portable.7z',
  windowsPortableArm64:
    'https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-windows-arm64-portable.7z',
  windowsAppcast: 'https://github.com/fu5502/DSPLAY/releases/latest/download/appcast.xml',
  androidArm64:
    'https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-android-arm64-v8a.apk',
  androidArmv7:
    'https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-android-armeabi-v7a.apk',
  androidX86_64:
    'https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-android-x86_64.apk',
} as const

export const NAV_LINKS = [
  { href: '#preview', label: '界面预览' },
  { href: '#sources', label: '片源生态' },
  { href: '#capabilities', label: '核心能力' },
  { href: '#fnmov', label: '飞牛专区' },
  { href: '#download', label: '客户端下载' },
] as const

export const PREVIEW_TABS: PreviewTabItem[] = [
  {
    id: 'discover',
    label: '发现首页',
    shortLabel: '发现首页',
    windowTitle: 'DSplay · Discover Home',
    badge: '跨库续播聚合',
    title: '沉浸式影院级发现首页',
    description:
      '首页自动汇聚多服务器与网盘中的「继续观看」与「下一集」，同一片源支持播放前自由切换清晰度版本与片源路径。',
    highlights: ['OLED 纯黑高对比视觉', '多服续播进度统一聚合', '4K HDR / 杜比视界规格角标'],
    image: './assets/hero-desktop.webp',
  },
  {
    id: 'poster-wall',
    label: '智能海报墙',
    shortLabel: '海报墙',
    windowTitle: 'DSplay · Smart Poster Wall',
    badge: 'TMDB 刮削 & 防重合并',
    title: '多端一致的智能海报墙',
    description:
      '内置 TMDB 元数据刮削与多来源防重合并，支持按分辨率、HDR、杜比视界与音轨规格精准筛选、字母索引与随机漫游。',
    highlights: ['TMDB 演职员与合集信息', '清晰度 / 杜比 / 音轨角标', '桌面、平板、手机无缝同步'],
    image: './assets/feature-library.webp',
  },
  {
    id: 'fnmov',
    label: '飞牛影视库',
    shortLabel: '飞牛影视',
    windowTitle: 'DSplay · FnMOV 兼容增强模式',
    badge: 'FnMOV 原生兼容层',
    title: '专为飞牛影视深度调校的浏览与播控',
    description:
      '通过 Jellyfin 协议登录即按名称自动识别 FnMOV 兼容层，隐藏空推荐直达完整浏览网格，支持 .strm 真实直链与 ISO 原盘 HLS 转码。',
    highlights: ['零插件自动识别 FnMOV', '隐藏空推荐直达完整网格', 'ISO 蓝光原盘走服务端 HLS'],
    image: './assets/preview-fnmov.webp',
  },
  {
    id: 'player-4k',
    label: '4K 播放内核',
    shortLabel: '4K 内核',
    windowTitle: 'DSplay · 4K HDR / Dolby Vision Engine',
    badge: 'mpv + ExoPlayer + Rust 流引擎',
    title: '高码率 4K HDR 与杜比视界原生直放',
    description:
      '底层搭载 dsplay_stream Rust 多线程分片拉流引擎，结合 mpv 与 ExoPlayer 双播放内核，轻松驾驭 HEVC / AV1 高码率原盘。',
    highlights: ['Rust 并发拉流与直链无感续期', '4K HDR10 / Dolby Vision 硬解', 'Anime4K 实时超分着色器'],
    image: './assets/feature-player.webp',
  },
  {
    id: 'subtitles',
    label: '字幕与弹幕',
    shortLabel: '字幕弹幕',
    windowTitle: 'DSplay · Subtitle & Danmaku Workbench',
    badge: 'ASS/SSA 实时样式预览',
    title: '专业字幕工坊与沉浸式弹幕调节',
    description:
      '完整支持 ASS / SSA 特效、SRT 与 PGS 图形字幕渲染，字号描边阴影实时预览，并内置弹幕透明度、区域控制与 0.25x–8x 倍速。',
    highlights: ['ASS / SSA / SRT / PGS 全支持', '弹幕速度、字号与显示区域控制', '0.25x–8x 倍速与音画偏移微调'],
    image: './assets/preview-subtitles.webp',
  },
  {
    id: 'mobile-tv',
    label: '移动端与 TV',
    shortLabel: '移动 & TV',
    windowTitle: 'DSplay · Mobile & Living Room TV',
    badge: '全端 V3 交互体系',
    title: '为掌上触控与客厅大屏量身重塑',
    description:
      '手机端采用液态玻璃浮动底栏与单手手势交互，平板提供 Touch-Desktop V3 布局，TV 端完整适配遥控器方向键、手柄与焦点动效。',
    highlights: ['移动端液态玻璃浮动底栏', 'TV 遥控器全焦点导航', 'DSplay Remote 手机跨端遥控'],
    image: './assets/mobile-showcase.webp',
  },
]

export const HERO_METRICS = [
  {
    value: '全端覆盖',
    label: 'Desktop · Pad · Phone · TV',
    detail: 'Windows / Android / TV / iOS 独立布局与输入适配',
  },
  {
    value: '飞牛 & 六大网盘',
    label: '多源媒体库一站聚合',
    detail: 'Plex / Jellyfin / Emby / FnMOV + 6 大网盘 + SMB/NAS',
  },
  {
    value: '4K HDR · DV + ISO 转码',
    label: '影院级双核播放管线',
    detail: 'Rust 并发流引擎 + mpv / ExoPlayer + FnMOV ISO HLS',
  },
  {
    value: 'GPL-3.0 完全开源',
    label: '本地优先 · 透明可审计',
    detail: '无云端强制登录绑定，代码与构建流程完全公开',
  },
] as const

export const MEDIA_SERVERS = [
  {
    name: 'Plex',
    tag: '完整生态',
    icon: './assets/servers/plex.svg',
    description: '多服并发连接、跨服搜索、在线字幕、Live TV & DVR 录制规则全支持。',
  },
  {
    name: 'Jellyfin',
    tag: '开源首选',
    icon: './assets/servers/jellyfin.svg',
    description: '原生对接 Jellyfin 影视与音乐库、合集、演职员元数据与进度回传。',
  },
  {
    name: 'Emby',
    tag: '多端同步',
    icon: './assets/servers/emby.svg',
    description: '高兼容 Emby 媒体服务器，支持原画直通播放、版本选择与外挂字幕。',
  },
  {
    name: '飞牛影视 (FnMOV)',
    tag: 'DSplay 专属增强',
    icon: './assets/dsplay.png',
    featured: true,
    description: '按名称自动启用兼容层，隐藏空推荐直达完整网格，原生支持 .strm 与 ISO 转码。',
  },
] as const

export const FNMOV_HIGHLIGHTS = [
  {
    step: '01',
    title: '按名称自动识别兼容层',
    description:
      '添加服务器时选择 Jellyfin 协议即可接入；只要服务端名称包含 FnMOV 或「飞牛」，DSplay 自动激活兼容层，无需安装第三方插件。',
  },
  {
    step: '02',
    title: '隐藏空推荐直达完整「浏览」网格',
    description:
      '针对 FnMOV 推荐接口每库仅返回单排「最近添加」的痛点，自动隐藏空推荐标签并直达全量海报墙浏览视图，旧偏好也会自动平滑回落。',
  },
  {
    step: '03',
    title: '.strm 解析真实直链',
    description:
      '主动调用 FnMOV 播放接口解析 .strm 文件背后的真实媒体直链，并在单次播放内按需覆写裸访问令牌请求头，起播快且稳定。',
  },
  {
    step: '04',
    title: 'ISO 蓝光原盘走服务端 HLS 转码播放',
    description:
      '告别直接投喂 UDF 镜像导致的解复用报错，DSplay 自动向飞牛服务端请求 HLS 转码流，实现蓝光 ISO 正常起播、暂停与任意拖动进度。',
  },
] as const

// STRICTLY ONLY the 6 genuinely supported cloud drives
export const CLOUD_DRIVES = [
  {
    name: '夸克网盘',
    mode: 'PC 扫码 / FN 模式',
    icon: './assets/drives/quark.png',
    detail: '支持 PC 扫码与 FN 模式授权挂载，配合 Rust 引擎并发拉流高码率直放。',
  },
  {
    name: '115 网盘',
    mode: 'OAuth 授权直放',
    icon: './assets/drives/pan115.png',
    detail: '大容片库快速索引与高码率 4K 原盘稳定拉流，直链到期无感续期。',
  },
  {
    name: '123 云盘',
    mode: 'OAuth 授权直放',
    icon: './assets/drives/pan123.png',
    detail: '高速直链挂载扫描，无缝接入 DSplay 统一智能海报墙。',
  },
  {
    name: '阿里云盘',
    mode: 'OAuth 授权直放',
    icon: './assets/drives/aliyun.png',
    detail: '原生 OAuth 挂载，支持多清晰度与原画直放、字幕匹配与断点续播。',
  },
  {
    name: '百度网盘',
    mode: 'OAuth 授权直放',
    icon: './assets/drives/baidu.png',
    detail: '直接挂载网盘影音目录并自动刮削海报元数据，跨端一致浏览。',
  },
  {
    name: 'OneDrive',
    mode: 'OAuth 授权直放',
    icon: './assets/drives/onedrive.png',
    detail: '兼容个人与商业版 OneDrive 云存储，随时随地安全串流私人片库。',
  },
] as const

export const LAN_AND_LIVE_SOURCES = [
  {
    id: 'smb',
    name: 'SMB / NAS',
    badge: '局域网自动发现',
    description:
      '内置 NetBIOS 广播 + 445 端口探测自动发现群晖、极空间、飞牛等 NAS 设备；支持共享列表直接浏览，也可一键粘贴 \\\\服务器\\共享 UNC 路径快速挂载。',
    hasModal: true,
  },
  {
    id: 'webdav',
    name: 'WebDAV',
    badge: '通用协议挂载',
    description: '全面兼容主流 NAS、Alist/OpenList 与对象存储网关，目录扫描与直链播放开箱即用。',
    hasModal: false,
  },
  {
    id: 'local',
    name: '本地文件夹',
    badge: '零延迟直读',
    description: '直接授权本地硬盘或外接移动存储目录，自动解析本地 NFO、海报与外挂字幕。',
    hasModal: false,
  },
  {
    id: 'iptv',
    name: 'IPTV（M3U / EPG）',
    badge: '直播与节目单',
    description: '支持自定义 M3U 播放列表、多直播源切换、EPG 电子节目单概览与收藏频道快速调谐。',
    hasModal: false,
  },
] as const

export const CAPABILITY_BLOCKS = [
  {
    eyebrow: 'ENGINE 01 · STREAM & DECODER',
    title: 'Rust 并发流引擎 + 4K HDR 杜比视界双核管线',
    description:
      '内置原生 Rust 引擎 dsplay_stream，负责多线程分片并发拉流、播放需求调度与网盘直链无感续期。播放内核采用 mpv（桌面 / iOS / tvOS / Linux）与 ExoPlayer / mpv 双切（Android），原生支持 4K HDR10、Dolby Vision、HEVC/AV1 硬解、FnMOV ISO 服务端 HLS 转码与 Anime4K 实时超分着色器。',
    bullets: [
      'dsplay_stream Rust 多线程分片缓冲，大幅降低高码率 4K 拖拽等待',
      'mpv / ExoPlayer 双核自由切换，兼顾极致画质与硬件功耗表现',
      '内置 Anime4K 等 GLSL 着色器预设、刷新率匹配与多声道音频直通',
      'FnMOV 蓝光 ISO 自动切换服务端 HLS 转码，彻底告别原盘解复用失败',
    ],
    image: './assets/feature-player.webp',
    imageTitle: '4K HDR & Dolby Vision 双核播放内核',
    imageSubtitle: 'dsplay_stream Rust 并发流引擎 · mpv / ExoPlayer · Anime4K 着色器',
  },
  {
    eyebrow: 'ENGINE 02 · SUBTITLE, DANMAKU & AUDIO',
    title: '专业字幕工坊、实时弹幕与独立无损音乐空间',
    description:
      '为发烧级观影与听音需求精心打磨：ASS/SSA 特效字幕、SRT 与 PGS 图形字幕全格式原生渲染，调整字号、描边、位置时实时所见即所得；内置弹幕透明度、区域与速度调控、0.25x–8x 精细倍速及音画偏移微调，并拥有独立的无损音乐库与无缝播放空间。',
    bullets: [
      'ASS / SSA / SRT / PGS 全格式字幕与实时样式预览面板',
      '弹幕加载与密度、字号、透明度、顶部避让区域精细调节',
      '0.25x–8x 无级倍速、50%–200% 画面缩放与毫秒级音画同步偏移',
      '独立无损音乐空间：艺术家/专辑浏览、无间隙播放、同步歌词与睡眠定时',
    ],
    image: './assets/preview-subtitles.webp',
    imageTitle: '专业字幕工坊与实时弹幕控制',
    imageSubtitle: 'ASS/SSA 特效渲染 · 实时样式预览 · 0.25x–8x 倍速 · 无损音乐空间',
  },
  {
    eyebrow: 'ENGINE 03 · LOCAL-FIRST & DESKTOP CRAFT',
    title: '本地优先架构、自托管服务端与桌面画面拖窗',
    description:
      '所有配置、元数据缓存与观影状态坚持本地优先，无需注册中心化云端账号即可畅享完整能力；团队或家庭多成员也可一键部署仓库内置的 media_library（Go + React 自托管服务端）集中管理网盘凭证、扫描器与多端进度同步。桌面端更独家打磨了「画面左键拖动窗口」交互细节。',
    bullets: [
      '本地优先零强制登录，配置支持一键导入导出与多套主题持久化',
      '内置 media_library（Go + React）自托管服务端，支持多成员与扫码配对',
      '桌面端窗口模式下在播放画面按住左键即可拖动移动窗口，无需瞄准标题栏',
      '手势无冲突设计：原地按住不动仍触发长按 2x 倍速，控制栏显隐状态下皆可用',
    ],
    image: './assets/feature-library.webp',
    imageTitle: '本地优先与自托管 media_library 多端同步',
    imageSubtitle: 'Go + React 自托管服务端 · 桌面画面左键拖动窗口 · 跨端统一海报墙',
  },
] as const

export const MINI_FEATURES = [
  {
    id: 'tmdb',
    title: 'TMDB 智能刮削与多来源防重合并',
    description: '自动拉取高精度海报、背景图与演职员，跨服务器与网盘同名片源智能合并，支持播放前选源。',
  },
  {
    id: 'iptv',
    title: 'IPTV & EPG 节目单',
    description: '自定义 M3U 直播源管理、正在播出概览、EPG 电子节目指南与频道收藏快速切换。',
  },
  {
    id: 'offline',
    title: '离线下载队列',
    description: '后台任务队列支持暂停/恢复、自动同步规则，无网旅途中观影记录也会在联网后自动回传。',
  },
  {
    id: 'watch-together',
    title: 'Watch Together 同步影厅',
    description: '通过 6 位房间码与好友异地同步观影，支持自建 Relay 中继与房主控制权平滑交接。',
  },
  {
    id: 'deeplink',
    title: 'dsplay:// 深度链接与 DSplay Remote',
    description: '支持快捷指令、NFC、Home Assistant 唤起指定影片或频道，并用手机直接遥控桌面与 TV 端。',
  },
  {
    id: 'oled',
    title: 'OLED 纯黑与多套主题定制',
    description: '默认纯黑节能护眼，内置多套配色方案与自定义主题编辑器，兼顾沉浸观影与个性美学。',
  },
] as const

export const DEVICE_MODES: DeviceModeItem[] = [
  {
    id: 'desktop',
    label: 'Desktop',
    tagline: 'Windows · macOS · Linux 桌面旗舰体验',
    summary:
      '采用固定侧边栏、面包屑顶栏与单页平铺设置中心，深度优化键鼠效率。窗口播放时直接按住画面左键即可随手拖移窗口，原地长按仍保持 2 倍速快进。',
    inputMode: '键鼠快捷键 + 画面左键拖窗 + 强制 TV 模式',
    highlights: [
      '固定侧栏与高信息密度海报网格，支持字母快速索引',
      '桌面端画面左键拖动窗口，控制栏显示或隐藏均随时可用',
      '自定义全局快捷键、Discord Rich Presence 与应用内 HDR 开关',
      'Windows 内置 appcast.xml 自动更新，同时提供免安装便携版',
    ],
    image: './assets/hero-desktop.webp',
    imageAlt: 'DSplay Desktop 桌面端影院界面预览',
  },
  {
    id: 'pad',
    label: 'Pad',
    tagline: 'iPadOS · Android 平板 Touch-Desktop V3 布局',
    summary:
      '融合桌面端的高效分栏结构与触控屏幕的舒适手势操作，大屏海报墙一眼尽览，分屏、横竖屏自适应与画中画体验流畅自然。',
    inputMode: 'Touch-Desktop V3 分栏 + 触控手势 + 键鼠外设',
    highlights: [
      '横屏自适应桌面级侧栏，竖屏无缝切换紧凑底栏布局',
      '外接键盘/妙控键盘时自动响应方向键与播放快捷键',
      '支持画中画多任务播放与离线缓存队列，差旅观影首选',
      '与手机、桌面共享同一套海报墙与观影进度记录',
    ],
    image: './assets/feature-library.webp',
    imageAlt: 'DSplay Pad 平板端与桌面端多屏媒体库预览',
  },
  {
    id: 'phone',
    label: 'Phone',
    tagline: 'Android · iOS 掌上液态玻璃影院',
    summary:
      '专为单手握持打造的液态玻璃浮动底栏，配合流畅滑动手势调节亮度、音量与进度，随时随地直连家中 NAS、飞牛影视与六大网盘。',
    inputMode: '液态玻璃浮动底栏 + 单手手势 + 手机遥控器',
    highlights: [
      '清晰度、字幕、音轨与倍速面板单手即可快速呼出调节',
      '支持后台音频与锁屏控制，通勤途中畅听无损音乐库',
      '内置 DSplay Remote，把手机瞬间变成桌面与客厅 TV 遥控器',
      'Android 支持 ExoPlayer / mpv 双内核切换与外部播放器进度同步',
    ],
    image: './assets/mobile-showcase.webp',
    imageAlt: 'DSplay Phone 移动端发现页、海报墙与剧集详情预览',
  },
  {
    id: 'tv',
    label: 'TV',
    tagline: 'Android TV · 客厅大屏影院级遥控交互',
    summary:
      '从零打磨的客厅 D-Pad 焦点引擎，搭配清晰高亮焦点光晕、大字号远距排版、多声道音频直通与刷新率匹配，打开电视即入影院。',
    inputMode: '遥控器方向键 / 蓝牙手柄 / DSplay Remote',
    highlights: [
      '完整遥控器、键盘与游戏手柄焦点导航，无死角零迷失',
      '支持 4K HDR10、Dolby Vision、帧率匹配与多声道源码直通',
      '适配 Android TV Watch Next 桌面通道，一键续播追更剧集',
      '局域网扫码配对与手机遥控输入，告别电视遥控器繁琐打字',
    ],
    image: './assets/feature-player.webp',
    imageAlt: 'DSplay TV 客厅大屏 4K 杜比视界播放界面预览',
  },
]
