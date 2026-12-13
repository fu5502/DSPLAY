import { useEffect, useState } from 'react'
import {
  ChevronDown,
  ChevronRight,
  Download,
  ExternalLink,
  Laptop,
  Monitor,
  Smartphone,
  Tablet,
  Terminal,
} from 'lucide-react'
import {
  BUILD_WORKFLOW_URL,
  DOWNLOAD_LINKS,
  RELEASES_URL,
  SOURCE_BUILD_URL,
} from '../data/content'
import type { LinuxArch, ModalId, PlatformId } from '../types'
import { handleSpotlightMove } from '../utils/pointerSpotlight'
import { Reveal } from './Reveal'

interface DownloadSectionProps {
  version: string
  selectedPlatform: PlatformId
  detectedPlatform: PlatformId
  onSelectPlatform: (platform: PlatformId) => void
  onOpenModal: (modal: ModalId) => void
}

const PLATFORM_TABS: { id: PlatformId; label: string }[] = [
  { id: 'windows', label: 'Windows' },
  { id: 'macos', label: 'macOS' },
  { id: 'android', label: 'Android / TV' },
  { id: 'ios', label: 'iOS / iPadOS' },
  { id: 'linux', label: 'Linux' },
]

export function DownloadSection({
  version,
  selectedPlatform,
  detectedPlatform,
  onSelectPlatform,
  onOpenModal,
}: DownloadSectionProps) {
  const [linuxArch, setLinuxArch] = useState<LinuxArch>('x64')
  const [showMoreFormats, setShowMoreFormats] = useState(false)

  useEffect(() => {
    setShowMoreFormats(false)
  }, [selectedPlatform])

  const renderPlatformIcon = (id: PlatformId) => {
    switch (id) {
      case 'windows':
        return <Monitor className="h-3.5 w-3.5" />
      case 'macos':
        return <Laptop className="h-3.5 w-3.5" />
      case 'android':
        return <Smartphone className="h-3.5 w-3.5" />
      case 'ios':
        return <Tablet className="h-3.5 w-3.5" />
      default:
        return <Terminal className="h-3.5 w-3.5" />
    }
  }

  const getActiveConfig = () => {
    switch (selectedPlatform) {
      case 'windows':
        return {
          primaryLabel: '下载 Windows 安装程序 (.exe)',
          primaryUrl: DOWNLOAD_LINKS.windowsInstaller,
          requirement: 'Windows 10 / 11 · 支持应用内自动更新',
          secondaryLinks: [
            { label: '便携版 x64 (.7z)', href: DOWNLOAD_LINKS.windowsPortableX64, external: false },
            { label: '便携版 ARM64 (.7z)', href: DOWNLOAD_LINKS.windowsPortableArm64, external: false },
            { label: 'appcast.xml', href: DOWNLOAD_LINKS.windowsAppcast, external: true },
          ],
          guideAction: null,
        }
      case 'macos':
        return {
          primaryLabel: '下载 macOS 通用版 (.dmg)',
          primaryUrl: DOWNLOAD_LINKS.macosDmg,
          requirement: 'macOS · Apple Silicon 与 Intel 通用',
          secondaryLinks: [],
          guideAction: null,
        }
      case 'android':
        return {
          primaryLabel: '下载 Android APK (arm64-v8a)',
          primaryUrl: DOWNLOAD_LINKS.androidArm64,
          requirement: '手机、平板与 Android TV 通用',
          secondaryLinks: [
            { label: 'armeabi-v7a (32位)', href: DOWNLOAD_LINKS.androidArmv7, external: false },
            { label: 'x86_64', href: DOWNLOAD_LINKS.androidX86_64, external: false },
          ],
          guideAction: { label: 'TV 安装教程', modal: 'tv' as ModalId },
        }
      case 'ios':
        return {
          primaryLabel: '下载未签名 IPA (.ipa)',
          primaryUrl: DOWNLOAD_LINKS.iosIpa,
          requirement: 'iOS 15.5+ · 需个人自签或企业证书重签',
          secondaryLinks: [],
          guideAction: { label: '查看自签与企业重签指南', modal: 'ios' as ModalId },
        }
      case 'linux': {
        const pkgs = DOWNLOAD_LINKS.linux[linuxArch]
        return {
          primaryLabel: `下载 Linux AppImage (${linuxArch === 'x64' ? 'x64' : 'ARM64'})`,
          primaryUrl: pkgs.appImage,
          requirement: 'Linux · AppImage / Flatpak 视频渲染需 Wayland 会话',
          secondaryLinks: [
            { label: '.flatpak', href: pkgs.flatpak, external: false },
            { label: '.deb', href: pkgs.deb, external: false },
            { label: '.rpm', href: pkgs.rpm, external: false },
            { label: '.pkg.tar.zst', href: pkgs.pkgTarZst, external: false },
            { label: '.tar.gz', href: pkgs.tarGz, external: false },
            { label: '源码构建', href: SOURCE_BUILD_URL, external: true },
          ],
          guideAction: null,
        }
      }
    }
  }

  const config = getActiveConfig()
  const hasSecondary = config.secondaryLinks.length > 0

  return (
    <section
      id="download"
      className="section-divider relative scroll-mt-24 py-20 sm:py-28"
    >
      {/* Warm cinema ambient halo */}
      <div
        aria-hidden="true"
        className="animate-ambient-breath pointer-events-none absolute left-1/2 top-16 -z-10 h-[380px] w-[720px] rounded-full bg-[#ff8c1a]/[0.09] blur-[135px]"
      />

      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Centered Header */}
        <Reveal className="mx-auto max-w-3xl text-center">
          <div className="section-eyebrow">
            <Download className="icon-glow h-3.5 w-3.5 text-[#ff9f1c]" />
            <span>04 · GET DSPLAY</span>
          </div>
          <h2 className="mt-3 text-balance text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
            获取 <span className="text-gradient-brand">DSPlay 客户端</span>
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
            当前稳定版本{' '}
            <strong className="font-semibold tabular-nums text-amber-300">
              {version}
            </strong>
            {' '}· 直链自 GitHub Releases，纯净开源。
          </p>
        </Reveal>

        {/* Single Unified Download Console */}
        <Reveal delay={90}>
          <div
            onMouseMove={handleSpotlightMove}
            className="glass-console spotlight-surface mx-auto mt-10 max-w-3xl rounded-3xl p-6 sm:p-10"
          >
            {/* OS Segmented Tab Bar */}
            <div className="relative z-10 flex justify-center">
              <div
                role="tablist"
                aria-label="选择操作系统平台"
                className="inline-flex flex-wrap justify-center gap-1.5 rounded-2xl border border-white/[0.08] bg-[#07090e]/85 p-1.5"
              >
                {PLATFORM_TABS.map((tab) => {
                  const isSelected = selectedPlatform === tab.id
                  const isDetected = detectedPlatform === tab.id
                  return (
                    <button
                      key={tab.id}
                      type="button"
                      role="tab"
                      aria-selected={isSelected}
                      data-testid={`download-tab-${tab.id}`}
                      onClick={() => onSelectPlatform(tab.id)}
                      className={`inline-flex cursor-pointer items-center gap-1.5 rounded-xl px-3.5 py-2 text-xs font-semibold transition sm:text-[13px] ${
                        isSelected
                          ? 'tab-pill-active'
                          : 'text-zinc-300 hover:bg-white/[0.06] hover:text-white'
                      }`}
                    >
                      {renderPlatformIcon(tab.id)}
                      <span>{tab.label}</span>
                      {isDetected && (
                        <span
                          className={`rounded px-1.5 py-0.5 text-[10px] font-bold ${
                            isSelected
                              ? 'bg-black/20 text-black/85'
                              : 'bg-[#ff9f1c]/15 text-amber-300'
                          }`}
                        >
                          本机
                        </span>
                      )}
                    </button>
                  )
                })}
              </div>
            </div>

            {/* Single-Platform Focused Panel */}
            <div
              key={selectedPlatform}
              role="tabpanel"
              className="animate-panel-enter relative z-10 mt-8 flex flex-col items-center text-center"
            >
              {/* Linux Architecture Switch */}
              {selectedPlatform === 'linux' && (
                <div
                  role="group"
                  aria-label="Linux 架构"
                  className="mb-5 inline-flex gap-1 rounded-full border border-white/[0.08] bg-white/[0.04] p-1"
                >
                  {(['x64', 'arm64'] as LinuxArch[]).map((arch) => (
                    <button
                      key={arch}
                      type="button"
                      onClick={() => setLinuxArch(arch)}
                      className={`cursor-pointer rounded-full px-4 py-1 text-xs font-semibold transition ${
                        linuxArch === arch
                          ? 'border border-[#ff9f1c]/40 bg-[#ff9f1c]/20 text-amber-200'
                          : 'border border-transparent text-zinc-400 hover:text-zinc-200'
                      }`}
                    >
                      {arch === 'x64' ? 'x64' : 'ARM64'}
                    </button>
                  ))}
                </div>
              )}

              {/* Primary Download CTA */}
              <a
                href={config.primaryUrl}
                className="btn-primary inline-flex items-center justify-center gap-2.5 rounded-xl px-7 py-3.5 text-sm font-bold sm:text-base"
              >
                <Download className="h-4.5 w-4.5" />
                <span>{config.primaryLabel}</span>
              </a>

              {/* Short System Requirement */}
              <p className="mt-3.5 text-xs text-zinc-400 sm:text-sm">
                {config.requirement}
              </p>

              {/* Secondary Formats Toggle & Inline Modal Guide */}
              {(hasSecondary || config.guideAction) && (
                <div className="mt-5 flex flex-wrap items-center justify-center gap-4 text-xs">
                  {hasSecondary && (
                    <button
                      type="button"
                      aria-expanded={showMoreFormats}
                      onClick={() => setShowMoreFormats((prev) => !prev)}
                      className="inline-flex cursor-pointer items-center gap-1 font-medium text-zinc-400 transition-colors hover:text-white"
                    >
                      <span>更多架构与格式</span>
                      <ChevronDown
                        className={`h-3.5 w-3.5 transition-transform duration-200 ${
                          showMoreFormats ? 'rotate-180 text-[#ff9f1c]' : ''
                        }`}
                      />
                    </button>
                  )}

                  {config.guideAction && (
                    <button
                      type="button"
                      onClick={() => onOpenModal(config.guideAction.modal)}
                      className="inline-flex cursor-pointer items-center gap-0.5 font-semibold text-amber-300 transition-colors hover:text-amber-200"
                    >
                      <span>{config.guideAction.label}</span>
                      <ChevronRight className="h-3.5 w-3.5" />
                    </button>
                  )}
                </div>
              )}

              {/* Smooth Collapsible Secondary Format Pills */}
              {hasSecondary && (
                <div
                  aria-hidden={!showMoreFormats}
                  className={`disclosure-grid w-full ${
                    showMoreFormats ? 'is-open mt-4' : 'mt-0'
                  }`}
                >
                  <div>
                    <div className="flex flex-wrap justify-center gap-2 py-0.5">
                      {config.secondaryLinks.map((link) => (
                        <a
                          key={link.label}
                          href={link.href}
                          tabIndex={showMoreFormats ? undefined : -1}
                          {...(link.external
                            ? { target: '_blank', rel: 'noopener noreferrer' }
                            : {})}
                          className="btn-secondary inline-flex items-center gap-1.5 rounded-xl px-3.5 py-2 text-xs font-semibold"
                        >
                          <span>{link.label}</span>
                          {link.external ? (
                            <ExternalLink className="h-3 w-3 text-[#ff9f1c]" />
                          ) : (
                            <Download className="h-3 w-3 text-[#ff9f1c]" />
                          )}
                        </a>
                      ))}
                    </div>
                  </div>
                </div>
              )}
            </div>

            {/* Console Footer Links */}
            <div className="relative z-10 mt-8 flex flex-wrap items-center justify-center gap-x-6 gap-y-2 border-t border-white/[0.07] pt-5 text-xs text-zinc-500">
              <a
                href={RELEASES_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 transition-colors hover:text-amber-300"
              >
                <span>全部历史 Release</span>
                <ExternalLink className="h-3 w-3" />
              </a>
              <a
                href={SOURCE_BUILD_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 transition-colors hover:text-amber-300"
              >
                <span>源码构建文档</span>
                <ExternalLink className="h-3 w-3" />
              </a>
              <a
                href={BUILD_WORKFLOW_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="inline-flex items-center gap-1 transition-colors hover:text-amber-300"
              >
                <span>Actions 构建状态</span>
                <ExternalLink className="h-3 w-3" />
              </a>
            </div>
          </div>
        </Reveal>
      </div>
    </section>
  )
}
