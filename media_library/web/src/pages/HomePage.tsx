import React, { useState } from 'react';
import { Link } from 'react-router-dom';
import './HomePage.css';

type InfoDocKey = 'tv' | 'import' | 'player' | 'terms' | 'privacy' | 'contact';

const INFO_DOCS: Record<InfoDocKey, { title: string; content: string }> = {
  tv: {
    title: 'TV 版安装教程',
    content:
      '1. Android TV / 智能电视：下载 APK 安装包拷贝至 U 盘，插入电视后通过文件管理器安装，或在应用商店搜索安装。\n2. Apple TV（tvOS）：在 App Store 搜索 DSPLAY 直接获取安装。\n3. 打开客户端即可使用，在设置顶部登录 DSPLAY 账号后即可同步媒体库与观看记录。',
  },
  import: {
    title: '影片导入管理',
    content:
      '1. 打开客户端设置，在「存储挂载」中添加本地文件夹、夸克网盘、WebDAV 或 SMB。\n2. 在挂载页启动扫描。客户端使用官方元数据接口识别影片，并将结果写入本机片库。登录账号后可跨设备同步。\n3. Emby 和 Jellyfin 在「服务器连接」中添加，直播订阅在「IPTV 直播源」中配置。',
  },
  player: {
    title: '播放器相关问题',
    content:
      '• 播放卡顿或黑屏：建议在设置中开启硬件解码（Hardware Decoding），并确认网络直连或代理通道畅通。\n• 字幕乱码或无法加载：支持 ASS / SRT / PGS 内封与外挂字幕，可在播放界面底部“字幕”面板切换编码或调整样式。\n• 多端续播：同一账号下各终端会自动同步播放进度。',
  },
  terms: {
    title: '用户协议（示例占位）',
    content:
      '欢迎使用木易云智提供的 DSPLAY 智能媒体库与播放器服务。\n\n本软件仅作为个人私有媒体库管理与本地/网络视频播放工具使用，不提供任何影视资源内容。请确保您所挂载或播放的媒体文件符合当地法律法规及版权要求。（正式条款后续补充更新）',
  },
  privacy: {
    title: '隐私政策（示例占位）',
    content:
      '木易云智高度重视您的个人隐私与数据安全。\n\n您的媒体库索引、网盘授权凭证及播放记录均存储于您所连接的媒体服务器中，不会向无关第三方出售或共享您的个人信息。（正式隐私条款后续补充更新）',
  },
  contact: {
    title: '联系与商务合作',
    content:
      '运营主体：木易云智\n官方网站：https://www.io.github.fu5502\n产品主页：https://github.com/fu5502/DSPLAY\n联系邮箱：support@io.github.fu5502（临时占位邮箱，后续可随时修改）\n开源仓库：https://github.com/fu5502/DSPLAY',
  },
};

