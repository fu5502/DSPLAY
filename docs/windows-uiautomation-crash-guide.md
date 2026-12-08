# Windows 端 UIAutomation 闪退复查导引

本文档记录 `ttplay.exe` 在 Windows 平台偶发闪退（`Access Violation 0xc0000005` / `0xc000041d`）的根因定位、符号化堆栈证据及未来排查/治理方案。

---

## 1. 现象与历史记录

| 发生时间 | Dump 文件 | 应用版本 | 异常模块与偏移 | 异常代码 |
| --- | --- | --- | --- | --- |
| 2026-12-07 13:42:29 | `%LOCALAPPDATA%\CrashDumps\ttplay.exe.43160.dmp` | `ttplay.exe` (Windows x64 Release) | `flutter_windows.dll` | `0xc0000005` |
| 2026-12-08 18:54:24 / 18:54:29 | `%LOCALAPPDATA%\CrashDumps\ttplay.exe.8060.dmp` | `ttplay.exe 2.26.47.207` | `flutter_windows.dll + 0x4166a` | `0xc0000005` → `0xc000041d` |

> **排除业务代码诱发**：该同类崩溃在 `2026-12-07` 接入新云盘功能之前即已存在，且出错点完全位于 `flutter_windows.dll` 引擎内部。

---

## 2. 符号化崩溃栈与寄存器证据

使用 Windows SDK `cdb.exe` 加载 Flutter `3.47.1` 官方符号文件（`flutter_windows.dll.pdb`）解析 `ttplay.exe.8060.dmp` 的现场如下：

```text
Exception: Access violation - code c0000005
rax=423400000000002d
flutter_windows!ui::AXNode::id [inlined in flutter_windows!flutter::FlutterPlatformNodeDelegate::GetParent+0x34]:
00007ffb`2d41166a 8b5048          mov     edx,dword ptr [rax+48h] ds:42340000`00000075=????????

Child-SP          Call Site
000000ac`b76fdb50 flutter_windows!flutter::FlutterPlatformNodeDelegate::GetParent+0x34 (ui::AXNode::id)
000000ac`b76fdb90 flutter_windows!ui::AXPlatformNodeWin::get_accParent+0x52
000000ac`b76fdbf0 oleacc!PropMgrClient_LookupProp+0xddc
000000ac`b76fdc90 UIAutomationCore!UiaRaiseAutomationPropertyChangedEvent+0x4cc7a
...
000000ac`b76ff6b0 user32!PostMessageW+0x5bb
000000ac`b76ff850 user32!GetMessageW+0x22
000000ac`b76ff8b0 ttplay!wWinMain+0x2db
```

- 寄存器 `rax` 已出现明显脏值/悬空指针（`0x423400000000002d`），读取 `[rax+48h]` 直接越界崩溃。
- `0xc000041d` 表示在 Windows 用户回调调度（`KiUserCallbackDispatcher` / `WM_GETOBJECT` / UIAutomation 事件回调）期间发生了未处理的结构化异常，进程被系统直接终止。

---

## 3. 根因分析与常见触发场景

1. **根本原因**：Flutter Windows 引擎（`3.47.1`）在维护 Chromium `ui::AXNode` / `FlutterPlatformNodeDelegate` 无障碍树时，存在与 Windows UIAutomation / MSAA 查询之间的 **Use-After-Free（释放后使用）竞态**。
2. **触发条件**：
   - 系统中有第三方程序或系统组件主动挂载了 Windows UIAutomation 监听器（常见于第三方输入法候选窗、截图/取色/剪贴板工具、微信/QQ、远程控制或自动化测试软件）；
   - 同时应用恰好正在执行**局部节点快速增删或整页重建**（例如点击操作后弹出 `SnackBar`、关闭弹窗、卡片状态切换引发 `Semantics` 树更新）；
   - `UIAutomationCore` / `oleacc` 回调触发 `AXPlatformNodeWin::get_accParent`，读取到刚刚被 Flutter 引擎销毁的父 `AXNode` 指针，立即闪退。

---

## 4. 未来复查与定位 SOP

如后续再次遇到 Windows 端无预警闪退，可按以下 3 步快速确认是否为本问题：

### 4.1 检查 Windows 应用程序事件日志

```powershell
Get-WinEvent -FilterHashtable @{LogName='Application'; Level=2; StartTime=(Get-Date).AddHours(-2)} |
  Where-Object { $_.Message -match 'ttplay' } |
  Select-Object -First 5 TimeCreated, Id, Message | Format-List
```

### 4.2 定位 Dump 文件并本地符号化

本地崩溃转储位于 `%LOCALAPPDATA%\CrashDumps\ttplay.exe.*.dmp`。使用已配套 PDB 的 `cdb.exe` 直接还原堆栈（无需远程下载符号，约数秒完成）：

```powershell
& 'C:\Program Files (x86)\Windows Kits\10\Debuggers\x64\cdb.exe' `
  -z "$env:LOCALAPPDATA\CrashDumps\<文件名>.dmp" `
  -y "C:\flutter\flutter-3.47.1\bin\cache\artifacts\engine\windows-x64-release;E:\Code\plezy\build\windows\x64\runner\Release" `
  -c ".ecxr; k 30; q"
```

### 4.3 问题指纹判定

若栈顶命中以下任一符号组合，即可确认为同一 Flutter Windows 无障碍树引擎 Bug：
- `flutter::FlutterPlatformNodeDelegate::GetParent`
- `ui::AXPlatformNodeWin::get_accParent` / `ui::AXNode::id`
- 调用链来自 `oleacc` / `UIAutomationCore`

若栈顶落在 `mpv-2.dll`、`ttplay_stream.dll` 或 Dart FFI 调用处，则不属于本问题，需按对应原生插件/解码链路另行排查。

---

## 5. 后续可选缓解与根治方案

1. **方案 A（长期推荐）：升级 Flutter 引擎版本**
   - 关注上游 Flutter Windows embedder 关于 `FlutterPlatformNodeDelegate::GetParent` / `AXPlatformNodeWin` UAF 的修复提交，待项目满足 Dart/Freezed 升级前提后统一升级 SDK。
2. **方案 B（应用层兜底屏蔽，需评估兼容性）**
   - 在 `windows/runner/flutter_window.cpp` 的 `MessageHandler` 中处理 `WM_GETOBJECT`：当 `SystemParametersInfoW(SPI_GETSCREENREADER, ...)` 返回 `FALSE`（未开启系统读屏器）时直接拦截或返回 `0`，避免在非读屏场景暴露 UIAutomation 无障碍树。
   - **副作用提醒**：拦截 `WM_GETOBJECT` 可能导致依赖 UIA 读取窗口文本/焦点位置的部分输入法或辅助软件失效，启用前需实测中文输入法候选框跟随与窗口焦点行为。
