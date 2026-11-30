# 夸克网盘 PC 客户端 视频播放并发模型 · 逆向分析

> 结论先行：**多线并发缓冲（多连接、多字节区间并行下载），不是单线播放。**  
> 连接数由内置的 `dl::DLAutoMultiConnectionStrategy` 自动计算，**默认取值 1~5**，按吞吐与缓冲水位动态增减，并按会员类型/服务端能力回落。

- 分析对象：`QuarkCloudDrive 7.5.4.830`（Windows）
- 分析时间：2026-11-27
- 分析方式：PE 解析 + 线性反汇编 + 字符串交叉引用 + 运行时配置核对（静态为主，未抓包）

---

## 1. 结论摘要

| 问题 | 结论 |
|---|---|
| 单线还是多线 | **多线并发**。同一个媒体文件被切成多个字节区间，由多个 `DLTask` 并行拉取 |
| 谁决定开几条 | `dl::DLAutoMultiConnectionStrategy::determineConnectionCount` |
| 连接数范围 | 下限 `1`，上限 `max_cc`（默认 **5**），实际值 `clamp(估算值, 1, 5)` |
| 是否固定 | 不固定。测速充足会回落到 1 条；服务端不支持 Range/并发时退化为单任务 |
| 是否所有人都是多线 | 不是。线上配置按 `user_type`（`SUPER_VIP|Z_VIP`）限定，非会员走单线 |
| HLS 路径 | 另有一套 `dl::M3U8DLScheduler`，按 TS 分片并发 + 批间隔控制 |

---

## 2. 分析对象

| 项 | 值 |
|---|---|
| 主文件 | `C:\Users\11425\AppData\Local\Programs\QuarkCloudDrive\7.5.4.830\libu3player.dll` |
| 大小 | 12,644,400 字节（`.text` 约 9.1 MB） |
| SHA256 | `869CC291605C6AA2C4E74A4350B2640EF6113ACD829CEEDC4130C9F282DB66B2` |
| 架构 | PE32+ / x86-64，ImageBase `0x180000000`，仅 1 个导出（`getApolloSDK...`） |
| 内置版本串 | `[apollo 2.24.4.143]` |
| 原始构建路径 | `D:/jenkins/home/workspace/sonic_mission_3289613/u3player/native/engine/...` |

> 下文所有地址均为 **RVA**，实际 VA = RVA + `0x180000000`。地址仅对上述构建有效。

---

## 3. 播放链路拓扑

```
quark_cloud_drive.exe  (Electron 主进程)
  └─ utility process: dist/utility-process/player.js
       └─ resources/assets/flutter/win_flutter_module.dll   (Flutter 播放窗口)
            └─ Dart 包 quark_video_paly（通过 FFI 拿 ApolloSDK 指针）
                 ├─ libu3player.dll      ← 播放 / 下载 / 缓冲 核心
                 ├─ libapolloffmpeg.dll  ← 解码
                 ├─ libplacebo-*.dll     ← 渲染
                 └─ unet.dll             ← 网络栈（多连接/多路径）
```

判定依据：

- `player.js` 中存在 `PlayerUtility`、`ApolloPreload`、`Play` 等 ffi 导出，并把 `assets/flutter` 加到 DLL 搜索路径后加载 `libu3player.dll`；
- `win_flutter_module.dll` 内含 `quark_video_paly`、`ApolloSDKPointer`、`begin_apollo_config` 等字符串；
- `libu3player.dll` 的符号空间是 `apollo::*` / `dl::*`，并显式调用 `unet_native_*`。

即：JS 层只负责开窗口和传参，**真正的并发缓冲完全发生在 `libu3player.dll` 内部**。

---

## 4. 逆向方法

1. 解析 PE 头、节表、`.pdata`，还原 **24,867 个函数边界**（精确到 start/end）；
2. 用 capstone 线性反汇编 `.text`，共 **2,310,489 条指令**，记录所有 RIP 相对寻址目标；
3. 对 `.rdata/.data` 中 ≥6 字符的字符串建索引（15,6xx 个被引用目标），得到「字符串 → 引用点 → 所属函数」映射；
4. 用函数内的日志格式串 / 文件名串反推函数名（因为二进制保留了完整日志文案，命名几乎不用猜）；
5. 用 `std::string` 全局对象（MSVC SSO 布局）反查出配置键字面量；
6. 与 `%LOCALAPPDATA%\QuarkCloudDrive\User Data\cms_config` 里下发的实际配置对照。

