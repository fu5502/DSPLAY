<h1>
  <img src="assets/dsplay.png" alt="DSPLAY Logo" height="28" style="vertical-align: middle;" />
  DSPLAY
</h1>

<p>
  <strong>全平台智能媒体库与全能影音播放器</strong><br />
  <sub>Cross-platform smart media library &amp; universal player for Plex, Jellyfin, Emby, FnMOV (飞牛影视), cloud drives, NAS, and local media — based on <a href="https://github.com/edde746/plezy">Plezy</a>.</sub>
</p>

<p>
  <a href="https://play.cfanok.com">官方网站</a> ·
  <a href="#download">下载安装</a> ·
  <a href="#ios-install">iOS 安装</a> ·
  <a href="#features">核心特性</a> ·
  <a href="#fnmov">飞牛影视接入</a> ·
  <a href="#dsplay-links">深度链接</a> ·
  <a href="#building-from-source">源码构建</a> ·
  <a href="#faq">常见问题</a> ·
  <a href="#based-on-plezy">二次开发声明</a> ·
  <a href="LICENSE">GPL-3.0 协议</a>
</p>

<p>
  <a href="https://github.com/fu5502/DSPLAY/releases/latest"><img src="https://img.shields.io/github/v/release/fu5502/DSPLAY?label=release" alt="Latest release" /></a>
  <img src="https://img.shields.io/badge/platform-Windows%20%7C%20Android%20%7C%20iOS%20%7C%20macOS%20%7C%20Linux%20%7C%20TV-blue" alt="Platforms" />
  <a href="LICENSE"><img src="https://img.shields.io/github/license/fu5502/DSPLAY" alt="License" /></a>
</p>

<p align="center">
  <img src="website/public/assets/hero-desktop.webp" alt="DSPlay 桌面端发现首页" width="900" />
</p>

---

