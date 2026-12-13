import type { DeviceSummaryItem, LinuxArch, PreviewTabItem } from '../types'

export const REPO_URL = 'https://github.com/fu5502/DSPLAY'
export const RELEASES_URL = 'https://github.com/fu5502/DSPLAY/releases'
export const ISSUES_URL = 'https://github.com/fu5502/DSPLAY/issues'
export const BUILD_WORKFLOW_URL = 'https://github.com/fu5502/DSPLAY/actions/workflows/build.yml'
export const SOURCE_BUILD_URL = 'https://github.com/fu5502/DSPLAY#building-from-source'

export const RELEASE_BASE = 'https://github.com/fu5502/DSPLAY/releases/latest/download'

const linuxPackages = (arch: LinuxArch) => ({
  appImage: `${RELEASE_BASE}/dsplay-linux-${arch}.AppImage`,
  flatpak: `${RELEASE_BASE}/dsplay-linux-${arch}.flatpak`,
  deb: `${RELEASE_BASE}/dsplay-linux-${arch}.deb`,
  rpm: `${RELEASE_BASE}/dsplay-linux-${arch}.rpm`,
  pkgTarZst: `${RELEASE_BASE}/dsplay-linux-${arch}.pkg.tar.zst`,
  tarGz: `${RELEASE_BASE}/dsplay-linux-${arch}.tar.gz`,
})

export const DOWNLOAD_LINKS = {
  windowsInstaller: `${RELEASE_BASE}/dsplay-windows-installer.exe`,
  windowsPortableX64: `${RELEASE_BASE}/dsplay-windows-x64-portable.7z`,
  windowsPortableArm64: `${RELEASE_BASE}/dsplay-windows-arm64-portable.7z`,
  windowsAppcast: `${RELEASE_BASE}/appcast.xml`,
  macosDmg: `${RELEASE_BASE}/dsplay-macos.dmg`,
  androidArm64: `${RELEASE_BASE}/dsplay-android-arm64-v8a.apk`,
  androidArmv7: `${RELEASE_BASE}/dsplay-android-armeabi-v7a.apk`,
  androidX86_64: `${RELEASE_BASE}/dsplay-android-x86_64.apk`,
  iosIpa: `${RELEASE_BASE}/dsplay-ios.ipa`,
  linux: {
    x64: linuxPackages('x64'),
    arm64: linuxPackages('arm64'),
  },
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
    title: '沉浸式影院级发现首页',
    caption: '跨服务器与网盘聚合「继续观看」与「下一集」，播前一键切换清晰度与来源路径。',
    image: './assets/hero-desktop.webp',
    fit: 'cover',
  },
  {
    id: 'fnmov',
    label: '飞牛影视',
    title: '专为飞牛影视（FnMOV）调校的浏览与播控',
    caption: 'Jellyfin 协议按名称零插件识别兼容层，直达完整海报网格，支持 .strm 直链与 ISO HLS 转码。',
    image: './assets/preview-fnmov.webp',
    fit: 'cover',
  },
  {
    id: 'subtitles',
    label: '字幕与弹幕',
    title: '专业字幕实时预览与沉浸式弹幕调节',
    caption: 'ASS / SSA / SRT / PGS 全格式渲染，字号描边实时预览，支持弹幕密度控制与 0.25x–8x 倍速。',
    image: './assets/preview-subtitles.webp',
    fit: 'cover',
  },
  {
    id: 'mobile',
    label: '移动端',
    title: '液态玻璃浮动底栏与单手手势影院',
    caption: '专为掌上触控重塑的发现页、海报墙与剧集详情，内置 DSPlay Remote 跨端遥控器。',
    image: './assets/mobile-showcase.webp',
    fit: 'contain',
  },
]

export const MEDIA_SERVERS = [
  {
    name: 'Plex',
    note: '多服并发与 DVR',
    icon: './assets/servers/plex.svg',
    featured: false,
  },
  {
    name: 'Jellyfin',
    note: '开源媒体库聚合',
    icon: './assets/servers/jellyfin.svg',
    featured: false,
  },
  {
    name: 'Emby',
    note: '原画直通与同步',
    icon: './assets/servers/emby.svg',
    featured: false,
  },
  {
    name: '飞牛影视 (FnMOV)',
    note: '专属兼容层',
    icon: './assets/dsplay.png',
    featured: true,
  },
] as const

// STRICTLY ONLY the 6 genuinely supported cloud drives
export const CLOUD_DRIVES = [
  {
    name: '夸克网盘',
    mode: 'PC 扫码 / FN',
    icon: './assets/drives/quark.png',
  },
  {
    name: '115 网盘',
    mode: 'OAuth 直连',
    icon: './assets/drives/pan115.png',
  },
  {
    name: '123 云盘',
    mode: 'OAuth 直连',
    icon: './assets/drives/pan123.png',
  },
  {
    name: '阿里云盘',
    mode: 'OAuth 直连',
    icon: './assets/drives/aliyun.png',
  },
  {
    name: '百度网盘',
    mode: 'OAuth 直连',
    icon: './assets/drives/baidu.png',
  },
  {
    name: 'OneDrive',
    mode: 'OAuth 直连',
    icon: './assets/drives/onedrive.png',
  },
] as const