---

## 5. 关键函数

| 函数 | RVA | 作用 |
|---|---|---|
| `dl::DLAutoMultiConnectionStrategy::.ctor` | `0x22830c` | 构造函数，写默认值（max=5, min=1） |
| `...::init` | `0x229df0` | 解析 `enable/scene/max_cc/bc/ssd/hd/...` |
| `...::determineConnectionCount` | `0x22928c` | **最终决定连接数** |
| `...::calculateAppropriateConnectionCount` | `0x228508` | 按吞吐估算连接数 |
| `...::calculatePrefetchedMoovConnectionCount` | `0x228868` | 未开策略时的 moov 预取分支 |
| `...::initPrefetchedMoovInfo` | `0x22a838` | mp4 预取信息 |
| `...::notifyMoovInfo` | `0x22ad78` | moov 位置通知 |
| `dl::FFmpegDownloader::initConfig` | `0x195e28` | 读取配置、创建策略对象 |
| `dl::DLManager::detectMaxSupportTaskCount` | `0x1c0294` | 实测服务端能扛几条并发 |
| `dl::DLManager::setMaxTaskCount` | `0x1e72a0` | 下发生效（`configDLStrategyMaxTaskCount:%d, source:%d`） |
| `dl::NormalDLScheduler::adjustMaxTaskCountIfNeeded` | `0x23d740` | 结果转成“最大并发任务数” |
| `dl::NormalDLScheduler::createDLTask` | `0x23e9c8` | 按 `rangeStart/rangeEnd` 建任务 |
| `dl::NormalDLScheduler::adjustTaskIfMaxTaskCountChanged` | `0x23e11c` | 任务数变化后调整 |
| `dl::M3U8DLScheduler::adjustMaxTaskCountIfNeeded` | `0x2308dc` | HLS 分片并发 |

调用链（已完整验证，非推测）：

```
FFmpegDownloader::initConfig (0x195e28)
  ├─ sub_2926e4                       取云盘标志
  ├─ sub_290e5c (rw.instance.cloud_user_type)   读会员类型
  ├─ sub_28decc                       选配置键（cloud / 通用）
  ├─ sub_18f5c8                       工厂 → new DLAutoMultiConnectionStrategy(cfg, bType)
  └─ 0x229df0                         strategy->init(cfg)

DLManager::start (0x1e8878)
  └─ NormalDLScheduler::adjustMaxTaskCountIfNeeded (0x23d740)
       ├─ 0x22db44  getter  →  strategy->determineConnectionCount()
       ├─ DLManager::setMaxTaskCount            → 生效
       └─ NormalDLScheduler::adjustTaskIfMaxTaskCountChanged
            └─ createDLTask(rangeStart, rangeEnd) × N
```

---

## 6. 对象默认值（构造函数 `0x22830c` 逐条常量）

```
[this+0x00] = 0          // enable，默认关
[this+0x04] = 6          // scene 位掩码默认 6（两条扩连接路径都开）
[this+0x08] = cfg 字符串
[this+0x28] = bType 字符串
[this+0x48] = 5          // max_cc 最大连接数  ★
[this+0x4c] = 1          // min_cc 最小连接数  ★
[this+0x50] = 1          // bc 缓冲扩连接阈值
[this+0x58] = 1          // 预取阈值
[this+0x60] = 0          // moov_after_mdat
[this+0x61] = 0          // moov_with_cache
[this+0x78] = 1          // 当前连接数基线（初始 = 单线）★
[this+0x7c] = 0          // enabled
[this+0x80] = -1
[this+0x84] = 0
[this+0x90] = [0x98] = [0xa0] = -1
[this+0xb0] = 0x80000    // 512 KB
[this+0xb8] = 1000000    // 1 s（µs）
[this+0xc0] = 0x400      // 1 KB
[this+0xc8] = 0x32000    // 200 KB
[this+0xe0] = 3000000    // 3 s（ssd）
[this+0xe8] = 60000000   // 60 s（hd）
[this+0x1d8] = [0x1dc] = [0x1e0] = -1   // 三个缓存槽：负值 = 未计算
```