**DSPlay** 基于开源项目 [Plezy](https://github.com/edde746/plezy) 二次开发，采用 Flutter 与原生播放内核构建，并集成自托管媒体库服务端（`media_library`）与 Rust 并发流媒体引擎（`dsplay_stream`）。支持 **Plex**、**Jellyfin**、**Emby**、**飞牛影视（FnMOV）**、主流网盘（夸克、115、123、阿里云盘、百度网盘、OneDrive）、WebDAV、SMB/NAS 与本地媒体库，在桌面端、移动端与 TV 端提供一致的 4K HDR 杜比视界直放与海报墙体验。

本仓库在 Plezy 的基础上持续增强 **FnMOV 兼容层**（含 ISO 原盘 HLS 转码播放）、**SMB 局域网发现与共享浏览**、**桌面端画面拖窗**等能力，并按自己的发布节奏产出 Windows / Android 安装包与未签名 iOS 包，详见下文。

<a id="download"></a>
## 下载与安装

前往 [GitHub Releases](https://github.com/fu5502/DSPLAY/releases) 或 [产品主页](https://play.cfanok.com/#download) 获取最新版本安装包：

| 平台 | 架构 / 类型 | 获取方式（Latest Release） |
| --- | --- | --- |
| **Windows** | 安装包 / 便携版 / 自更新包 | [安装程序 (.exe)](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-windows-installer.exe) · [便携版 x64 (.7z)](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-windows-x64-portable.7z) · [便携版 arm64 (.7z)](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-windows-arm64-portable.7z) · 自更新清单 [appcast.xml](https://github.com/fu5502/DSPLAY/releases/latest/download/appcast.xml) |
| **Android / TV** | APK 分架构包 | [arm64-v8a](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-android-arm64-v8a.apk) · [armeabi-v7a](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-android-armeabi-v7a.apk) · [x86_64](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-android-x86_64.apk) |
| **iOS / iPadOS** | 未签名 IPA（自签 / 企业证书） | [dsplay-ios.ipa](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-ios.ipa)，需自行签名，见 [iOS 安装说明](#ios-install) |
| **macOS** | DMG（未签名） | [dsplay-macos.dmg](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-macos.dmg)，首次打开需右键 → 打开 |
| **Linux** | x64 / arm64 各 6 种包 | [x64 AppImage](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-linux-x64.AppImage) · [x64 deb](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-linux-x64.deb) · [x64 rpm](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-linux-x64.rpm) · [x64 flatpak](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-linux-x64.flatpak) · [x64 tar.gz](https://github.com/fu5502/DSPLAY/releases/latest/download/dsplay-linux-x64.tar.gz) · x64 pkg.tar.zst；arm64 同套产物将 `x64` 替换为 `arm64` |

> **发布范围说明**：每个 Release 发布全平台共 **25 个产物**：Windows（安装包 + x64/arm64 便携版 + 更新包 + `appcast.xml`）、Android（三种 ABI 的 APK）、iOS 未签名 IPA、macOS DMG，以及 Linux x64/arm64 各 6 种安装包（AppImage 含 zsync、deb、rpm、flatpak、pkg.tar.zst、tar.gz）。iOS IPA 与 macOS DMG 均未签名，需自行签名或按系统提示打开。

<details>
<summary>Linux Flatpak 与 AppImage 安装说明</summary>

以下说明适用于 Release 提供的 Linux 预编译包，也适用于**自行构建**出的包。

### Linux — Flatpak

通过系统包管理器安装 Flatpak 后，用构建出的 `.flatpak` 安装包执行：

```bash
flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install --user flathub org.freedesktop.Platform//25.08
flatpak install --user ./dsplay-linux-x64.flatpak
flatpak run io.github.fu5502.dsplay
```

若为 arm64 架构，请将安装包替换为 `dsplay-linux-arm64.flatpak`。

<details>
<summary>Flatpak 沙箱、视频渲染与目录权限说明</summary>

- 未上架 Flathub，上述 remote 仅用于提供 Freedesktop 运行时（`org.freedesktop.Platform//25.08`）。
- 视频播放依赖 Wayland 会话；纯 X11 会话可显示界面，但无法创建视频渲染平面。
- 默认不访问宿主或主目录文件，应用数据位于 `~/.var/app/io.github.fu5502.dsplay/`；请通过桌面文件选择器授权本地文件夹，并确保下载目录可写。
- 已启用网络、显示、音频及设备访问权限（`--device=all` 兼容 Flatpak 1.14）。

</details>

### Linux — AppImage

下载或构建出对应架构的 `.AppImage` 后，赋予可执行权限即可运行：

```bash
chmod +x dsplay-linux-x64.AppImage
./dsplay-linux-x64.AppImage
```

构建出的 AppImage 可交给 [Gear Lever](https://flathub.org/apps/it.mijorus.gearlever) 管理，或用 `AppImageUpdate` 自行更新；若宿主环境无 FUSE，可附加 `--appimage-extract-and-run` 参数启动。

</details>

<a id="ios-install"></a>
## iOS / iPadOS 安装（未签名 IPA）

DSPlay 的 iOS 包不通过 App Store 分发。CI 使用 `flutter build ios --release --no-codesign` 产出**未签名 IPA**，需要使用自己的证书重签后安装。

### 获取 IPA

1. 打开仓库的 [Build 工作流](https://github.com/fu5502/DSPLAY/actions/workflows/build.yml)，点击 **Run workflow**，勾选 **Build iOS**（可同时取消其它平台）。
2. 等待 `build-ios` 任务完成后，在该次运行页面底部的 **Artifacts** 中下载 `ios-ipa`，解压得到 `dsplay-ios.ipa`。

包内信息：Bundle ID `io.github.fu5502.dsplay`，最低 iOS 15.5，iPhone / iPad 通用。包内含 30 个动态 framework（Libmpv、ffmpeg 全套、Flutter、Sentry 等），重签时必须一并签名。

### 签名与安装

| 方式 | 有效期 / 限制 | 注意事项 |
| --- | --- | --- |
| 个人 Apple ID（Sideloadly / AltStore / SideStore） | 证书 7 天，最多 3 个自签 App | 到期需重签；iOS 16+ 需开启「开发者模式」并信任描述文件 |
| 企业证书（自备 `.p12` + `.mobileprovision`） | 取决于证书本身 | 需重签全部嵌套 framework；企业分发无需开发者模式；共享证书被吊销后可用新证书以同一 Bundle ID 覆盖安装，数据一般保留 |

- 安装后在「设置 → 通用 → VPN 与设备管理」中信任证书。
- 若提示 Bundle ID 冲突，签名工具可自动修改 Bundle ID；但请**每次签名保持一致**，否则会被系统视为另一个 App，数据无法继承。
- 自签 / 企业签名均无法使用应用内自动更新，升级时重新下载 IPA 重签即可。

<a id="features"></a>
## 核心特性

### <img src="assets/readme_icons/browse.svg" height="20" alt="" align="center" /> 多源聚合与网盘直放
- **主流媒体服务器**：同时连接多个 **Plex**、**Jellyfin**、**Emby** 与 **飞牛影视（FnMOV）** 服务器，跨服统一展示与搜索电影、剧集、合集与演职员
- **FnMOV 深度兼容**：FnMOV 影视库直接进入完整「浏览」网格，`.strm` 解析真实直链，ISO 原盘走服务端 HLS 转码播放，详见 [飞牛影视接入](#fnmov)
- **网盘 OAuth 挂载**：原生支持 **夸克网盘**（含 PC 扫码与 FN 模式）、**115 网盘**、**123 云盘**、**阿里云盘**、**百度网盘** 与 **OneDrive** 授权挂载直放
- **局域网与本地存储**：支持 **WebDAV**、**SMB / NAS**（群晖、极空间等）与本地文件夹直读扫描；SMB 挂载支持局域网自动发现（NetBIOS 广播 + 445 端口探测）、共享列表浏览与 UNC 路径直接粘贴
- **智能海报墙**：内置 TMDB 刮削、清晰度 / HDR / 杜比视界 / 音频规格角标、筛选排序、字母索引与随机播放
- **跨库续播聚合**：沉浸式影院级发现首页把「继续观看」与「下一集」自动聚合多库、多服中的同一片源，播前可一键切换清晰度与来源路径，播放中也可自选版本或片源

<p align="center">
  <img src="website/public/assets/feature-library.webp" alt="DSPlay 跨库海报墙" width="800" />
</p>

### <img src="assets/readme_icons/explore.svg" height="20" alt="" align="center" /> 自托管媒体库服务端（`media_library`）
- **Go + React 一体化服务端**：内置轻量后端与 Web 管理控制台，可一键部署到自有服务器
- **成员与权限体系**：支持多账号/成员管理、设备管理、扫码配对与个人偏好/观影记录云端同步
- **托管网盘与扫描器**：在服务端集中托管网盘 OAuth 凭证，支持增量扫描、全盘扫描、NFO 解析与手动匹配纠正
- **弹幕与字幕服务**：内置弹幕匹配与字幕接口，多端无缝获取弹幕与外挂字幕

### <img src="assets/readme_icons/playback.svg" height="20" alt="" align="center" /> 原生流媒体引擎（`dsplay_stream`）与 4K HDR 播放
- **Rust 并发流调度**：内置 `native/dsplay_stream` 引擎，支持多线程分片并发拉流、播放需求调度与网盘直链无感自动续期
- **双播放内核**：桌面端 / iOS / tvOS / Linux 基于 **mpv**，Android 支持 **ExoPlayer** 与 mpv 切换
- **画质与解码**：支持 HEVC、AV1、VP9 等高码率硬解，支持 4K HDR10 与 Dolby Vision[^hdr]
- **ISO / 蓝光原盘**：FnMOV 库中的 ISO 不再把 UDF 镜像直接交给解复用器，而是通过服务端 HLS 转码播放，可正常起播、暂停与拖动进度；首次打开需等待服务端生成播放列表
- **字幕、弹幕与调校**：ASS / SSA / SRT / PGS 全格式渲染与实时样式预览、在线字幕搜索[^plex]、弹幕密度调节、0.25x–8x 倍速、音画延迟偏移与 50%–200% 画面缩放
- **音频与增强**：多声道音频直通[^pass]、声道限制与响度均衡、环境光效、Anime4K 等 GLSL 着色器预设[^mpv]、片头片尾跳过、画中画[^pip]、刷新率匹配[^rrm] 与外部播放器联动[^android]

<p align="center">
  <img src="website/public/assets/feature-player.webp" alt="DSPlay 4K HDR 杜比视界播放" width="800" />
</p>

<p align="center">
  <img src="website/public/assets/preview-subtitles.webp" alt="DSPlay 字幕与弹幕调校" width="800" />
</p>

### <img src="assets/readme_icons/customization.svg" height="20" alt="" align="center" /> 全平台 V3 交互体验
- **全端覆盖**：适配 Windows（x64 / arm64）、macOS、Linux（x64 / arm64）、Android / Android TV、iOS / iPadOS / tvOS
- **三端专属布局**：桌面端固定侧栏、面包屑顶栏与单页平铺设置中心；移动端液态玻璃浮动底栏与单手手势影院；平板 Touch-Desktop V3 布局；TV 端完整遥控器 / 键盘 / 手柄焦点导航
- **桌面端画面拖窗**：窗口模式下在播放画面上按住鼠标左键拖动即可移动窗口，无需按住标题栏；先按住不动仍是长按 2 倍速，控制栏显示或隐藏时都可用
- **外观与个性化**：默认 OLED 纯黑与多套主题色（支持自定义主题编辑器）、强制桌面 TV 模式、自定义桌面快捷键[^desktop]、配置导入导出与多语言界面

<p align="center">
  <img src="website/public/assets/mobile-showcase.webp" alt="DSPlay 移动端发现、剧集与详情界面" width="800" />
</p>

### <img src="assets/readme_icons/live-tv.svg" height="20" alt="" align="center" /> IPTV、直播与 DVR
- **自定义 IPTV**：支持 M3U 播放列表管理、多直播源切换与卡片化频道浏览
- **Live TV & EPG**：电子节目单（EPG）、正在播出概览、频道收藏与 DVR 录制规则管理[^plex]

### <img src="assets/readme_icons/music.svg" height="20" alt="" align="center" /> 音乐库与独立播放器
- **完整音乐浏览**：艺术家、专辑、曲目浏览与 Instant Mix 混合播放
- **无缝播放体验**：无间隙切换、播放队列管理、同步歌词[^lyrics]、迷你播放器、睡眠定时与后台锁屏/媒体键控制[^bgaudio]
- **离线与音质**：支持原始无损 / 320 / 192 / 128 kbps 码率切换与离线专辑缓存

### <img src="assets/readme_icons/downloads.svg" height="20" alt="" align="center" /> 离线下载、一起看与生态集成
- **离线缓存**：后台队列支持暂停/恢复、自动同步规则与离线播放状态回传[^dl]
- **Watch Together**：基于 [Open Watch Party](https://openwatch.party) 的 6 位房间码同步观影，支持自建 Relay 与房主权限交接
- **生态与遥控**：集成 Trakt、MyAnimeList、AniList、Simkl、Seerr、MDBList、Discord Rich Presence[^desktop]、Watch Next / tvOS Top Shelf[^shelf]、DSPlay Remote 手机遥控桌面与 TV 端，以及 [`dsplay://` 深度链接](#dsplay-links)

[^plex]: 仅 Plex 支持。
[^hdr]: Windows、macOS、iOS、tvOS 与 Linux（需支持色彩管理的 Wayland 合成器）提供应用内 HDR 开关；Dolby Vision 支持 Android、macOS 与 Apple TV。
[^pass]: 支持桌面端、Android TV 与 Apple TV。
[^mpv]: 需使用 mpv 播放内核（Android 默认使用 ExoPlayer）；Apple 平台杜比视界直通时不应用着色器。
[^pip]: 支持 Android、iOS 与 macOS（Android TV 与 Apple TV 除外）。
[^rrm]: 支持 Windows、Android 与 tvOS。
[^android]: 支持在 Android 上同步外部播放器进度。
[^lyrics]: 需媒体服务器提供歌词数据。
[^bgaudio]: tvOS 在切入后台时会暂停音乐播放。
[^dl]: tvOS 暂不支持离线下载。
[^desktop]: 仅桌面端支持。
[^shelf]: 支持 Android TV / Fire TV 与 tvOS。

<a id="fnmov"></a>
## 飞牛影视（FnMOV）接入

DSPlay 原生兼容飞牛 NAS 自带的 **飞牛影视（FnMOV）** 服务端，无需安装插件，也不需要额外的转码或代理服务。

<p align="center">
  <img src="website/public/assets/preview-fnmov.webp" alt="DSPlay 飞牛影视兼容层界面" width="800" />
</p>

### 添加服务器

在「添加服务器」中选择 **Jellyfin**，填入飞牛影视的访问地址与账号密码即可。FnMOV 兼容 Jellyfin 的登录与库接口，DSPlay 会按服务器名称自动识别并启用兼容层，之后无需手动配置。

> FnMOV 兼容层按服务端名称识别（名称包含 `FnMOV` 或 `飞牛`）。如果在飞牛后台改过服务器名称，请保留这两个关键字，否则兼容层不会启用。

### 支持情况

| 能力 | 说明 |
| --- | --- |
| 登录与鉴权 | 复用 Jellyfin 登录流程；HLS 播放列表与分片按 FnMOV 要求使用裸访问令牌，客户端在单次播放内自动覆盖请求头 |
| 库浏览 | 电影 / 剧集库正常浏览、搜索、筛选与续播；FnMOV 的「推荐」接口只返回一条「最近添加」，因此 FnMOV 库隐藏该标签并直接进入完整「浏览」网格 |
| `.strm` 片源 | 调用 FnMOV 播放接口解析真实直链后直放 |
| ISO 光盘镜像 | 调用 FnMOV 播放接口获取服务端转码的 HLS 播放列表，支持起播、暂停与任意拖动进度 |
| 海报与背景图 | 使用 FnMOV 服务端提供的图片资源展示海报与背景图 |

### ISO 播放说明

旧版本会把整张 UDF 光盘镜像的字节直接交给播放器，解复用器会报 `mpeg: read_timestamp() failed in the middle`。现在 DSPlay 改为向 FnMOV 请求 HLS 转码流：

- 首次播放需要服务端生成播放列表，起播比普通文件慢几秒；
- 音轨默认使用默认音轨，暂不支持在播放前切换；
- 服务端不烧录字幕，字幕由播放器加载同目录外挂字幕；
- 画质与 HDR 表现取决于飞牛服务端的转码能力。

如果 FnMOV 播放接口解析失败，DSPlay 会自动回落到普通 Jellyfin 播放路径，不影响其它服务器的使用。

<a id="dsplay-links"></a>
## `dsplay://` 深度链接

支持从桌面启动器、Home Assistant、NFC 标签或快捷指令直接唤起 DSPlay 播放指定片源或切换频道。任意链接均可追加 `profile=<profile>` 参数（支持 Profile ID、Plex Home UUID 或不区分大小写的名称）。

| 链接格式 | 作用 |
| --- | --- |
| `dsplay://open` | 启动或唤起 DSPlay |
| `dsplay://play?server=<server>&id=<item>` | 播放指定服务器上的具体条目（全后端通用） |
| `dsplay://play?type=movie\|show&tmdb=<n>` | 按外部 ID 跨服匹配播放，支持 `tmdb`、`tvdb`、`imdb=tt<n>` 或 `plex=<hash>` |
| `dsplay://live?channel=<channel>` | 按频道 Key、频道号或呼号调谐直播频道，可选 `server=<server>` 与 `start=beginning\|live` |

针对剧集，`mode=next`（默认）播放下一集，`mode=shuffle` 随机播放；在任意影片或剧集菜单中点击 **Show link**、在 **Switch Profile** 中点击 **Show profile link** 均可直接复制链接或查看二维码。

```sh
# Android / Android TV（通过 adb 调起）
adb shell am start -a android.intent.action.VIEW -d "dsplay://play?type=show\&tvdb=81189\&profile=Kids"

# macOS
open "dsplay://play?type=movie&tmdb=603"
```

在 iOS 上可通过「快捷指令」中的 **打开 URL** 动作调用。

<a id="building-from-source"></a>
## 项目结构与从源码构建

```text
├── lib/                    # Flutter 客户端源码（UI、状态管理、播放器、多源存储、i18n）
├── native/
│   ├── dsplay_stream/      # Rust 多线程并发流调度与直链续期引擎
│   └── dsplay_launcher/    # Windows 便携自更新启动器（Rust）
├── media_library/          # 自托管 Go 媒体库服务端 + React Web 控制台（web/）
├── android/ ios/ macos/    # 各平台原生工程与插件胶水层
├── linux/ windows/ tvos/   # 桌面与 TV 端原生渲染、打包脚本
├── packages/               # 本地固定的依赖包副本
└── scripts/                # 代码生成、CI 校验与质量检查脚本
```

### 环境准备

- **Flutter SDK**：`3.47.0+`（推荐使用项目固定版本）
- **Rust 工具链**：构建 `native/dsplay_stream`（全平台流媒体引擎）与 `native/dsplay_launcher`（Windows 启动器）
- **Go 1.26+ & Node.js**：仅在本地编译或部署 `media_library` 服务端与 Web 控制台时需要
- 一个可用的 **Plex / Jellyfin / Emby** 服务器、**DSPlay 媒体库服务端**，或网盘 / WebDAV / SMB / 本地片源

### 快速开始

```bash
git clone https://github.com/fu5502/DSPLAY.git DSPlay
cd DSPlay
flutter pub get
scripts/codegen.sh
flutter run
```

### 各平台构建命令

```bash
# Windows（需 Visual Studio C++ 桌面开发工具链）
flutter build windows --release

# Android（分架构 APK）
flutter build apk --release --split-per-abi

# iOS：CI 产出的未签名 IPA 即来自这条命令
flutter build ios --release --no-codesign
```

> 本项目依赖固定版本的 libmpv 与 Rust 流媒体引擎，CI 会在构建前按平台拉取并放置这些原生依赖。手工构建前请参考 [build.yml](.github/workflows/build.yml) 对应平台的准备步骤；Windows 便携版、自更新包与 `appcast.xml` 也在该流程中生成。

<details>
<summary>代码生成与多语言翻译（slang）</summary>

修改模型定义或带注解的代码后运行：

```bash
scripts/codegen.sh
```

修改 `lib/i18n/*.i18n.json` 后运行键结构对齐与代码生成：

```bash
python3 scripts/checks/clean_translations.py --clean
dart run slang
```

</details>

<details>
<summary>服务端构建与部署（media_library）</summary>

```bash
# 构建 Web 控制台
cd media_library/web
npm install
npm run build

# 运行服务端单元测试与构建
cd ..
go test ./...
go build ./cmd/media-library
```

</details>

### 自建元数据服务器

客户端默认使用 DSPlay 官方元数据服务。如果你希望自行托管 TMDB 代理、封面缓存与账号体系，可以部署仓库内的 `media_library`（Go + React）。

**Docker 部署**

```bash
docker build -t dsplay-media-library media_library
docker run -d --name dsplay-media-library \
  -p 8090:8090 \
  -v dsplay-media-library-data:/data \
  dsplay-media-library
```

容器默认监听 `0.0.0.0:8090`，数据卷 `/data` 保存 SQLite 数据库、`master.key` 与封面缓存。

**二进制部署**

`media_library/build.ps1` 会构建 Web 控制台、运行 Go 测试并产出 `media-library.exe`。常用启动参数：

| 参数 | 环境变量 | 说明 |
| --- | --- | --- |
| `-addr` | `LIBRARY_ADDR` | HTTP 监听地址，默认 `:8090` |
| `-data-dir` | `LIBRARY_DATA_DIR` | SQLite、`master.key` 与封面缓存目录，默认 `./library_data` |
| `-tmdb-api-key` | `LIBRARY_TMDB_API_KEY` | 默认 TMDB v3 API Key 或 v4 令牌 |
| `-admin-user` / `-admin-password` | `LIBRARY_ADMIN_USER` / `LIBRARY_ADMIN_PASSWORD` | 初始平台管理员账号 |

```powershell
cd media_library
./build.ps1
./media-library.exe -addr 0.0.0.0:8090 -data-dir ./library_data `
  -tmdb-api-key "<TMDB_KEY>" -admin-user admin -admin-password "<PASSWORD>"
```

首次启动后访问 `http://<服务器地址>:8090/admin`，使用管理员账号登录并完成初始化：配置 TMDB API Key、注册方式与邀请码等。`-data-dir` 中的 SQLite 数据库、`master.key` 和封面缓存需要定期备份，其中 `master.key` 丢失后已加密的凭据将无法恢复。

**客户端接入**

设置 → 存储 / 刮削设置 → 元数据服务器，填入服务地址（例如 `http://<服务器地址>:8090`），可选填访问令牌；地址留空即恢复官方服务。若客户端已登录同一台自建服务器，令牌可留空，会自动使用登录令牌。服务端需在 Web 管理后台配置 TMDB API Key；如需匿名访问，请开启公开元数据。

> 该服务端只提供元数据与图片代理，不扫描本地文件，也不中转视频流。自建源同样可以替换为兼容同类接口的第三方元数据服务，请自行确认其 License、反爬限制与服务条款（ToS）。

<details>
<summary>打包 Linux Flatpak</summary>

用于在对应架构的 Linux 上将**已完成原生依赖解析的 Release Bundle**（含固定版本的 `libmpv` 与共享库）打包为 `.flatpak`（注意：仅运行 `flutter build linux` 不会包含全部打包依赖，需先按 [build.yml](.github/workflows/build.yml) 准备 Bundle）：

```bash
sudo apt-get update
sudo apt-get install -y flatpak flatpak-builder imagemagick
flatpak remote-add --user --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install --user flathub org.freedesktop.Platform//25.08 org.freedesktop.Sdk//25.08

BUNDLE_DIR=build/linux/x64/release/bundle
python3 linux/packaging/build-flatpak.py --bundle "$BUNDLE_DIR" --arch x64 --output "$PWD"
```

该命令会在当前目录生成 `dsplay-linux-x64.flatpak`（arm64 请传入对应 bundle 目录与 `--arch arm64`）。校验运行时依赖可执行：

```bash
python3 linux/packaging/check-flatpak.py
```

在无 GPU 的容器中可使用 `flatpak run --env=GALLIUM_DRIVER=softpipe io.github.fu5502.dsplay` 进行软件渲染启动验证。

</details>

<details>
<summary>本地质量检查与端到端测试</summary>

```bash
# 运行本地完整静态检查、格式校验与脚本守卫
scripts/ci_checks.sh

# 安装 Git pre-commit 钩子
scripts/setup_hooks.sh

# 运行 Maestro 端到端测试（需 Android 模拟器与 Docker）
python3 scripts/maestro/run_maestro.py basic
```

</details>

<a id="release"></a>
## 版本与发布

- 版本号在 `pubspec.yaml` 的 `version:` 字段递增（当前 `2.27.20+231`），客户端显示的版本来自构建时注入的 `APP_VERSION`。
- 发布由 GitHub Actions 的 [Build 工作流](https://github.com/fu5502/DSPLAY/actions/workflows/build.yml) 完成：手动触发并传入 `release_tag`（须与 `pubspec.yaml` 版本一致），即可构建全平台产物并创建对应 Release。
- 每个 Release 固定发布 **Windows / Android / iOS / macOS / Linux** 共 25 个产物：Windows 安装包与双架构便携版、Android 三种 ABI、iOS 未签名 IPA、macOS DMG、Linux x64/arm64 各 6 种包。
- Windows 客户端通过 Release 中的 `appcast.xml` 与 `dsplay-windows-*-update.zip` 实现自动更新。

<a id="faq"></a>
## 常见问题

<details>
<summary>飞牛影视库的「推荐」页只显示一排、下面全是空白？</summary>

FnMOV 的「推荐」接口对每个库只返回一条「最近添加」。2.27.3 起 FnMOV 影视库不再显示「推荐」标签，直接进入完整「浏览」网格；旧版本保存过「推荐」偏好的库也会自动回落到「浏览」。
</details>

<details>
<summary>播放 ISO 报 <code>mpeg: read_timestamp() failed in the middle</code>？</summary>

这是旧版本把 UDF 光盘镜像直接交给播放器的结果。2.27.3 起 FnMOV 的 ISO 改走服务端 HLS 转码，请确认客户端已升级，并检查飞牛服务端是否具备转码能力。
</details>

<details>
<summary>ISO 起播慢、不能切换音轨？</summary>

ISO 播放需要服务端先生成 HLS 播放列表，起播会比普通文件慢几秒；当前固定使用默认音轨，字幕由播放器加载同目录外挂字幕。
</details>

<details>
<summary>FnMOV 播放提示鉴权失败（Auth Failed / <code>code -2</code>）？</summary>

请先确认账号密码仍然有效、服务端版本未改动播放接口。DSPlay 会按 FnMOV 的要求在播放请求中使用裸访问令牌；若飞牛升级后调整了鉴权方式，需要更新客户端。
</details>

<details>
<summary>iOS 安装后无法打开，或提示「无法验证 App」？</summary>

个人 Apple ID 自签的证书 7 天到期，需要在签名工具中重新签名；企业证书被吊销时同样会无法打开，用新证书以同一 Bundle ID 覆盖安装即可。详见 [iOS 安装说明](#ios-install)。
</details>

<details>
<summary>局域网里发现不到 SMB 服务器？</summary>

SMB 自动发现依赖 NetBIOS 广播与 445 端口探测，部分网络会屏蔽广播或开启 AP 隔离。此时可直接在主机地址中粘贴 `\\服务器\共享` 形式的 UNC 路径，或手动填写 IP 与共享名。
</details>

## 参与贡献

开发规范、代码格式化、测试流程及翻译指南请参见 [CONTRIBUTING.md](CONTRIBUTING.md)。

<a id="based-on-plezy"></a>
## 基于 Plezy 与 TTPlay 二次开发 & 致谢

DSPlay 是基于开源项目 **[Plezy](https://github.com/edde746/plezy)** 与 **[TTPlay](https://github.com/ttainet/TTPlay)** 二次开发的独立衍生版本，拥有独立的应用名称、图标徽标、URL Scheme（`dsplay://`）、服务端与发布体系；DSPlay 由本项目维护者独立开发与维护，与上游项目无隶属或官方背书关系。

同时感谢以下开源项目与生态支持：

- [Plezy](https://github.com/edde746/plezy) — 本项目二次开发的上游基础项目
- [TTPlay](https://github.com/ttainet/TTPlay) — 本项目二次开发的上游项目
- [Flutter](https://flutter.dev) — 跨平台 UI 与渲染框架
- [mpv](https://mpv.io)、[ExoPlayer](https://developer.android.com/media/media3/exoplayer) 与 [libass-android](https://github.com/peerless2012/libass-android) — 音视频解码与字幕渲染内核
- [Anime4K](https://github.com/bloc97/Anime4K) — 实时视频超分与画质增强着色器
- [Plex](https://www.plex.tv)、[Jellyfin](https://jellyfin.org) 与 [Emby](https://emby.media) — 媒体服务器生态

## 开源协议

DSPlay 基于 **[GNU General Public License v3.0 (GPL-3.0)](LICENSE)** 协议开源。该协议仅涵盖源码本身，不涵盖上游 Plezy 与 TTPlay 名称及徽标；基于本仓库代码进行二次分发时请同时遵守 GPL-3.0 协议及 [TRADEMARKS.md](TRADEMARKS.md) 中的相关规定。