export const LAN_AND_LIVE_SOURCES = [
  {
    id: 'smb',
    name: 'SMB / NAS',
    detail: 'NetBIOS + 445 自动发现，支持 UNC 直粘',
    hasModal: true,
  },
  {
    id: 'webdav',
    name: 'WebDAV',
    detail: '兼容 Alist / OpenList 与对象存储网关',
    hasModal: false,
  },
  {
    id: 'local',
    name: '本地目录',
    detail: '硬盘或外接存储直读，自动解析 NFO',
    hasModal: false,
  },
  {
    id: 'iptv',
    name: 'IPTV（M3U / EPG）',
    detail: '自定义直播源、多线路切换与电子节目单',
    hasModal: false,
  },
] as const

export const FNMOV_HIGHLIGHTS = [
  {
    title: '名称自动识别',
    detail: 'Jellyfin 协议连接时包含 FnMOV 或「飞牛」即零插件激活。',
  },
  {
    title: '直达完整浏览墙',
    detail: '隐藏单排空推荐接口，直接呈献全量海报网格。',
  },
  {
    title: '.strm 真实直链',
    detail: '主动解析真实媒体直链并按需覆写令牌头，稳定起播。',
  },
  {
    title: 'ISO 蓝光 HLS 转码',
    detail: '自动请求服务端 HLS 转码流，蓝光原盘自由暂停与拖拽。',
  },
] as const

export const CAPABILITY_BLOCKS = [
  {
    id: 'engine',
    title: '原生双核，为高码率 4K 而生',
    description:
      '底层搭载 dsplay_stream Rust 多线程分片引擎与直链无感续期调度，桌面及 Apple 端采用 mpv，Android 支持 ExoPlayer / mpv 双核自由切换。',
    bullets: [
      'dsplay_stream Rust 并发流预取与网盘直链无感续期',
      '4K HDR10、Dolby Vision 硬解、Anime4K 实时超分与多声道源码直通',
      'ASS / SSA / PGS 特效字幕实时样式预览与 0.25x–8x 精细倍速',
    ],
    image: './assets/feature-player.webp',
    imageTitle: '4K HDR & Dolby Vision 双核播放内核',
    imageSubtitle: 'dsplay_stream Rust 并发流引擎 · mpv / ExoPlayer · Anime4K 着色器',
  },
  {
    id: 'library',
    title: '跨端海报墙，本地优先',
    description:
      '内置 TMDB 智能刮削与多来源防重合并，所有配置与观影进度坚持本地优先，零强制登录；家庭或多设备亦可连接自托管 media_library 服务端或官方加密云同步。',
    bullets: [
      'TMDB 自动刮削、演职员合集索引与多来源同名片源防重合并',
      '桌面端窗口播放支持按住画面左键随手拖窗，原地长按保持 2x 快进',
      '本地优先零强制账号，支持 media_library（Go + React）自托管同步',
    ],
    image: './assets/feature-library.webp',
    imageTitle: '跨端一致智能海报墙与本地优先架构',
    imageSubtitle: 'TMDB 智能刮削 · 桌面画面左键拖窗 · media_library 自托管多端同步',
  },
] as const

export const DEVICE_SUMMARIES: DeviceSummaryItem[] = [
  {
    id: 'desktop',
    label: 'Desktop',
    summary: '固定侧栏与高密网格，窗口播放按住画面左键即可随手拖窗。',
  },
  {
    id: 'pad',
    label: 'Pad',
    summary: 'Touch-Desktop 分栏与横竖屏自适应，支持外接键鼠与画中画。',
  },
  {
    id: 'phone',
    label: 'Phone',
    summary: '液态玻璃浮动底栏、单手调节手势与内置跨端遥控器。',
  },
  {
    id: 'tv',
    label: 'TV',
    summary: '十英尺遥控器全焦点导航、刷新率匹配与手机扫码配对。',
  },
]

export const MINI_FEATURES = [
  {
    id: 'music',
    title: '无损音乐空间',
    detail: '独立专辑索引、无间隙播放、同步歌词与睡眠定时。',
  },
  {
    id: 'offline',
    title: '离线下载队列',
    detail: '后台缓存支持暂停恢复，断网观看进度联网自动回传。',
  },
  {
    id: 'watch-together',
    title: 'Watch Together',
    detail: '6 位房间码同步影厅，支持自建 Relay 中继与控权交接。',
  },
  {
    id: 'deeplink',
    title: '深度链接与遥控',
    detail: 'dsplay:// 联动快捷指令与 NFC，手机直控桌面及 TV 端。',
  },
] as const