---

## 7. 连接数决策（`0x22928c` 还原）

```cpp
int DLAutoMultiConnectionStrategy::determineConnectionCount() {
    int c = -1;

    // 未启用策略 + a9 标志 → 直接沿用当前值（初始为 1）
    if (!enabled_0x7c && flag_a9) return cur_cnt_0x78;

    // ── 分支 A：未启用，走 moov 预取估算
    if (!enabled_0x7c) {
        if (size_0x90 <= 0) goto L_buffer;
        if (!(flag_a8 && flag_0x60) && field_0x98 < field_0x58) goto L_buffer;
        if (cache_moov_0x1d8 >= 0) return cache_moov_0x1d8;
        c = calculatePrefetchedMoovConnectionCount();
        cache_moov_0x1d8 = c;
        return c;
    }

    // ── 分支 B：已启用
    if (cache_0x1e0 >= 0) goto L_buffer;          // 算过就复用
    if ((scene_mask_0x04 & 2) == 0) {             // scene 不含 bit1
        c = 1; cache_0x1e0 = 1;                   // 日志：afterT3 single connection
        goto L_buffer;
    }
    c = calculateAppropriateConnectionCount();    // 按吞吐量估算
    if (c < 0) goto L_buffer;
    c = clamp(c, min_cc_0x4c /*1*/, max_cc_0x48 /*5*/);
    cache_0x1e0 = c;                              // 日志：afterT3 connectionCount:%d

L_buffer:
    // “首屏缓冲”二次抬升：只在能涨的时候抬
    if ((scene_mask_0x04 & 4) && downloadSize_0x84 >= bc_0x50 && cache_0x1dc < 0) {
        c = calculateAppropriateConnectionCount();
        if (c >= 0 && c > cur_cnt_0x78) {
            c = clamp(c, min_cc, max_cc);         // 日志：buffer connectionCount:%d
            cache_0x1dc = c;
        }
    }
    if (c < 0) c = cur_cnt_0x78;
    return c;
}
```

估算函数 `calculateAppropriateConnectionCount`（`0x228508`）：

```cpp
int calculateAppropriateConnectionCount() {
    if (cur_cnt_0x78 < 1) return -1;                 // 必要前置
    bytesPerSec = getRecentThroughput();              // sub_229a0c
    perConn     = bytesPerSec / cur_cnt_0x78;        // idiv：单连接平均吞吐
    histEst     = estimateByHistory(...);            // sub_229bb8 / 229c54
    denom = max(perConn, histEst);
    if (denom <= 0) return -1;
    need  = getBytesNeeded();                         // sub_229b08
    if (need <= 0) return -1;
    count = need / denom;                             // 折算连接数
    if (count > 0 && cur_cnt_0x78 == 1) recordBaseline();
    return count;                                     // 日志：bytesPerSecond:%lld, connectionCount:%d
}
```

> 说明：`count = need / denom` 中 `need` 的具体语义（待下载量还是目标缓冲量）由 `sub_229b08` 内部经 observer 取得，未完全逐字段还原；但“由实测 bytesPerSecond 折算、再 clamp 到 [1,5]”这一点是确定的——日志与 `idiv` 序列都指向它。

---

## 8. 调度器如何落地并发（`0x23d740`）

```cpp
bool NormalDLScheduler::adjustMaxTaskCountIfNeeded(bool canForce) {
    if (!canForce) force_0xe4 = 0;
    DLManager* m = mgr_0x08;

    if (m->vtable[0x368]()) {                        // 是否交策略决定
        n = min(m->vtable[0xA8](), m->vtable[0xB0]());
        cur_0x78 = n;
        return false;
    }

    n = 0x22db44(this);                              // strategy->determineConnectionCount()
    if (n <= 0) {
        // 测速达标 → 回落单线
        cur_0x78 = 1; force_0xe4 = 1;
        return false;
    }

    n = min(m->cfgMax_0xa8, m->detectMax_0xb0);      // 配置上限 / 探测上限
    if (cur_0x78 != n) {
        cur_0x78 = n;
        m->vtable[0x28](n);                          // 通知任务数变化
        if (strategy_0x68) strategy->onChanged(n);
        0x22d7c0(this);                              // → DLManager::setMaxTaskCount
    }
    return cur_0x78 != n;
}
```

