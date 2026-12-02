# Windows 测试构建

用户要求打包或编译 PC Release 用于测试时，直接编译 Windows x64 Release，完成后提供 `build/windows/x64/runner/Release/ttplay.exe` 的可点击链接。仅在用户明确要求分发包时另建便携目录、ZIP 或安装包。

# 服务端部署（media_library）

- **唯一线上服务器**：`123.57.195.60`（凭据 `E:\SSH\123.57.195.60.txt`，SSH 端口 `22`，直连无需代理）；旧服务器 `47.76.108.192` 已废弃不再使用。
- **服务配置**：systemd 服务名 `media-library`，二进制 `/opt/media-library/media-library`，前端静态目录 `/opt/media-library/web/dist`，数据目录 `/opt/media-library/library_data`，HTTP 监听端口 `20001`。
- **一键部署**：`python media_library/deploy.py`。
