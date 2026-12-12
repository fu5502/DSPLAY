import { useState } from 'react'
import {
  BookOpen,
  CheckCircle2,
  Download,
  Github,
  Maximize2,
  Sparkles,
} from 'lucide-react'
import { HERO_METRICS, PREVIEW_TABS, REPO_URL } from '../data/content'
import type { LightboxItem, ModalId } from '../types'

interface HeroPreviewProps {
  version: string
  detectedOsLabel: string
  onJumpDownload: () => void
  onOpenModal: (modal: ModalId) => void
  onOpenLightbox: (items: LightboxItem[], startIndex: number) => void
}

export function HeroPreview({
  version,
  detectedOsLabel,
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
    subtitle: tab.description,
    badge: tab.badge,
  }))

  return (
    <section
      id="top"
      className="relative overflow-hidden pb-20 pt-24 sm:pb-28 sm:pt-32"
    >
      {/* Subtle cinema lighting accents */}
      <div
        aria-hidden="true"
        className="pointer-events-none absolute left-1/2 top-16 -z-10 h-[420px] w-[780px] -translate-x-1/2 rounded-full bg-[#ff8c1a]/[0.09] blur-[130px]"
      />

      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Hero Copy */}
        <div className="mx-auto max-w-4xl text-center">
          <div className="mb-6 inline-flex flex-wrap items-center justify-center gap-2 rounded-full border border-[#ff9f1c]/25 bg-[#ff9f1c]/[0.08] px-4 py-1.5 text-xs font-medium text-amber-200">
            <Sparkles className="h-3.5 w-3.5 text-[#ff9f1c]" />
            <span>DSplay {version} · GPL-3.0 开源发布</span>
            <span className="hidden text-amber-200/40 sm:inline">|</span>
            <span className="hidden text-zinc-300 sm:inline">
              新增飞牛 ISO 服务端 HLS 转码与 SMB 局域网发现
            </span>
          </div>

          <h1 className="text-balance text-3xl font-extrabold tracking-tight text-white sm:text-5xl lg:text-[3.6rem] lg:leading-[1.12]">
            全平台智能媒体库与
            <span className="text-gradient-brand">全能影音播放器</span>
          </h1>

          <p className="mx-auto mt-5 max-w-3xl text-pretty text-base leading-relaxed text-zinc-300 sm:text-lg">
            聚合{' '}
            <strong className="font-semibold text-white">
              Plex、Jellyfin、Emby、飞牛影视（FnMOV）
            </strong>
            、六大网盘与{' '}
            <strong className="font-semibold text-white">SMB / NAS</strong>
            。内置 Rust 并发流引擎与 mpv / ExoPlayer 双核，在桌面、平板、手机与客厅
            TV 呈现一致的 4K HDR 杜比视界与蓝光原盘影院体验。
          </p>

          {/* Primary Action Buttons */}
          <div className="mt-8 flex flex-col items-stretch justify-center gap-3 sm:flex-row sm:flex-wrap sm:items-center">
            <button
              type="button"
              onClick={onJumpDownload}
              className="btn-primary inline-flex cursor-pointer items-center justify-center gap-2.5 rounded-xl px-6 py-3.5 text-sm font-bold sm:text-base"
            >
              <Download className="h-4.5 w-4.5" />
              <span>立即下载客户端</span>
              <span className="rounded-md bg-black/20 px-2 py-0.5 text-xs font-semibold text-black/90">
                {detectedOsLabel}
              </span>
            </button>

            <a
              href={REPO_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="btn-secondary inline-flex items-center justify-center gap-2 rounded-xl px-5 py-3.5 text-sm font-semibold sm:text-base"
            >
              <Github className="h-4.5 w-4.5" />
              <span>查看 GitHub 开源仓库</span>
            </a>

            <button
              type="button"
              onClick={() => onOpenModal('fnmov')}
              className="inline-flex cursor-pointer items-center justify-center gap-2 rounded-xl border border-[#ff9f1c]/35 bg-[#ff9f1c]/10 px-5 py-3.5 text-sm font-semibold text-amber-200 transition hover:border-[#ff9f1c]/65 hover:bg-[#ff9f1c]/18 sm:text-base"
            >
              <BookOpen className="h-4.5 w-4.5 text-[#ff9f1c]" />
              <span>飞牛影视接入指南</span>
            </button>
          </div>
        </div>

        {/* Interactive Desktop Window Preview (#preview) */}
        <div id="preview" className="mt-14 scroll-mt-24 sm:mt-16">
          {/* 6 Interactive Preview Tabs */}
          <div
            role="tablist"
            aria-label="界面功能预览切换"
            className="mx-auto mb-5 flex max-w-4xl flex-wrap items-center justify-center gap-2"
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
                      ? 'bg-gradient-to-r from-[#ffad33] to-[#ff6b00] text-[#08090c] shadow-[0_6px_20px_-6px_rgba(255,140,24,0.65)]'
                      : 'border border-white/10 bg-white/[0.04] text-zinc-300 hover:border-[#ff9f1c]/35 hover:bg-white/[0.08] hover:text-white'
                  }`}
                >
                  {tab.label}
                </button>
              )
            })}
          </div>

          {/* Sleek DSplay Desktop Window Frame */}
          <div className="mx-auto max-w-6xl overflow-hidden rounded-2xl border border-white/[0.11] bg-[#0a0c12] shadow-[0_40px_100px_-32px_rgba(0,0,0,0.95),0_0_80px_-36px_rgba(255,140,24,0.22)]">
            {/* Window Title Bar */}
            <div className="flex items-center justify-between border-b border-white/[0.07] bg-[#0e1118] px-4 py-2.5 sm:px-5">
              <div className="flex items-center gap-2">
                <span className="h-2.5 w-2.5 rounded-full bg-white/15" />
                <span className="h-2.5 w-2.5 rounded-full bg-white/15" />
                <span className="h-2.5 w-2.5 rounded-full bg-[#ff9f1c]/70" />
                <span className="ml-2 hidden text-xs font-medium text-zinc-400 sm:inline">
                  {currentTab.windowTitle}
                </span>
              </div>

              <div className="flex items-center gap-2">
                <span className="rounded-full border border-[#ff9f1c]/30 bg-[#ff9f1c]/10 px-2.5 py-0.5 text-[11px] font-semibold text-amber-300">
                  {currentTab.badge}
                </span>
                <button
                  type="button"
                  onClick={() => onOpenLightbox(lightboxItems, activeIndex)}
                  className="inline-flex cursor-pointer items-center gap-1 rounded-lg border border-white/10 bg-white/[0.05] px-2.5 py-1 text-[11px] font-medium text-zinc-300 transition hover:border-[#ff9f1c]/45 hover:text-white"
                  aria-label="放大查看当前界面截图"
                >
                  <Maximize2 className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  <span className="hidden sm:inline">高清灯箱</span>
                </button>
              </div>
            </div>

            {/* Interactive Preview Image Canvas */}
            <div
              id={`preview-panel-${currentTab.id}`}
              role="tabpanel"
              className="group relative aspect-[16/9] w-full overflow-hidden bg-[#06070a]"
            >
              <button
                type="button"
                onClick={() => onOpenLightbox(lightboxItems, activeIndex)}
                data-testid="preview-image-trigger"
                className="relative block h-full w-full cursor-zoom-in text-left focus:outline-none"
                aria-label={`点击放大查看 ${currentTab.label}`}
              >
                <img
                  key={currentTab.image}
                  src={currentTab.image}
                  alt={`${currentTab.label} — ${currentTab.title}`}
                  className="h-full w-full object-cover transition duration-500 group-hover:scale-[1.015]"
                />
                {/* Subtle bottom vignette & click hint */}
                <div className="pointer-events-none absolute inset-x-0 bottom-0 h-28 bg-gradient-to-t from-[#06070a]/90 via-[#06070a]/30 to-transparent" />
                <div className="pointer-events-none absolute bottom-3 right-3 inline-flex items-center gap-1.5 rounded-full border border-white/15 bg-black/70 px-3 py-1.5 text-xs font-medium text-zinc-100 backdrop-blur-md transition group-hover:border-[#ff9f1c]/50 group-hover:bg-black/85 sm:bottom-4 sm:right-4">
                  <Maximize2 className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  <span>点击查看大图</span>
                </div>
              </button>
            </div>

            {/* Preview Caption Bar */}
            <div className="grid gap-4 border-t border-white/[0.07] bg-[#0b0e15] px-5 py-4 sm:px-6 lg:grid-cols-12 lg:items-center">
              <div className="lg:col-span-7">
                <h2 className="text-base font-bold text-white sm:text-lg">
                  {currentTab.title}
                </h2>
                <p className="mt-1 text-xs leading-relaxed text-zinc-400 sm:text-sm">
                  {currentTab.description}
                </p>
              </div>
              <div className="flex flex-wrap gap-2 lg:col-span-5 lg:justify-end">
                {currentTab.highlights.map((item) => (
                  <span
                    key={item}
                    className="inline-flex items-center gap-1.5 rounded-lg border border-white/[0.08] bg-white/[0.03] px-2.5 py-1 text-xs text-zinc-200"
                  >
                    <CheckCircle2 className="h-3.5 w-3.5 shrink-0 text-[#ff9f1c]" />
                    <span>{item}</span>
                  </span>
                ))}
              </div>
            </div>
          </div>

          {/* 4 Core Metric Cards */}
          <div className="mx-auto mt-8 grid max-w-6xl gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {HERO_METRICS.map((metric) => (
              <div
                key={metric.value}
                className="glass-card glass-card-hover rounded-2xl p-5"
              >
                <div className="text-lg font-extrabold tracking-tight text-gradient-brand">
                  {metric.value}
                </div>
                <div className="mt-1 text-sm font-semibold text-white">
                  {metric.label}
                </div>
                <p className="mt-1.5 text-xs leading-relaxed text-zinc-400">
                  {metric.detail}
                </p>
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  )
}