`0x22db44` 的有效逻辑仅 3 条指令：

```asm
mov  rcx, [rcx+0x68]      ; strategy
test rcx, rcx
jne  0x22928c             ; -> determineConnectionCount
or   eax, -1
ret
```

`0x22d7c0` 转调 DLManager 虚表 `[0x190]` / `[0xc0]`，最终进入 `setMaxTaskCount`，由它按剩余区间切出 N 个任务。

分片的字节级证据（`0x964a70` 日志格式串）：

```
NormalDLScheduler createDLTask rangeStart:%lld rangeEnd:%lld
```

---

## 9. 配置映射

`init` 中每个配置键对应的字段（键字面量由 `std::string` 全局对象反查得到）：

| 配置键 | 字段 | 含义 |
|---|---|---|
| `enable` | `+0x00` | 0/1 总开关 |
| `scene` | `+0x04` | 位掩码：bit1 → 吞吐量扩连接；bit2 → 缓冲扩连接 |
| `max_cc` | `+0x48` | 最大连接数（默认 5） |
| `bc` | `+0x50` | 缓冲扩连接阈值 |
| `ssd` | `+0xe0` | 时间，×1000 转 µs |
| `hd` | `+0xe8` | 时间，×1000 转 µs |
| `moov_after_mdat` | `+0x60` | mp4 预取开关 |
| `moov_with_cache` | `+0x61` | mp4 预取开关 |
| `user_type` | `+0x68` | 会员类型串（用于匹配） |

配置串格式：`enable:1,scene:6,user_type:SUPER_VIP|Z_VIP`，`init` 按 `&` → `,` → `:` 逐层切分（重复键会打 `repeat key:%s, value:%s`）。

### 云盘场景的选键逻辑

`sub_28decc` 同时读取四个键：

- `ap_auto_multi_conn_config`（通用）
- `ap_cloud_auto_multi_conn_config`（云盘）
- `rw.instance.auto_multi_conn_config`（instance 级覆盖）

再由 `sub_28f020` 用 `ap_btype_cloud`（`rw.global.btype_cloud`）与当前 bType 比对：

```
if (bType == ap_btype_cloud)  → 用 ap_cloud_auto_multi_conn_config
else                          → 用 ap_auto_multi_conn_config
```

### 本机实际下发值（`User Data\cms_config`）

```
ap_cloud_auto_multi_conn_config = enable:1,scene:6,user_type:SUPER_VIP|Z_VIP
apollo_enable                   = true
apollo_unet_enable              = 1
ap_max_buf                      = 60000          (60 s)
ap_enable_byte_buffer           = 1
ap_byte_buffer_max_size_d       = 512000         (512 KB)
ap_seek_buf                     = 1000
```

代入代码：`enable=1`、`scene=6`（两条扩连接路径全开），`max_cc` 未下发 → 取构造函数默认 **5**，因此稳态连接数落在 **1~5**。`user_type` 不匹配则返回空串、策略关闭 → 单线。

---

## 10. 退化为单线的条件（代码中均存在分支）

1. `scene` 位掩码不含 bit1 → 直接 `n = 1`，日志 `afterT3 single connection`
2. 服务端不支持 `Range` → `createDLTaskWhenNotSupportRangeRequestIfNeeded`，整文件单任务
3. 支持 Range 但不支持并发请求 → 被显式当作“不支持 Range”处理
4. `detectMaxSupportTaskCount` 探测结果不佳：以 `成功次数 - 失败次数`（下限钳到 1）估并发能力，日志 `_detectSupportMaxTaskCount:%d`
5. 测速已达标（`0x229964`：`if (speed <= threshold) cur_0x78 = 1`）
6. `max_cc` 被下发为 1，或 `user_type` 未命中

---

## 11. 与“单线播放”的对照

