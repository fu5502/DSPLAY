import { useState } from 'react'
import {
  ChevronDown,
  ChevronUp,
  Code2,
  Download,
  ExternalLink,
  Info,
  Monitor,
  ShieldAlert,
  Smartphone,
  Sparkles,
  Terminal,
  Tv,
} from 'lucide-react'
import {
  BUILD_WORKFLOW_URL,
  DOWNLOAD_LINKS,
  RELEASES_URL,
  SOURCE_BUILD_URL,
} from '../data/content'
import type { ModalId, PlatformId } from '../types'

interface DownloadSectionProps {
  version: string
  detectedPlatform: PlatformId
  detectedOsLabel: string
  highlightPulse: boolean
  onOpenModal: (modal: ModalId) => void
}

export function DownloadSection({
  version,
  detectedPlatform,
  detectedOsLabel,
  highlightPulse,
  onOpenModal,
}: DownloadSectionProps) {
  const [iosGuideExpanded, setIosGuideExpanded] = useState(false)
  const [linuxGuideExpanded, setLinuxGuideExpanded] = useState(false)

  const cardClass = (id: PlatformId) => {
    const isRecommended = detectedPlatform === id
    return `relative flex flex-col justify-between rounded-3xl p-6 sm:p-7 transition ${
      isRecommended
        ? `border border-[#ff9f1c]/55 bg-gradient-to-b from-[#ff9f1c]/[0.11] via-[#0e1118]/95 to-[#090b10] shadow-[0_24px_64px_-28px_rgba(255,140,24,0.35)] ${
            highlightPulse ? 'highlight-pulse' : ''
          }`
        : 'glass-card glass-card-hover'
    }`
  }

  return (
    <section
      id="download"
      className="relative scroll-mt-24 border-t border-white/[0.06] py-20 sm:py-28"
    >
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Header */}
        <div className="flex flex-col justify-between gap-4 lg:flex-row lg:items-end">
          <div className="max-w-3xl">
            <div className="section-eyebrow">
              <Download className="h-3.5 w-3.5" />
              <span>05 · GET DSPLAY</span>
            </div>
            <h2 className="mt-3 text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
              全平台客户端下载
            </h2>
            <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
              当前稳定版本{' '}
              <strong className="font-semibold text-amber-300">{version}</strong>
              ，所有预编译安装包直链指向 GitHub Official Releases，已自动为您识别当前设备环境：
              <span className="ml-1 inline-flex items-center rounded-md border border-[#ff9f1c]/35 bg-[#ff9f1c]/10 px-2 py-0.5 text-xs font-semibold text-amber-200">
                {detectedOsLabel}
              </span>
            </p>
          </div>

          <a
            href={RELEASES_URL}
            target="_blank"
            rel="noopener noreferrer"
            className="btn-secondary inline-flex shrink-0 items-center gap-2 self-start rounded-xl px-4 py-2.5 text-xs font-semibold sm:text-sm"
          >
            <span>查看全部历史 Release</span>
            <ExternalLink className="h-4 w-4" />
          </a>
        </div>

        {/* 4 Platform Cards */}
        <div className="mt-10 grid gap-6 lg:grid-cols-2">
          {/* 1. Windows */}
          <article
            id="download-windows"
            data-recommended={detectedPlatform === 'windows'}
            className={cardClass('windows')}
          >
            <div>
              <div className="flex items-start justify-between gap-3">
                <div className="flex items-center gap-3.5">
                  <div className="flex h-12 w-12 items-center justify-center rounded-2xl border border-[#ff9f1c]/30 bg-[#ff9f1c]/12 text-[#ff9f1c]">
                    <Monitor className="h-6 w-6" />
                  </div>
                  <div>
                    <h3 className="text-lg font-extrabold text-white">Windows</h3>
                    <p className="text-xs text-zinc-400">
                      Windows 10 / 11 · 安装版与免安装便携版
                    </p>
                  </div>
                </div>
                {detectedPlatform === 'windows' && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-[#ff9f1c] px-2.5 py-1 text-[11px] font-bold text-[#08090c]">
                    <Sparkles className="h-3 w-3" />
                    当前设备推荐
                  </span>
                )}
              </div>

              <div className="mt-6 space-y-2.5">
                <a
                  href={DOWNLOAD_LINKS.windowsInstaller}
                  className="btn-primary flex w-full items-center justify-between rounded-xl px-4 py-3 text-sm font-bold"
                >
                  <span className="flex items-center gap-2">
                    <Download className="h-4 w-4" />
                    <span>Windows 安装程序（.exe · 推荐）</span>
                  </span>
                  <span className="rounded bg-black/20 px-2 py-0.5 text-[11px]">
                    Latest
                  </span>
                </a>

                <div className="grid gap-2.5 sm:grid-cols-2">
                  <a
                    href={DOWNLOAD_LINKS.windowsPortableX64}
                    className="btn-secondary flex items-center justify-between rounded-xl px-3.5 py-2.5 text-xs font-semibold"
                  >
                    <span>便携版 x64 (.7z)</span>
                    <Download className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  </a>
                  <a
                    href={DOWNLOAD_LINKS.windowsPortableArm64}
                    className="btn-secondary flex items-center justify-between rounded-xl px-3.5 py-2.5 text-xs font-semibold"
                  >
                    <span>便携版 arm64 (.7z)</span>
                    <Download className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  </a>
                </div>
              </div>
            </div>

            <div className="mt-5 flex flex-wrap items-center justify-between gap-2 border-t border-white/[0.08] pt-4 text-xs text-zinc-400">
              <span className="inline-flex items-center gap-1.5">
                <Info className="h-3.5 w-3.5 text-[#ff9f1c]" />
                <span>
                  支持{' '}
                  <a
                    href={DOWNLOAD_LINKS.windowsAppcast}
                    target="_blank"
                    rel="noopener noreferrer"
                    className="font-mono text-amber-300 underline decoration-amber-400/40 underline-offset-2 hover:text-amber-200"
                  >
                    appcast.xml
                  </a>{' '}
                  应用内自动更新
                </span>
              </span>
              <span className="text-zinc-500">内置 mpv + dsplay_stream</span>
            </div>
          </article>

          {/* 2. Android / Android TV */}
          <article
            id="download-android"
            data-recommended={detectedPlatform === 'android'}
            className={cardClass('android')}
          >
            <div>
              <div className="flex items-start justify-between gap-3">
                <div className="flex items-center gap-3.5">
                  <div className="flex h-12 w-12 items-center justify-center rounded-2xl border border-[#ff9f1c]/30 bg-[#ff9f1c]/12 text-[#ff9f1c]">
                    <Smartphone className="h-6 w-6" />
                  </div>
                  <div>
                    <h3 className="text-lg font-extrabold text-white">
                      Android / Android TV
                    </h3>
                    <p className="text-xs text-zinc-400">
                      手机、平板与电视盒子通用分架构 APK
                    </p>
                  </div>
                </div>
                {detectedPlatform === 'android' && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-[#ff9f1c] px-2.5 py-1 text-[11px] font-bold text-[#08090c]">
                    <Sparkles className="h-3 w-3" />
                    当前设备推荐
                  </span>
                )}
              </div>

              <div className="mt-6 space-y-2.5">
                <a
                  href={DOWNLOAD_LINKS.androidArm64}
                  className="btn-primary flex w-full items-center justify-between rounded-xl px-4 py-3 text-sm font-bold"
                >
                  <span className="flex items-center gap-2">
                    <Download className="h-4 w-4" />
                    <span>Android arm64-v8a APK（绝大多数设备推荐）</span>
                  </span>
                  <span className="rounded bg-black/20 px-2 py-0.5 text-[11px]">
                    64-bit
                  </span>
                </a>

                <div className="grid gap-2.5 sm:grid-cols-2">
                  <a
                    href={DOWNLOAD_LINKS.androidArmv7}
                    className="btn-secondary flex items-center justify-between rounded-xl px-3.5 py-2.5 text-xs font-semibold"
                  >
                    <span>armeabi-v7a（旧 32 位盒子）</span>
                    <Download className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  </a>
                  <a
                    href={DOWNLOAD_LINKS.androidX86_64}
                    className="btn-secondary flex items-center justify-between rounded-xl px-3.5 py-2.5 text-xs font-semibold"
                  >
                    <span>x86_64（模拟器 / x86）</span>
                    <Download className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  </a>
                </div>
              </div>
            </div>

            <div className="mt-5 flex flex-wrap items-center justify-between gap-2 border-t border-white/[0.08] pt-4 text-xs text-zinc-400">
              <span>支持 ExoPlayer / mpv 双内核切换</span>
              <button
                type="button"
                onClick={() => onOpenModal('tv')}
                className="inline-flex cursor-pointer items-center gap-1 font-semibold text-amber-300 transition hover:text-amber-200"
              >
                <Tv className="h-3.5 w-3.5" />
                <span>查看 TV 安装教程</span>
              </button>
            </div>
          </article>

          {/* 3. iOS / iPadOS */}
          <article
            id="download-ios"
            data-recommended={detectedPlatform === 'ios'}
            className={cardClass('ios')}
          >
            <div>
              <div className="flex items-start justify-between gap-3">
                <div className="flex items-center gap-3.5">
                  <div className="flex h-12 w-12 items-center justify-center rounded-2xl border border-white/15 bg-white/[0.05] text-zinc-100">
                    <ShieldAlert className="h-6 w-6 text-[#ff9f1c]" />
                  </div>
                  <div>
                    <div className="flex flex-wrap items-center gap-2">
                      <h3 className="text-lg font-extrabold text-white">
                        iOS / iPadOS
                      </h3>
                      <span className="rounded-full border border-amber-400/35 bg-amber-400/10 px-2.5 py-0.5 text-[11px] font-semibold text-amber-300">
                        未签名 IPA（GitHub Actions 构建）
                      </span>
                    </div>
                    <p className="mt-0.5 text-xs text-zinc-400">
                      不通过 App Store 分发 · 需个人 Apple ID 自签或企业证书重签
                    </p>
                  </div>
                </div>
                {detectedPlatform === 'ios' && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-[#ff9f1c] px-2.5 py-1 text-[11px] font-bold text-[#08090c]">
                    <Sparkles className="h-3 w-3" />
                    当前设备
                  </span>
                )}
              </div>

              <div className="mt-5 flex flex-wrap gap-2.5">
                <a
                  href={BUILD_WORKFLOW_URL}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="btn-secondary inline-flex flex-1 items-center justify-center gap-2 rounded-xl px-4 py-3 text-sm font-semibold"
                >
                  <ExternalLink className="h-4 w-4 text-[#ff9f1c]" />
                  <span>前往 GitHub Actions 获取未签名 IPA</span>
                </a>
                <button
                  type="button"
                  onClick={() => onOpenModal('ios')}
                  className="inline-flex cursor-pointer items-center justify-center gap-1.5 rounded-xl border border-[#ff9f1c]/35 bg-[#ff9f1c]/12 px-4 py-3 text-xs font-semibold text-amber-200 transition hover:bg-[#ff9f1c]/20"
                >
                  <span>完整重签弹窗指南</span>
                </button>
              </div>

              {/* Inline Expandable iOS Resign Checklist */}
              <div className="mt-4 rounded-2xl border border-white/[0.08] bg-[#07090f]/80">
                <button
                  type="button"
                  onClick={() => setIosGuideExpanded((prev) => !prev)}
                  aria-expanded={iosGuideExpanded}
                  className="flex w-full cursor-pointer items-center justify-between px-4 py-3 text-left text-xs font-semibold text-zinc-200 transition hover:text-white"
                >
                  <span>自签与企业证书重签关键参数（点击展开）</span>
                  {iosGuideExpanded ? (
                    <ChevronUp className="h-4 w-4 text-[#ff9f1c]" />
                  ) : (
                    <ChevronDown className="h-4 w-4 text-zinc-400" />
                  )}
                </button>
                {iosGuideExpanded && (
                  <div className="space-y-2 border-t border-white/[0.07] px-4 py-3 text-xs leading-relaxed text-zinc-300">
                    <div>
                      <strong className="text-white">Bundle ID：</strong>
                      <code className="rounded bg-white/10 px-1.5 py-0.5 font-mono text-amber-300">
                        io.github.fu5502.dsplay
                      </code>
                    </div>
                    <div>
                      <strong className="text-white">最低系统版本：</strong>
                      iOS 15.5+（iPhone / iPad 通用）
                    </div>
                    <div>
                      <strong className="text-amber-300">嵌套签名必读：</strong>
                      IPA 内含全部 <strong className="text-white">30 个嵌套 framework</strong>
                      （Libmpv、ffmpeg 全套、Flutter、Sentry 等），重签时必须连同全部 30 个嵌套 framework 一并重签。
                    </div>
                    <p className="text-zinc-400">
                      支持 Sideloadly / AltStore / SideStore 个人 Apple ID 7 天自签，或使用自备 .p12 + .mobileprovision 企业证书重签；每次升级请保持 Bundle ID 一致以保留本地数据。
                    </p>
                  </div>
                )}
              </div>
            </div>

            <div className="mt-5 flex flex-wrap items-center justify-between gap-2 border-t border-white/[0.08] pt-4 text-xs text-zinc-400">
              <span>Bundle ID: io.github.fu5502.dsplay · iOS 15.5+</span>
              <span className="text-amber-300/90">含 30 个嵌套 framework</span>
            </div>
          </article>

          {/* 4. macOS / Linux */}
          <article
            id="download-desktop-source"
            data-recommended={detectedPlatform === 'desktop-source'}
            className={cardClass('desktop-source')}
          >
            <div>
              <div className="flex items-start justify-between gap-3">
                <div className="flex items-center gap-3.5">
                  <div className="flex h-12 w-12 items-center justify-center rounded-2xl border border-white/15 bg-white/[0.05] text-zinc-100">
                    <Terminal className="h-6 w-6 text-[#ff9f1c]" />
                  </div>
                  <div>
                    <div className="flex flex-wrap items-center gap-2">
                      <h3 className="text-lg font-extrabold text-white">
                        macOS / Linux
                      </h3>
                      <span className="rounded-full border border-white/15 bg-white/[0.06] px-2.5 py-0.5 text-[11px] font-semibold text-zinc-200">
                        当前通过源码构建
                      </span>
                    </div>
                    <p className="mt-0.5 text-xs text-zinc-400">
                      当前 Release 暂不附带预编译包 · 源码侧完整保留构建与打包脚本
                    </p>
                  </div>
                </div>
                {detectedPlatform === 'desktop-source' && (
                  <span className="inline-flex items-center gap-1 rounded-full bg-[#ff9f1c] px-2.5 py-1 text-[11px] font-bold text-[#08090c]">
                    <Sparkles className="h-3 w-3" />
                    当前设备
                  </span>
                )}
              </div>

              <div className="mt-5 flex flex-wrap gap-2.5">
                <a
                  href={SOURCE_BUILD_URL}
                  target="_blank"
                  rel="noopener noreferrer"
                  className="btn-secondary inline-flex flex-1 items-center justify-center gap-2 rounded-xl px-4 py-3 text-sm font-semibold"
                >
                  <Code2 className="h-4 w-4 text-[#ff9f1c]" />
                  <span>查看源码构建文档（#building-from-source）</span>
                </a>
              </div>

              {/* Expandable Flatpak / AppImage Build Guide */}
              <div className="mt-4 rounded-2xl border border-white/[0.08] bg-[#07090f]/80">
                <button
                  type="button"
                  onClick={() => setLinuxGuideExpanded((prev) => !prev)}
                  aria-expanded={linuxGuideExpanded}
                  className="flex w-full cursor-pointer items-center justify-between px-4 py-3 text-left text-xs font-semibold text-zinc-200 transition hover:text-white"
                >
                  <span>Linux Flatpak / AppImage 构建与运行指引（点击展开）</span>
                  {linuxGuideExpanded ? (
                    <ChevronUp className="h-4 w-4 text-[#ff9f1c]" />
                  ) : (
                    <ChevronDown className="h-4 w-4 text-zinc-400" />
                  )}
                </button>
                {linuxGuideExpanded && (
                  <div className="space-y-3 border-t border-white/[0.07] px-4 py-3 text-xs leading-relaxed text-zinc-300">
                    <div>
                      <div className="font-semibold text-amber-300">Flatpak 本地打包与运行</div>
                      <pre className="mt-1.5 overflow-x-auto rounded-xl border border-white/10 bg-black/60 p-3 font-mono text-[11px] text-zinc-200">
{`python3 linux/packaging/build-flatpak.py --bundle build/linux/x64/release/bundle --arch x64 --output "$PWD"
flatpak install --user ./dsplay-linux-x64.flatpak
flatpak run io.github.fu5502.dsplay`}
                      </pre>
                    </div>
                    <div>
                      <div className="font-semibold text-amber-300">AppImage 赋予权限直接运行</div>
                      <pre className="mt-1.5 overflow-x-auto rounded-xl border border-white/10 bg-black/60 p-3 font-mono text-[11px] text-zinc-200">
{`chmod +x dsplay-linux-x64.AppImage
./dsplay-linux-x64.AppImage`}
                      </pre>
                      <p className="mt-1.5 text-[11px] text-zinc-400">
                        注：Linux 视频渲染平面依赖 Wayland 会话；无 FUSE 环境可追加{' '}
                        <code className="text-zinc-200">--appimage-extract-and-run</code>。
                      </p>
                    </div>
                  </div>
                )}
              </div>
            </div>

            <div className="mt-5 flex flex-wrap items-center justify-between gap-2 border-t border-white/[0.08] pt-4 text-xs text-zinc-400">
              <span>支持 Flutter 3.47+ & Rust 工具链本地编译</span>
              <a
                href={BUILD_WORKFLOW_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="font-semibold text-amber-300 hover:text-amber-200"
              >
                参考 build.yml 依赖配置 →
              </a>
            </div>
          </article>
        </div>
      </div>
    </section>
  )
}
