# 夸克网盘播放并发机制、斐讯 N1 瓶颈分析与优化路线备忘

> **文档目的**：汇总当前现象、夸克官方 PC 客户端（`libu3player.dll`）逆向实证、TTPlay 现状对比、斐讯 N1 硬件/系统特性及 `2.26.21` 诊断日志归因方法，待收到 N1 一手实测日志后直接拍板落地优化方案。

---

## 1. 问题背景与当前现象

- **已观测现象**：
  1. 开启多线程缓冲时，体感反而比关闭多线程缓冲更慢。
  2. 关闭多线程缓冲后，在网络本身不限速的场景下，单连接即可跑到约 **6 MB/s（~48 Mbps）**。
  3. 在 TV（斐讯 N1）上播放 4K 影片时，无论是否开启多线程都容易觉得卡顿，急需区分到底是**公网/夸克网盘限速**、**碎分片与 302 损耗**、**多线反惩罚**、**主 UI Isolate 单核过载**，还是 **N1 解码/渲染性能瓶颈**。
- **当前诊断版本状态**：
  - `2.26.21+181`（提交 `08f1f7c87`）已合入全链路诊断日志并触发构建，待 N1 更新后分别录制“关闭/开启多线程缓冲”的对比日志并上传分析。

---

## 2. 夸克官方播放器（`libu3player.dll` / `[apollo 2.24.4.143]`）多线并发实证机制

结合 [QuarkCloudDrive-播放并发逆向分析.md](../QuarkCloudDrive-播放并发逆向分析.md) 与对 `NormalDLScheduler`（RVA `0x23c2e8`–`0x24696b`）的反汇编分析，夸克官方的并发缓冲并不是固定并发硬切小块，而是一套**按需扩缩 + 大区间连续拉流 + 软截断/二分劈半**系统：

1. **自适应连接数决策（`DLAutoMultiConnectionStrategy`，`0x22830c` / `0x22928c`）**
   - **初始为单线（`cur_cnt = 1`）**，仅当线上配置命中且用户类型为 `SUPER_VIP|Z_VIP` 时启用策略。
   - 根据最近实测吞吐与需求缓冲量折算连接数，并 `clamp(1, max_cc)`（本机 `cms_config` 下发 `enable:1,scene:6,user_type:SUPER_VIP|Z_VIP`，未下发 `max_cc` 时默认上限为 **5**）。
   - 若测速已达标或满足历史速度充分条件（`history_speed_sufficient`），自动**回落到 1 条连接**；若服务端不支持并发 Range，则降级单任务。
2. **动态分块大小，而非固定几 MiB（`calcSegmentSize`，`0x241e58` + `0x24244c` + `findRestrictEnd` `0x242b0c`）**
   - 先按缓冲时长换算预取字节窗口（本机 `cms_config` 下发 `ap_max_buffer = 60000` 即 **60 秒**，常量 `0x962ae0` 显示最长上限 **120000 ms / 120 秒**），同时受缓存剩余空间约束。
   - 单块大小公式：
     $$\text{segSize} = \max\left(64\text{ KiB},\ \min\left(\text{maxSegmentSize},\ \left\lceil\frac{\text{windowLen}}{N}\right\rceil\right)\right)$$
     其中最小下限常量 `[this+0xF0] = 0x10000`（`64 KiB`），上限由配置键 `rw.instance.dl_segment_size` / `rw.global.dl_segment_size` 控制（当前本机配置未下发截断上限）。
   - 在 4K 高码率下，60 秒缓冲窗口通常为几十到上百 MB，按 1~5 线均分后**每个任务负责十几～几十 MB 的连续区间**，TCP 拥塞窗口可以充分爬满。
3. **单线扩多线不断流：`setSoftRangeEnd`（`adjustTaskIfMaxTaskCountChanged`，`0x23e11c`）**
   - 当连接数从 `1` 扩为 `>1` 时，不会掐断当前正在高速拉流的第 1 条连接，而是根据其最近 3 秒（`0xBB8` ms）均速加上 `rtt + 3.0s` 算出它“安全能跑完的前方缓冲区终点”，通过 `setSoftRangeEnd`（`0x26dc90`）给它设置软终点，然后把之后的字节空洞分配给新连接。
