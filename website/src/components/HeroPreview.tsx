import { useEffect, useState } from 'react'
import { BookOpen, Download, Layers, Maximize2, Sparkles } from 'lucide-react'
import { PREVIEW_TABS } from '../data/content'
import type { OSDetectionResult } from '../hooks/useDetectOS'
import type { LightboxItem, ModalId, PlatformId } from '../types'

interface HeroPreviewProps {
  version: string
  detectedOS: OSDetectionResult
  onJumpDownload: (platform?: PlatformId) => void
  onOpenModal: (modal: ModalId) => void
  onOpenLightbox: (items: LightboxItem[], startIndex: number) => void
}

export function HeroPreview({
  version,
  detectedOS,
  onJumpDownload,
  onOpenModal,
  onOpenLightbox,
}: HeroPreviewProps) {
  const [activeIndex, setActiveIndex] = useState(0)
  const [loadedImages, setLoadedImages] = useState<Record<string, boolean>>({})
  const currentTab = PREVIEW_TABS[activeIndex]
  const isCurrentLoaded = Boolean(loadedImages[currentTab.image])

  useEffect(() => {
    let active = true
    for (const tab of PREVIEW_TABS) {
      const img = new window.Image()
      img.onload = () => {
        if (!active) return
        setLoadedImages((prev) => (prev[tab.image] ? prev : { ...prev, [tab.image]: true }))
      }
      img.src = tab.image
    }
    return () => {
      active = false
    }
  }, [])

  const lightboxItems: LightboxItem[] = PREVIEW_TABS.map((tab) => ({
    src: tab.image,
    alt: `${tab.label} — ${tab.title}`,
    title: tab.title,
    subtitle: tab.caption,
  }))

  return (
    <section
      id="top"
      className="relative overflow-hidden pb-20 pt-24 sm:pb-28 sm:pt-32"
    >
      {/* Breathing warm cinema ambient glow */}
      <div
        aria-hidden="true"
        className="animate-ambient-breath pointer-events-none absolute left-1/2 top-14 -z-10 h-[440px] w-[820px] rounded-full bg-[#ff8c1a]/[0.12] blur-[135px]"
      />

      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Hero Copy */}
        <div className="mx-auto max-w-4xl text-center">
          <div className="hero-enter mb-6 inline-flex flex-wrap items-center justify-center gap-2 rounded-full border border-[#ff9f1c]/25 bg-[#ff9f1c]/[0.08] px-4 py-1.5 text-xs font-medium text-amber-200">
            <Sparkles className="h-3.5 w-3.5 text-[#ff9f1c]" />
            <span className="tabular-nums">DSPlay {version} · GPL-3.0 开源发布</span>
            <span className="hidden text-amber-200/40 sm:inline">|</span>
            <span className="hidden text-zinc-300 sm:inline">
              新增飞牛 ISO HLS 转码与 SMB 局域网发现
            </span>
          </div>

          <h1 className="hero-enter hero-delay-1 text-balance text-3xl font-extrabold tracking-tight text-white sm:text-5xl lg:text-[3.6rem] lg:leading-[1.12]">
            全平台智能媒体库
            <br />
            与<span className="text-gradient-brand">全能影音播放器</span>
          </h1>

          <p className="hero-enter hero-delay-2 mx-auto mt-5 max-w-3xl text-pretty text-base leading-relaxed text-zinc-300 sm:text-lg">
            聚合{' '}
            <strong className="font-semibold text-white">
              Plex、Jellyfin、Emby、飞牛影视（FnMOV）
            </strong>
            、六大网盘与{' '}
            <strong className="font-semibold text-white">SMB / NAS</strong>
            。内置 Rust 并发流引擎与 mpv / ExoPlayer 双核，全端呈现 4K HDR 杜比视界与蓝光原盘影院体验。
          </p>

          {/* 3 Balanced Action Buttons */}
          <div className="hero-enter hero-delay-3 mt-8 flex flex-col items-stretch justify-center gap-3 sm:flex-row sm:flex-wrap sm:items-center">
            {detectedOS.directDownloadUrl ? (
              <a
                href={detectedOS.directDownloadUrl}
                className="btn-primary btn-primary-glint inline-flex items-center justify-center gap-2.5 rounded-xl px-6 py-3.5 text-sm font-bold sm:text-base"
              >
                <Download className="h-4.5 w-4.5" />
                <span>立即下载客户端</span>
                <span className="rounded-md bg-black/20 px-2 py-0.5 text-xs font-semibold text-black/90">
                  {detectedOS.label}
                </span>
              </a>
            ) : (
              <button
                type="button"
                onClick={() => onJumpDownload(detectedOS.platform)}
                className="btn-primary btn-primary-glint inline-flex cursor-pointer items-center justify-center gap-2.5 rounded-xl px-6 py-3.5 text-sm font-bold sm:text-base"
              >
                <Download className="h-4.5 w-4.5" />
                <span>立即下载客户端</span>
                <span className="rounded-md bg-black/20 px-2 py-0.5 text-xs font-semibold text-black/90">
                  {detectedOS.label}
                </span>
              </button>
            )}

            <button
              type="button"
              onClick={() => onJumpDownload(detectedOS.platform)}
              className="btn-secondary inline-flex cursor-pointer items-center justify-center gap-2 rounded-xl px-5 py-3.5 text-sm font-semibold sm:text-base"
            >
              <Layers className="h-4.5 w-4.5 text-zinc-300" />
              <span>查看全部平台</span>
            </button>

            <button
              type="button"
              onClick={() => onOpenModal('fnmov')}
              className="btn-amber-ghost inline-flex cursor-pointer items-center justify-center gap-2 rounded-xl px-5 py-3.5 text-sm font-semibold sm:text-base"
            >
              <BookOpen className="h-4.5 w-4.5 text-[#ff9f1c]" />
              <span>飞牛影视接入指南</span>
            </button>
          </div>
        </div>

        {/* Interactive Frameless Product Stage (#preview) */}
        <div id="preview" className="mt-14 scroll-mt-24 sm:mt-16">
          {/* 4 Preview Tabs Above the Stage */}
          <div
            role="tablist"
            aria-label="界面功能预览切换"
            className="hero-enter hero-delay-4 mx-auto mb-6 flex max-w-4xl flex-wrap items-center justify-center gap-2"
          >
            {PREVIEW_TABS.map((tab, idx) => {
              const isActive = idx === activeIndex
              return (
                <button
                  key={tab.id}
                  type="button"
                  role="tab"
                  aria-selected={isActive}
                  aria-controls={`preview-panel-${tab.id}`}
                  data-testid={`preview-tab-${tab.id}`}
                  onClick={() => setActiveIndex(idx)}
                  className={`cursor-pointer rounded-full px-4 py-2 text-xs font-semibold transition sm:text-sm ${
                    isActive
                      ? 'tab-pill-active'
                      : 'border border-white/10 bg-white/[0.04] text-zinc-300 hover:border-[#ff9f1c]/35 hover:bg-white/[0.08] hover:text-white'
                  }`}
                >
                  {tab.label}
                </button>
              )
            })}
          </div>

          {/* Frameless Cinema Stage */}
          <div className="hero-enter hero-delay-5 mx-auto max-w-6xl overflow-hidden rounded-2xl border border-white/[0.11] bg-[#0a0c12] shadow-[0_40px_100px_-32px_rgba(0,0,0,0.95),0_0_85px_-36px_rgba(255,140,24,0.22)]">
            <div
              id={`preview-panel-${currentTab.id}`}
              role="tabpanel"
              className="relative aspect-[16/9] w-full overflow-hidden bg-[#06070a]"
            >
              {!isCurrentLoaded && (
                <div aria-hidden="true" className="skeleton-shimmer absolute inset-0" />
              )}
              <button
                type="button"
                onClick={() => onOpenLightbox(lightboxItems, activeIndex)}
                data-testid="preview-image-trigger"
                className="group relative block h-full w-full cursor-zoom-in focus:outline-none"
                aria-label={`点击放大查看 ${currentTab.label}`}
              >
                <img
                  key={currentTab.image}
                  src={currentTab.image}
                  alt={`${currentTab.label} — ${currentTab.title}`}
                  onLoad={() =>
                    setLoadedImages((prev) =>
                      prev[currentTab.image] ? prev : { ...prev, [currentTab.image]: true },
                    )
                  }
                  className={`animate-panel-enter h-full w-full transition-all duration-500 group-hover:scale-[1.015] ${
                    isCurrentLoaded ? 'opacity-100' : 'opacity-0'
                  } ${
                    currentTab.fit === 'contain'
                      ? 'bg-[#06070a] object-contain p-2 sm:p-4'
                      : 'object-cover'
                  }`}
                />
                <div className="pointer-events-none absolute inset-x-0 bottom-0 h-24 bg-gradient-to-t from-[#06070a]/75 via-transparent to-transparent" />
                <span className="pointer-events-none absolute bottom-3 right-3 inline-flex items-center gap-1.5 rounded-full border border-white/15 bg-black/70 px-3 py-1.5 text-xs font-medium text-zinc-100 backdrop-blur-md transition group-hover:border-[#ff9f1c]/50 group-hover:bg-black/85 sm:bottom-4 sm:right-4">
                  <Maximize2 className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  <span>点击查看大图</span>
                </span>
              </button>
            </div>
          </div>

          {/* Single-line centered caption */}
          <p
            key={currentTab.id}
            className="animate-fade-in mx-auto mt-4 max-w-2xl text-center text-xs leading-relaxed text-zinc-400 sm:text-sm"
          >
            {currentTab.caption}
          </p>
        </div>
      </div>
    </section>
  )
}