export const HomePage: React.FC = () => {
  const [activeDoc, setActiveDoc] = useState<InfoDocKey | null>(null);

  return (
    <div className="dsplay-home">
      <header className="hp-header">
        <div className="hp-container hp-nav">
          <a className="hp-brand" href="#top">
            <img src="/landing/dsplay.png" alt="DSPLAY Logo" />
            <span>DSPLAY</span>
          </a>
          <nav className="hp-nav-links">
            <a href="#sources">片源支持</a>
            <a href="#features">核心特性</a>
            <a href="#screenshots">界面预览</a>
            <a href="#download">客户端下载</a>
          </nav>
          <div className="hp-nav-actions">
            <a
              className="hp-nav-gh"
              href="https://github.com/fu5502/DSPLAY"
              target="_blank"
              rel="noopener noreferrer"
            >
              <svg viewBox="0 0 16 16" aria-hidden="true">
                <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27s1.36.09 2 .27c1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8Z" />
              </svg>
              <span>GitHub 开源</span>
            </a>
            <Link className="hp-nav-login" to="/login">
              登录控制台
            </Link>
            <a className="hp-nav-cta" href="#download">
              立即下载
            </a>
          </div>
        </div>
      </header>

      <main id="top">
        <section className="hp-hero hp-container">
          <span className="hp-pill">全平台原生性能 · 极简私人影院</span>
          <h1>智能媒体库 &amp; 全能播放器</h1>
          <p className="hp-subtitle">
            DSPLAY 将散落在 Plex、Jellyfin、Emby、网盘与 NAS 中的影视资源一站式聚合，
            自动整理成高颜值海报墙，提供 4K HDR 杜比视界流畅直放与多端同步观影体验。
          </p>
          <div className="hp-hero-actions">
            <a className="hp-btn hp-btn-primary" href="#download">
              立即获取客户端
            </a>
            <Link className="hp-btn hp-btn-ghost" to="/login">
              媒体库登录
            </Link>
            <a className="hp-btn hp-btn-ghost" href="#screenshots">
              浏览真实界面
            </a>
          </div>
          <div className="hp-platforms-bar">
            <span>Windows</span>
            <span>macOS</span>
            <span>Linux</span>
            <span>iOS</span>
            <span>Android</span>
            <span>Android TV</span>
            <span>Apple TV</span>
          </div>
          <div className="hp-hero-showcase">
            <img src="/landing/hero_desktop.webp" alt="DSPLAY 桌面端影院级界面效果图" />
          </div>
        </section>

        <section id="sources" className="hp-sources-section hp-container">
          <div className="hp-sources-title">广泛兼容主流媒体服务器、网盘与局域网协议</div>
          <div className="hp-sources-grid">
            <div className="hp-source-chip">
              Plex<small>原生媒体库直连</small>
            </div>
            <div className="hp-source-chip">
              Jellyfin<small>开源媒体服务</small>
            </div>
            <div className="hp-source-chip">
              Emby<small>多服务器聚合</small>
            </div>
            <div className="hp-source-chip">
              夸克网盘<small>扫码挂载直放</small>
            </div>
            <div className="hp-source-chip">
              WebDAV<small>网络存储</small>
            </div>
            <div className="hp-source-chip">
              SMB / NAS<small>极空间 / 群晖等</small>
            </div>
            <div className="hp-source-chip">
              本地媒体<small>文件夹直读播放</small>
            </div>
          </div>
        </section>

        <section id="features" className="hp-feature-section hp-container">
          <div className="hp-feature-row">
            <div className="hp-feature-text">
              <span className="hp-feature-tag">智能海报墙</span>
              <h2>告别杂乱文件夹，秒变私人影视库</h2>
              <p>
                延续极简单色胶囊导航与高密度海报网格布局，在 Recommended、Browse、Collections 与 Playlists 间流畅切换。
              </p>
              <ul className="hp-feature-list">
                <li>智能匹配影视海报、TMDB/豆瓣评分、演职员表与分季集数角标</li>
                <li>支持跨服务器统一搜索电影、剧集、合集与演员作品</li>
                <li>内置“继续观看”与“下一集”，多库同源片源自动聚合</li>
              </ul>
            </div>
            <div className="hp-feature-media">
              <img src="/landing/feature_library.webp" alt="DSPLAY 智能海报墙布局效果图" />
            </div>
          </div>

          <div className="hp-feature-row reverse">
            <div className="hp-feature-text">
              <span className="hp-feature-tag">全能播放内核</span>
              <h2>4K HDR 杜比视界，原生流畅直出</h2>
              <p>
                内置高性能 MPV 播放内核，无需转码即可直接硬解高码率原盘视频，带来沉浸式客厅大屏与桌面观影体验。
              </p>
              <ul className="hp-feature-list">
                <li>支持 4K、HDR10、Dolby Vision 与多声道无损音轨直通</li>
                <li>支持 ASS / SRT / PGS 内封与外挂字幕样式精细调节</li>
                <li>支持片头片尾智能跳过、倍速播放与多端观影进度同步</li>
              </ul>
            </div>
            <div className="hp-feature-media">
              <img src="/landing/feature_player.webp" alt="DSPLAY 多端 4K HDR 播放效果图" />
            </div>
          </div>

          <div id="screenshots" className="hp-feature-row">
            <div className="hp-feature-text">
              <span className="hp-feature-tag">移动端与全屏适配</span>
              <h2>手机、平板与 TV，体验始终如一</h2>
              <p>
                基于 Flutter 打造的跨平台原生界面，针对触控、键盘鼠标与电视遥控器分别优化交互，并支持离线缓存随时观看。
              </p>
              <ul className="hp-feature-list">
                <li>Discover 发现首页：轮播推荐与单手快速续播</li>
                <li>Libraries 海报墙：支持筛选、排序与字母快速索引</li>
                <li>详情页视图：清晰展示清晰度徽章、剧情简介与分季剧集</li>
              </ul>
            </div>
            <div className="hp-feature-media">
              <img src="/landing/readme-showcase.webp" alt="DSPLAY 移动端真实界面截图" />
            </div>
          </div>
        </section>

        <section id="download" className="hp-download-section hp-container">
          <div className="hp-section-head">
            <h2>全平台客户端下载</h2>
            <p>纯净无广告，选择适合你设备的版本即可开始使用</p>
          </div>
          <div className="hp-dl-grid">
            <div className="hp-dl-card">
              <div>
                <h3>iOS / Apple TV</h3>
                <p>支持 iPhone、iPad 与 tvOS，适配杜比视界与空间音频</p>
              </div>
              <div className="hp-dl-links">
                <a
                  className="hp-dl-btn"
                  href="https://apps.apple.com/app/apple-store/id6754315964"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  App Store 下载
                </a>
              </div>
            </div>
            <div className="hp-dl-card">
              <div>
                <h3>Android / Android TV</h3>
                <p>适配手机、平板及主流智能电视与盒子遥控器操作</p>
              </div>
              <div className="hp-dl-links">
                <a
                  className="hp-dl-btn"
                  href="https://play.google.com/store/apps/details?id=com.edde746.plezy"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  Google Play
                </a>
                <a
                  className="hp-dl-btn"
                  href="https://www.amazon.com/gp/product/B0GK65CVS1"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  Amazon Store
                </a>
              </div>
            </div>
            <div className="hp-dl-card">
              <div>
                <h3>Windows / macOS</h3>
                <p>支持 Apple Silicon 与 x64，原生硬解 4K 高码率视频</p>
              </div>
              <div className="hp-dl-links">
                <a
                  className="hp-dl-btn"
                  href="https://get.microsoft.com/installer/download/9n5r1s1t68h7"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  Microsoft Store
                </a>
                <a
                  className="hp-dl-btn"
                  href="https://github.com/edde746/plezy/releases/latest/download/plezy-macos.dmg"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  macOS DMG
                </a>
              </div>
            </div>
            <div className="hp-dl-card">
              <div>
                <h3>Linux 桌面端</h3>
                <p>提供 AppImage、Flatpak、Deb、RPM 等多种发行版安装包</p>
              </div>
              <div className="hp-dl-links">
                <a
                  className="hp-dl-btn"
                  href="https://github.com/edde746/plezy/releases/latest/download/plezy-linux-x64.AppImage"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  AppImage
                </a>
                <a
                  className="hp-dl-btn"
                  href="https://github.com/edde746/plezy/releases/latest/download/plezy-linux-x64.deb"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  .deb
                </a>
                <a
                  className="hp-dl-btn"
                  href="https://github.com/edde746/plezy/releases/latest/download/plezy-linux-x64.flatpak"
                  target="_blank"
                  rel="noopener noreferrer"
                >
                  Flatpak
                </a>
              </div>
            </div>
          </div>
        </section>
      </main>

      <footer className="hp-footer">
        <div className="hp-container">
          <div className="hp-footer-top">
            <div className="hp-footer-brand">
              <a className="hp-footer-logo" href="#top">
                <img src="/landing/dsplay.png" alt="DSPLAY Logo" />
                <span>DSPLAY</span>
              </a>
              <div className="hp-footer-socials">
                <a
                  className="hp-social-icon"
                  href="https://github.com/fu5502/DSPLAY"
                  target="_blank"
                  rel="noopener noreferrer"
                  title="GitHub"
                >
                  <svg viewBox="0 0 16 16" aria-hidden="true">
                    <path d="M8 0C3.58 0 0 3.58 0 8c0 3.54 2.29 6.53 5.47 7.59.4.07.55-.17.55-.38 0-.19-.01-.82-.01-1.49-2.01.37-2.53-.49-2.69-.94-.09-.23-.48-.94-.82-1.13-.28-.15-.68-.52-.01-.53.63-.01 1.08.58 1.23.82.72 1.21 1.87.87 2.33.66.07-.52.28-.87.51-1.07-1.78-.2-3.64-.89-3.64-3.95 0-.87.31-1.59.82-2.15-.08-.2-.36-1.02.08-2.12 0 0 .67-.21 2.2.82.64-.18 1.32-.27 2-.27s1.36.09 2 .27c1.53-1.04 2.2-.82 2.2-.82.44 1.1.16 1.92.08 2.12.51.56.82 1.27.82 2.15 0 3.07-1.87 3.75-3.65 3.95.29.25.54.73.54 1.48 0 1.07-.01 1.93-.01 2.2 0 .21.15.46.55.38A8.01 8.01 0 0 0 16 8c0-4.42-3.58-8-8-8Z" />
                  </svg>
                </a>
                <a
                  className="hp-social-icon"
                  href="https://www.io.github.fu5502"
                  target="_blank"
                  rel="noopener noreferrer"
                  title="木易云智官网"
                >
                  <svg viewBox="0 0 24 24" aria-hidden="true">
                    <path d="M12 2a10 10 0 1 0 10 10A10 10 0 0 0 12 2Zm6.93 9h-3.17a15.3 15.3 0 0 0-1.1-5A8.03 8.03 0 0 1 18.93 11ZM12 4.07c.83 1.2 1.5 3.12 1.76 6.93h-3.52C10.5 7.19 11.17 5.27 12 4.07ZM9.34 6a15.3 15.3 0 0 0-1.1 5H5.07A8.03 8.03 0 0 1 9.34 6ZM5.07 13h3.17a15.3 15.3 0 0 0 1.1 5A8.03 8.03 0 0 1 5.07 13ZM12 19.93c-.83-1.2-1.5-3.12-1.76-6.93h3.52c-.26 3.81-.93 5.73-1.76 6.93ZM14.66 18a15.3 15.3 0 0 0 1.1-5h3.17a8.03 8.03 0 0 1-4.27 5Z" />
                  </svg>
                </a>
              </div>
              <div className="hp-footer-email">邮箱：support@io.github.fu5502</div>
            </div>

            <div className="hp-footer-col">
              <h4>产品</h4>
              <ul>
                <li><a href="#download">下载</a></li>
                <li><a href="https://github.com/edde746/plezy/releases/latest/download/plezy-macos.dmg" target="_blank" rel="noopener noreferrer">Mac版</a></li>
                <li><a href="https://get.microsoft.com/installer/download/9n5r1s1t68h7" target="_blank" rel="noopener noreferrer">Windows版</a></li>
                <li><Link to="/login">媒体库控制台</Link></li>
              </ul>
            </div>

            <div className="hp-footer-col">
              <h4>帮助</h4>
              <ul>
                <li><button type="button" onClick={() => setActiveDoc('tv')}>TV 版安装教程</button></li>
                <li><button type="button" onClick={() => setActiveDoc('import')}>影片导入管理</button></li>
                <li><button type="button" onClick={() => setActiveDoc('player')}>播放器相关问题</button></li>
              </ul>
            </div>

            <div className="hp-footer-col">
              <h4>公司</h4>
              <ul>
                <li><button type="button" onClick={() => setActiveDoc('terms')}>用户协议</button></li>
                <li><button type="button" onClick={() => setActiveDoc('privacy')}>隐私政策</button></li>
                <li><a href="https://www.io.github.fu5502" target="_blank" rel="noopener noreferrer">关于木易云智</a></li>
              </ul>
            </div>
          </div>

          <div className="hp-footer-bottom">
            <a className="hp-corp-badge" href="https://www.io.github.fu5502" target="_blank" rel="noopener noreferrer">
              <span>木易云智</span>
              <span className="hp-corp-divider" />
              <span className="hp-corp-sub">DSPLAY</span>
            </a>

            <div className="hp-footer-legal">
              <div className="hp-footer-legal-links">
                <a href="https://www.io.github.fu5502" target="_blank" rel="noopener noreferrer">公司简介</a>
                <span>-</span>
                <button type="button" onClick={() => setActiveDoc('contact')}>客户服务</button>
                <span>-</span>
                <button type="button" onClick={() => setActiveDoc('terms')}>用户协议</button>
                <span>-</span>
                <button type="button" onClick={() => setActiveDoc('privacy')}>隐私政策</button>
                <span>-</span>
                <button type="button" onClick={() => setActiveDoc('contact')}>联系我们</button>
                <span>-</span>
                <button type="button" onClick={() => setActiveDoc('contact')}>商务合作</button>
                <span>-</span>
                <a href="https://github.com/fu5502/DSPLAY" target="_blank" rel="noopener noreferrer">GitHub 开源</a>
              </div>
              <div>
                木易云智版权所有 © 2026{' '}
                <a href="https://beian.miit.gov.cn/" target="_blank" rel="noopener noreferrer" style={{ marginLeft: 10 }}>
                  鄂ICP备2026071187号-1
                </a>
              </div>
            </div>
          </div>
        </div>
      </footer>

      {activeDoc && (
        <div className="hp-modal-backdrop" onClick={() => setActiveDoc(null)}>
          <div className="hp-modal" onClick={(e) => e.stopPropagation()}>
            <div className="hp-modal-head">
              <h3>{INFO_DOCS[activeDoc].title}</h3>
              <button
                type="button"
                className="hp-modal-close"
                aria-label="关闭"
                onClick={() => setActiveDoc(null)}
              >
                ×
              </button>
            </div>
            <div className="hp-modal-body">{INFO_DOCS[activeDoc].content}</div>
          </div>
        </div>
      )}
    </div>
  );
};