4. **空闲二分劈半防木桶效应（`segmentOtherTaskIfNeeded`，`0x2462dc`）**
   - 当存在空闲连接槽位且大块任务出现尾块慢时，扫描正在运行的任务，挑出**剩余未下载字节最多**、且满足以下条件的任务进行切半（Work-Stealing）：
     - 按最近 3 秒均速估算，剩余时间 `> 4s`；
     - 剩余长度 `> max(3 * segSize, 2 * minSegSize)`。
   - 计算中点 `mid = (curPos + rangeEnd) / 2`：原任务调用 `setSoftRangeEnd(mid)` 继续下载前半段，空闲连接新开任务下载 `[mid + 1, oldEnd]`。
5. **异常慢任务重连（`restartBadDLTaskIfNeeded`，`0x245f30`）**
   - 检查任务持续读取耗时与连接后 3 秒平均速度，判定为死/坏连接后从当前进度位置重建任务。
6. **运行层级与链路**
   - 全程在原生 C++（`libu3player.dll` + `unet.dll`）中直接写入缓冲并喂给 `libapolloffmpeg.dll`，**没有本地 HTTP loopback 二次转发**。

---

## 3. 夸克原版 vs TTPlay 当前实现逐项对照

| 对比维度 | 夸克官方（`libu3player.dll`） | TTPlay 当前实现 | 关键差异与体感影响 |
| :--- | :--- | :--- | :--- |
| **连接数启停策略** | 初始 **1** 线；按吞吐与缓冲水位在 **1~5** 间动态算，**达标自动回落 1 线** | 首块读满 `512 KiB` 后**无条件拉满**（Android **4** 线 / PC **6** 线，见 [playback_prefetch_cache.dart](../lib/storage/playback_prefetch_cache.dart#L47-L53)） | 单线本来就够跑 6 MB/s 时，官方会留在 1 线；TTPlay 却强行开 4–6 线抢连接与 CPU |
| **分块粒度** | 动态大块：`ceil(窗口字节 / N)`，通常**十几～几十 MB** 连续拉流 | **写死固定 `chunkSize = 1 MiB`**（[playback_prefetch_cache.dart](../lib/storage/playback_prefetch_cache.dart#L45)） | 6 MB/s 下每秒发 **6 个**新 Range 请求，每次都要重付建连/TTFB 甚至重复 302 跳转（[L871](../lib/storage/playback_prefetch_cache.dart#L871)），TCP 刚爬坡就结束 |
| **缓存窗口** | 按 `60s` 时长（封顶 `120s`）动态换算字节 | 固定总字节预算：Android `16 MiB` / PC `32 MiB` | 对超高码率 4K 原盘，16 MiB 仅够约 2 秒缓冲窗口 |
| **扩线与防尾块拖慢** | 扩线用 `setSoftRangeEnd` 保住热连接；尾块慢用**空闲二分劈半**抢前半/后半 | 无动态劈半；仅 3 秒未进度后发一条 `hedge` 对冲同一 `1 MiB` 块 | 短请求高频并发叠加对冲，容易加剧源站竞争与内存抖动 |
| **限速感知与回退** | 实时按 `perConn` 历史速度与失败次数回落单线 | **仅收到 `HTTP 429` 时并发减半**（[L890-L900](../lib/storage/playback_prefetch_cache.dart#L890-L900)） | 若 CDN 采用静默压低单线速度（不返 429），TTPlay 无法感知并回退 |
| **会员分级** | 读 `user_type`，仅 `SUPER_VIP\|Z_VIP` 开放多线 | [quark_storage_driver.dart](../lib/storage/drivers/quark_storage_driver.dart#L382-L395) 播发通道未按会员等级调整，默认统一上限 | 非高等级会员强开多线更易触发隐性降速 |
| **运行线程 / 进程** | C++ 原生引擎直连 + 直喂解码器，零本地代理 | `StreamProxy` + `PlaybackPrefetchCache` 由 [MountManager](../lib/storage/mount_manager.dart#L31-L35) 持有，**全在 Flutter 主 UI Isolate 单线程跑** | 多路 TLS 加解密、`1 MiB` `Uint8List` 分配/GC、loopback Socket 写回与 UI 渲染全挤在 1 个核 |
| **界面速度显示口径** | 内部直读 | [player_prompt_overlays.dart](../lib/screens/video_player/widgets/player_prompt_overlays.dart#L201-L208) 读取播放器 `cache-speed` | 是**合并按序交付给播放器的总速**（正常约等于总速；遇 chunk 0 队头阻塞会偏低，命中预取缓存瞬间会虚高） |

---

## 4. 斐讯 N1 硬件瓶颈与 TV 系统备忘

### 4.1 硬件真实画像（Amlogic S905D）
- **配置**：4 核 Cortex-A53 @ 1.5 GHz（**无 ARMv8 硬件 AES/Crypto 指令**）+ Mali-450 GPU + **2 GB 内存** + 千兆有线网口。
- **VPU 4K 硬解本身够用**：局域网明文下硬解 4K@60fps HEVC 10bit / H.264 流畅。
- **实际容易被拖垮的环节**：
  1. **单核 TLS 软解瓶颈**：夸克走 HTTPS，所有拉流在主 UI Isolate 跑时，4 路 TLS 解密压在 1 个弱 A53 核上，开销数倍于单线。
  2. **2 GB 内存吃紧**：Android TV + Flutter + 解码缓冲 + 16 MiB 预取缓存池 + Dart GC 频繁触发，易抖动。
  3. **非硬解场景直接崩掉**：AV1（S905D 无硬解）、复杂 ASS 字幕或 MPV 退化软解（`hwdec=no`）时，即使网速 6 MB/s 仍会卡顿掉帧。

### 4.2 N1 精简 TV 系统备忘（TTPlay 要求 `minSdk = 25`）
- **Android 7.1.2 精简版（最稳最省内存，首选）**：
  - **Webpad 官改（W大）** / **YYF 无语音精简版** / 恩山养老精简版：满足 `minSdk = 25`，后台最少、驱动最稳（千兆网口/蓝牙/遥控/硬解）。可用 ADB 禁用冗余服务 + 配极简桌面。
- **Android 9 ATV 精简版**：
  - 需找**标明 N1 专用适配**的包（如 N1 适配版 SlimBOX / 恩山 ATV9 精简），网络栈和 MediaCodec 更新，但内存占用显著高于 7.1.2。
- **CoreELEC**：纯 Kodi 系统，不能跑 Android APK（无法装 TTPlay），仅适合纯 NAS 本地观影。

---

## 5. `2.26.21` N1 一手实测采集清单与日志归因表

### 5.1 建议实测操作
更新到 `2.26.21` 后，在 N1 上用**同一部卡顿的 4K 影片**：
1. **第一轮（关闭多线程缓冲）**：播放 30–60 秒（覆盖开播缓冲与卡顿时刻）。
2. **第二轮（开启多线程缓冲）**：同样播放 30–60 秒。
3. 上传客户端日志后进行对比分析。

### 5.2 日志关键字段速查判据

| 日志标签与源文件 | 重点看的字段 | 如何定性瓶颈 |
| :--- | :--- | :--- |
| **`Single-stream open:`**<br>（[http_range_reader.dart](../lib/storage/http_range_reader.dart#L146-L149)） | `status`、`ttfb=...ms`、`redirects`、`host` | 评估单线模式下 302 跳转耗时与首包延迟（对比是否和多线程分片 TTFB 差距巨大） |
| **`Prefetch stats:`**<br>（[playback_prefetch_cache.dart](../lib/storage/playback_prefetch_cache.dart#L476-L488)） | `up`、`down`、`perConn`、`conn`、`hedges`、`retries`、`ttfb=avg(max)`、`redir` | **核心对照**：看开多线后 `perConn` 是否相对单线暴跌（CDN 隐性限速）、`ttfb/redir` 是否频繁吃掉耗时、或 `up` 高但 `down` 低（队头阻塞） |
| **`Stream proxy /s stats:`**<br>（[stream_proxy.dart](../lib/storage/stream_proxy.dart#L743-L759)） | `rate`、`upWait%`、`downWait%`、`pauses`、`reqs` | **`upWait%` 高（>70%）** → 真带宽/上游缓存慢；<br>**`downWait%` 高 + `pauses` 多** → 上游足够快，是播放器自身拉流/解码阻塞背压 |
| **`Playback diag (periodic/stall):`**<br>（[playback_diagnostics_logger.dart](../lib/screens/video_player/playback_diagnostics_logger.dart)） | MPV：`cacheSpeed`、`cache(s)`、`fwBuf`、`vBitrate`、`hwdec`、`drops`、`decDrops`<br>ExoPlayer：`net`、`cache(s)`、`vBitrate`、`dec`、`drops`<br>共有：`loopLagMax`、`spikes` | 1. **`vBitrate > net/cacheSpeed` 且 `cache` 跌近 `0s`** → 真实网速跟不上片源码率；<br>2. **`hwdec=no` 或 `drops/decDrops` 持续涨且 `cache` 充足** → N1 解码/渲染性能不足；<br>3. **`loopLagMax` 动辄几百 ms、`spikes > 0`** → Dart 主 UI Isolate 被代理/多线 TLS 拖垮 |

---

## 6. 后续架构改造方案对比与决策路径

### 6.1 可选工程方案对比

1. **方案 A（推荐首选）：独立后台 Isolate 代理 + 夸克式动态调度重构（纯 Dart）**
   - **线程隔离**：把 `StreamProxy`、`PlaybackPrefetchCache`、`HttpRangeReader` 整体迁出主 UI Isolate，必要时使用多 Worker Isolate 分担 TLS 解密并通过 `TransferableTypedData` 零拷贝交付，主 Isolate 只负责按需刷新链接。
   - **算法升级（对齐 `libu3player.dll`）**：
     - 初始 `1` 线起跑，按实测速率与需求码率在 `1~5` 线动态扩缩，单线达标即留单线；多线收益不升反降时自动回落 `1` 线；
     - 取消固定 `1 MiB` 碎分片，改用大区间连续拉流（按缓冲窗口/并发数切分）+ 软终点（`softRangeEnd`）+ 空闲二分劈半；
     - 缓存 302 重定向后的最终 CDN URL 避免每块重复跳转。
   - **优势**：100% 跨 5 平台一份代码、零额外原生编译链风险，先消灭“80% 算法浪费 + 100% 主线程卡顿”。

2. **方案 B（可与方案 A 搭配）：单线场景直通原生播放器（绕过本地代理）**
   - 当决策为“单线足够”且链接无需代理特殊重写时，直接把带过期续期兜底的 CDN 直链 + `User-Agent`/`Cookie`/`Referer` 交给 MPV / ExoPlayer 原生 C/OkHttp 网络层拉流，**彻底省掉 loopback 二次转发和 Dart 堆拷贝**（对 S905D 这类弱盒单线极限吞吐最友好）。

3. **方案 C（若方案 A 在 N1 上仍触顶再启用）：跨平台 Rust 原生代理库**
   - 用 Rust（`tokio` + `hyper` + `rustls`/原生根证书）实现多核异步代理，复用仓库已在 [android/app/build.gradle.kts](../android/app/build.gradle.kts#L208-L230) 跑通的 `TTPlay-deps` 预编译分发机制（类似 `libdovi`），通过极简 Dart FFI 接口暴露 `start`/`register`/`refresh_link`。

4. **方案 D（不推荐）：手写跨平台 C++ 代理**
   - 需在 5 个平台编排 `libcurl + OpenSSL/BoringSSL`、根证书和异步网络框架，维护与崩溃排查成本显著高于 Rust 且无额外收益。

### 6.2 拿到 N1 日志后的直接决策路径
- **情况 1：日志显示 `loopLagMax` 飙高，或 `Prefetch stats` 显示 `ttfb/redir` 高、`perConn` 被多线压低**
  → 先上 **方案 A（独立 Isolate + 夸克式动态 1~5 线大块/二分劈半调度 + 302 缓存）**。
- **情况 2：日志显示关闭多线时仅因 `downWait%` 高或 N1 CPU 跑代理已经吃力，而单线直连本身很稳**
  → 优先做 **方案 B（单线直通原生播放器）** + **方案 A（多线后台 Isolate）**。
- **情况 3：日志显示 `hwdec=no` / `dec` 为软解 / `drops` 暴涨且 `cache` 很足**
  → 问题在 N1 对该片源格式/字幕/色彩映射的解码链路，优先排查播放设置、硬解/EXO/MPV 后端选择与字幕渲染，**无需折腾多线程网络**。
- **情况 4：日志显示 `upWait=85%+`、单线多线合起来都远低于 `vBitrate`（例如 6 MB/s 跑 70+ Mbps 原盘）且 `loopLagMax` 很低**
  → 属于真实宽带/网盘节点吞吐天花板（多线也加不上去时需适当缓冲预留或选转码流）。
