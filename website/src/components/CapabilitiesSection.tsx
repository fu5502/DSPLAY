import { useState } from 'react'
import {
  Check,
  Cpu,
  DownloadCloud,
  Layers,
  Link2,
  Maximize2,
  Monitor,
  Music,
  Smartphone,
  Sparkles,
  Tablet,
  Tv,
  Users,
} from 'lucide-react'
import { CAPABILITY_BLOCKS, DEVICE_SUMMARIES, MINI_FEATURES } from '../data/content'
import type { LightboxItem } from '../types'
import { handleSpotlightMove } from '../utils/pointerSpotlight'
import { Reveal } from './Reveal'

interface CapabilitiesSectionProps {
  onOpenLightbox: (items: LightboxItem[], startIndex: number) => void
}

const BLOCK_EYEBROWS = [
  'ENGINE 01 · STREAM & DECODER',
  'ENGINE 02 · LIBRARY & LOCAL-FIRST',
] as const

export function CapabilitiesSection({ onOpenLightbox }: CapabilitiesSectionProps) {
  const [loadedImages, setLoadedImages] = useState<Record<string, boolean>>({})

  const lightboxItems: LightboxItem[] = CAPABILITY_BLOCKS.map((block, idx) => ({
    src: block.image,
    alt: block.imageTitle,
    title: block.imageTitle,
    subtitle: block.imageSubtitle,
    badge: BLOCK_EYEBROWS[idx],
  }))

  const renderDeviceIcon = (id: string) => {
    switch (id) {
      case 'desktop':
        return <Monitor className="h-4 w-4 text-[#ff9f1c]" />
      case 'pad':
        return <Tablet className="h-4 w-4 text-[#ff9f1c]" />
      case 'phone':
        return <Smartphone className="h-4 w-4 text-[#ff9f1c]" />
      default:
        return <Tv className="h-4 w-4 text-[#ff9f1c]" />
    }
  }

  const renderMiniIcon = (id: string) => {
    switch (id) {
      case 'music':
        return <Music className="h-4 w-4 text-[#ff9f1c]" />
      case 'offline':
        return <DownloadCloud className="h-4 w-4 text-[#ff9f1c]" />
      case 'watch-together':
        return <Users className="h-4 w-4 text-[#ff9f1c]" />
      default:
        return <Link2 className="h-4 w-4 text-[#ff9f1c]" />
    }
  }

  return (
    <section
      id="capabilities"
      className="section-divider relative scroll-mt-24 py-20 sm:py-28"
    >
      {/* Warm cinema ambient halo */}
      <div
        aria-hidden="true"
        className="animate-ambient-breath pointer-events-none absolute left-1/2 top-10 -z-10 h-[360px] w-[760px] rounded-full bg-[#ff8c1a]/[0.07] blur-[135px]"
      />

      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Centered Header */}
        <Reveal className="mx-auto max-w-2xl text-center">
          <div className="section-eyebrow">
            <Cpu className="icon-glow h-3.5 w-3.5 text-[#ff9f1c]" />
            <span>03 · CORE ENGINEERING</span>
          </div>
          <h2 className="mt-3 text-balance text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
            硬核底层架构，<span className="text-gradient-brand">静默支撑每一帧</span>
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
            从原生并发拉流、双核硬解到本地优先架构，为高码率与长久使用打磨每一处细节。
          </p>
        </Reveal>

        {/* 2 Alternating Editorial Feature Showcases */}
        <div className="mx-auto mt-16 max-w-6xl space-y-20">
          {CAPABILITY_BLOCKS.map((block, index) => {
            const reverse = index % 2 === 1
            const isLoaded = Boolean(loadedImages[block.image])
            return (
              <div
                key={block.id}
                className="grid items-center gap-10 lg:grid-cols-12 lg:gap-14"
              >
                {/* Text Column */}
                <Reveal
                  delay={0}
                  className={`lg:col-span-5 ${reverse ? 'lg:order-2' : 'lg:order-1'}`}
                >
                  <div className="font-mono text-xs font-bold tracking-wider text-[#ff9f1c]">
                    {BLOCK_EYEBROWS[index]}
                  </div>
                  <h3 className="mt-2.5 text-balance text-xl font-extrabold tracking-tight text-white sm:text-3xl">
                    {block.title}
                  </h3>
                  <p className="mt-4 text-sm leading-relaxed text-zinc-400 sm:text-[15px]">
                    {block.description}
                  </p>

                  <ul className="mt-6 space-y-3">
                    {block.bullets.map((bullet) => (
                      <li
                        key={bullet}
                        className="flex items-start gap-2.5 text-xs leading-relaxed text-zinc-200 sm:text-sm"
                      >
                        <Check className="mt-0.5 h-4 w-4 shrink-0 text-[#ff9f1c]" />
                        <span>{bullet}</span>
                      </li>
                    ))}
                  </ul>
                </Reveal>

                {/* Visual Column */}
                <Reveal
                  delay={100}
                  className={`relative lg:col-span-7 ${reverse ? 'lg:order-1' : 'lg:order-2'}`}
                >
                  <div
                    aria-hidden="true"
                    className="pointer-events-none absolute -inset-4 -z-10 rounded-3xl bg-[#ff8c1a]/[0.075] blur-3xl"
                  />
                  <button
                    type="button"
                    onClick={() => onOpenLightbox(lightboxItems, index)}
                    className="group relative block w-full cursor-zoom-in overflow-hidden rounded-2xl border border-white/[0.1] bg-[#06070a] shadow-[0_32px_80px_-28px_rgba(0,0,0,0.9),0_0_64px_-32px_rgba(255,140,24,0.18)] transition hover:border-[#ff9f1c]/40 focus:outline-none"
                    aria-label={`放大查看：${block.imageTitle}`}
                  >
                    <div className="relative aspect-[16/10] w-full overflow-hidden">
                      {!isLoaded && (
                        <div
                          aria-hidden="true"
                          className="skeleton-shimmer absolute inset-0"
                        />
                      )}
                      <img
                        src={block.image}
                        alt={block.imageTitle}
                        onLoad={() =>
                          setLoadedImages((prev) =>
                            prev[block.image] ? prev : { ...prev, [block.image]: true },
                          )
                        }
                        className={`h-full w-full object-cover transition-all duration-500 group-hover:scale-[1.02] ${
                          isLoaded ? 'opacity-100' : 'opacity-0'
                        }`}
                      />
                    </div>
                    <span className="pointer-events-none absolute bottom-3 right-3 inline-flex items-center gap-1.5 rounded-full border border-white/15 bg-black/70 px-3 py-1.5 text-xs font-medium text-zinc-100 backdrop-blur-md transition group-hover:border-[#ff9f1c]/50 group-hover:bg-black/85">
                      <Maximize2 className="h-3.5 w-3.5 text-[#ff9f1c]" />
                      <span>查看大图</span>
                    </span>
                  </button>
                </Reveal>
              </div>
            )
          })}
        </div>

        {/* Stylized Sub-Group A: Quad-Device Interaction Strip */}
        <div
          id="devices"
          className="mx-auto mt-20 max-w-6xl scroll-mt-24 pt-4"
        >
          <Reveal className="subgroup-rule mb-5 flex flex-wrap items-center justify-between gap-2">
            <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
              <Layers className="icon-glow h-4.5 w-4.5 text-[#ff9f1c]" />
              <span>四端原生交互，不止于拉伸适配</span>
            </h3>
            <span className="text-xs text-zinc-500">
              Desktop · Pad · Phone · TV 独立交互规范
            </span>
          </Reveal>

          <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
            {DEVICE_SUMMARIES.map((device, idx) => (
              <Reveal key={device.id} delay={idx * 55}>
                <div
                  onMouseMove={handleSpotlightMove}
                  className="glass-tile spotlight-surface h-full rounded-2xl p-5"
                >
                  <div className="relative z-10 flex items-center gap-2.5 text-sm font-bold text-white">
                    <span className="flex h-8 w-8 items-center justify-center rounded-lg border border-[#ff9f1c]/25 bg-[#ff9f1c]/10">
                      {renderDeviceIcon(device.id)}
                    </span>
                    <span>{device.label}</span>
                  </div>
                  <p className="relative z-10 mt-3 text-xs leading-relaxed text-zinc-400 sm:text-[13px]">
                    {device.summary}
                  </p>
                </div>
              </Reveal>
            ))}
          </div>
        </div>

        {/* Stylized Sub-Group B: 4 Incremental Extra Capabilities */}
        <div className="mx-auto mt-12 max-w-6xl">
          <Reveal className="subgroup-rule mb-5 flex flex-wrap items-center justify-between gap-2">
            <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
              <Sparkles className="icon-glow h-4.5 w-4.5 text-[#ff9f1c]" />
              <span>更多发烧级能力</span>
            </h3>
            <span className="text-xs text-zinc-500">
              无损音乐 · 离线缓存 · 同步影厅 · 深度链接
            </span>
          </Reveal>

          <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
            {MINI_FEATURES.map((feat, idx) => (
              <Reveal key={feat.id} delay={idx * 55}>
                <div
                  onMouseMove={handleSpotlightMove}
                  className="glass-tile spotlight-surface h-full rounded-2xl p-5"
                >
                  <div className="relative z-10 flex items-center gap-2.5 text-sm font-bold text-white">
                    <span className="flex h-8 w-8 items-center justify-center rounded-lg border border-[#ff9f1c]/25 bg-[#ff9f1c]/10">
                      {renderMiniIcon(feat.id)}
                    </span>
                    <span>{feat.title}</span>
                  </div>
                  <p className="relative z-10 mt-3 text-xs leading-relaxed text-zinc-400 sm:text-[13px]">
                    {feat.detail}
                  </p>
                </div>
              </Reveal>
            ))}
          </div>
        </div>
      </div>
    </section>
  )
}