| 特征 | 单线播放（对照） | 本客户端 |
|---|---|---|
| 网络连接数 | 1 条 | 1~5 条（自适应） |
| 任务模型 | 一个读流顺序读 | N 个 `DLTask`，各带 `rangeStart/rangeEnd` |
| 是否支持并行区间 | 天然不支持 | 支持，且动态增减 |
| 参数来源 | 硬编码 | CMS 下发 + 构造函数默认 + 运行时测速 |
| 失败回退 | — | 不支持 Range/并发时退回单任务 |

---

## 12. 如何自行复核

### 静态

```powershell
python analyze.py <libu3player.dll> xrefs.json           # .pdata 函数表 + 字符串 xref
python dump.py <dll> xrefs.json dumpfunc 0x18022830c     # 构造函数：看 max_cc = 5
python dump.py <dll> xrefs.json dumpfunc 0x18022928c     # 决策函数：看 clamp [1,5]
python dump.py <dll> xrefs.json find 'connectionCount'   # 所有相关日志串
```

### 动态

播放视频时统计到同一 CDN 的并发 TCP 连接：

```powershell
$pids = (Get-Process quark_cloud_drive).Id
Get-NetTCPConnection -State Established |
  Where-Object { $pids -contains $_.OwiningProcess } |
  Group-Object RemoteAddress | Sort-Object Count -Descending
```

出现 3~5 条指向同一 CDN IP 的 443 连接，即与静态结论一致。

---

## 13. 局限

- 只用静态反汇编 + 本机配置，未做抓包/内核态观测；实际连接数随网络动态变化，无法给出固定值。
- `calculateAppropriateConnectionCount` 中 `need` 的来源函数（observer 取值）未逐字段还原，公式语义按日志与调用关系推断。
- 地址与偏移仅对 `libu3player.dll` `869CC291…66B2` 这一构建有效，升级后需重新定位。
- 会员类型匹配的具体字符串比较逻辑（`user_type:SUPER_VIP|Z_VIP` 的分隔与逐项匹配）只确认了“匹配失败则策略不启用”，未逐条还原。

---

## 附录 A：关键日志格式串（可作为定位锚点）

```
DLAutoMultiConnectionStrategy.cpp
  %s - enabled:%d, configEnabled:%d, bType:%s, userType:%s, scene:%d, maxConnectionCount:%d
  %s - bytesPerSecond:%lld, connectionCount:%d
  %s - afterT3 connectionCount:%d
  %s - afterT3 single connection
  %s - buffer connectionCount:%d
  %s - connectionCount:1, reason:max_connection_count, maxConnectionCount:%d
  %s - connectionCount:%d, reason:moov_segment_count, afterMdat
  %s - connectionCount:%d, reason:history_speed_sufficient
NormalDLScheduler.cpp
  %s - NormalDLScheduler createDLTask rangeStart:%lld rangeEnd:%lld
M3U8DLScheduler.cpp
  %s - mCurrentDLStrategyMaxTaskCount:%d
DLManager.cpp
  %s - configDLStrategyMaxTaskCount:%d, source:%d
  %s - _detectSupportMaxTaskCount:%d
```

## 附录 B：地址速查

| RVA | 说明 |
|---|---|
| `0x22830c` | strategy 构造函数（max=5） |
| `0x22928c` | determineConnectionCount |
| `0x229df0` | init（配置解析） |
| `0x228508` | calculateAppropriateConnectionCount |
| `0x228868` | calculatePrefetchedMoovConnectionCount |
| `0x22aca8` | 连接数变更回调 |
| `0x22db44` | 调度器取连接数的 getter |
| `0x23d740` | NormalDLScheduler::adjustMaxTaskCountIfNeeded |
| `0x23e11c` | adjustTaskIfMaxTaskCountChanged |
| `0x23e9c8` | createDLTask（rangeStart/rangeEnd） |
| `0x2308dc` | M3U8DLScheduler::adjustMaxTaskCountIfNeeded |
| `0x195e28` | FFmpegDownloader::initConfig |
| `0x1c0294` | DLManager::detectMaxSupportTaskCount |
| `0x1e72a0` | DLManager::setMaxTaskCount |
