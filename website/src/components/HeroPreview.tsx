import { useState } from 'react'
import { ChevronRight, Download, Maximize2 } from 'lucide-react'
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
  const currentTab = PREVIEW_TABS[activeIndex]

  const lightboxItems: LightboxItem[] = PREVIEW_TABS.map((tab) => ({
    src: tab.image,
    alt: `${tab.label} — ${tab.title}`,
    title: tab.title,
    subtitle: tab.caption,
  }))

  return (
    <section
      id="top"
      className="relative overflow-hidden pb-24 pt-28 sm:pb-32 sm:pt-36"
    >
      {/* Subtle single cinema backlight */}
      <div
        aria-hidden="true"
        className="hero-ambient pointer-events-none absolute inset-x-0 top-0 -z-10 h-[560px]"
      />

      <div className="mx-auto max-w-6xl px-4 sm:px-6 lg:px-8">
        {/* Hero Copy */}
        <div className="mx-auto max-w-3xl text-center">
          <div
            data-testid="version-badge"
            className="inline-flex items-center gap-2 rounded-full border border-white/[0.1] bg-white/[0.04] px-3.5 py-1 text-xs font-medium text-zinc-300"
          >
            <span className="h-1.5 w-1.5 rounded-full bg-[#ff9f1c]" />
            <span className="tabular-nums">DSplay {version} · GPL-3.0 开源</span>
          </div>

          <h1 className="mt-6 text-balance text-4xl font-semibold leading-[1.08] tracking-[-0.035em] text-[#f5f5f7] sm:text-6xl lg:text-[4.25rem]">
            一座影院，汇聚你的全部片库。
          </h1>

          <p className="mx-auto mt-5 max-w-2xl text-pretty text-base leading-relaxed text-[#a1a1aa] sm:text-lg">
            聚合 Plex、Jellyfin、Emby、飞牛影视、六大网盘与本地 NAS，原生 4K HDR 杜比视界直放，全端一致体验。
          </p>

          {/* Primary Action Row */}
          <div className="mt-8 flex flex-col items-center justify-center gap-3 sm:flex-row">
            {detectedOS.directDownloadUrl ? (
              <a
                href={detectedOS.directDownloadUrl}
                className="btn-primary inline-flex w-full items-center justify-center gap-2 rounded-full px-6 py-3 text-sm font-semibold sm:w-auto"
              >
                <Download className="h-4 w-4" />
                <span>{detectedOS.primaryCtaLabel}</span>
              </a>
            ) : (
              <button
                type="button"
                onClick={() => onJumpDownload(detectedOS.platform)}
                className="btn-primary inline-flex w-full cursor-pointer items-center justify-center gap-2 rounded-full px-6 py-3 text-sm font-semibold sm:w-auto"
              >
                <Download className="h-4 w-4" />
                <span>{detectedOS.primaryCtaLabel}</span>
              </button>
            )}

            <button
              type="button"
              onClick={() => onJumpDownload(detectedOS.platform)}
              className="btn-secondary inline-flex w-full cursor-pointer items-center justify-center gap-1.5 rounded-full px-6 py-3 text-sm font-medium sm:w-auto"
            >
              <span>查看全部平台</span>
            </button>
          </div>

          <div className="mt-4">
            <button
              type="button"
              onClick={() => onOpenModal('fnmov')}
              className="inline-flex cursor-pointer items-center gap-1 text-xs font-medium text-zinc-400 transition-colors hover:text-[#ff9f1c]"
            >
              <span>飞牛影视接入指南</span>
              <ChevronRight className="h-3.5 w-3.5" />
            </button>
          </div>
        </div>

        {/* Frameless Product Stage */}
        <div id="preview" className="mt-14 scroll-mt-24 sm:mt-16">
          <div className="mx-auto max-w-6xl overflow-hidden rounded-2xl bg-[#07080a] ring-1 ring-white/[0.09] shadow-[0_40px_120px_-30px_rgba(0,0,0,0.95)] sm:rounded-[28px]">
            <div
              id={`preview-panel-${currentTab.id}`}
              role="tabpanel"
              className="aspect-[16/9] w-full overflow-hidden bg-black"
            >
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
                  className={`animate-fade-in h-full w-full transition-transform duration-500 group-hover:scale-[1.01] ${
                    currentTab.fit === 'contain'
                      ? 'bg-black object-contain p-2 sm:p-4'
                      : 'object-cover'
                  }`}
                />
                <span className="pointer-events-none absolute bottom-3 right-3 inline-flex items-center gap-1.5 rounded-full bg-black/70 px-3 py-1.5 text-[11px] font-medium text-zinc-200 ring-1 ring-white/15 backdrop-blur-md transition-opacity sm:opacity-0 sm:group-hover:opacity-100">
                  <Maximize2 className="h-3 w-3 text-[#ff9f1c]" />
                  <span>查看大图</span>
                </span>
              </button>
            </div>
          </div>

          {/* Segmented Switcher & Single-Line Caption */}
          <div className="mt-6 flex flex-col items-center">
            <div
              role="tablist"
              aria-label="界面预览切换"
              className="inline-flex flex-wrap justify-center gap-1 rounded-full bg-white/[0.05] p-1 ring-1 ring-white/[0.08]"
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
                    className={`cursor-pointer rounded-full px-4 py-1.5 text-xs font-medium transition sm:text-[13px] ${
                      isActive
                        ? 'bg-[#f5f5f7] text-[#050507]'
                        : 'text-zinc-400 hover:text-white'
                    }`}
                  >
                    {tab.label}
                  </button>
                )
              })}
            </div>

            <p className="mt-3.5 max-w-2xl text-center text-xs leading-relaxed text-zinc-400 sm:text-sm">
              {currentTab.caption}
            </p>
          </div>
        </div>
      </div>
    </section>
  )
}
