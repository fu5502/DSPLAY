import {
  Check,
  DownloadCloud,
  Link2,
  Maximize2,
  Monitor,
  Music,
  Smartphone,
  Tablet,
  Tv,
  Users,
} from 'lucide-react'
import { CAPABILITY_BLOCKS, DEVICE_SUMMARIES, MINI_FEATURES } from '../data/content'
import type { LightboxItem } from '../types'

interface CapabilitiesSectionProps {
  onOpenLightbox: (items: LightboxItem[], startIndex: number) => void
}

export function CapabilitiesSection({ onOpenLightbox }: CapabilitiesSectionProps) {
  const lightboxItems: LightboxItem[] = CAPABILITY_BLOCKS.map((block) => ({
    src: block.image,
    alt: block.imageTitle,
    title: block.imageTitle,
    subtitle: block.imageSubtitle,
  }))

  const renderDeviceIcon = (id: string) => {
    switch (id) {
      case 'desktop':
        return <Monitor className="h-4 w-4 text-zinc-400" />
      case 'pad':
        return <Tablet className="h-4 w-4 text-zinc-400" />
      case 'phone':
        return <Smartphone className="h-4 w-4 text-zinc-400" />
      default:
        return <Tv className="h-4 w-4 text-zinc-400" />
    }
  }

  const renderMiniIcon = (id: string) => {
    switch (id) {
      case 'music':
        return <Music className="h-4 w-4 text-zinc-400" />
      case 'offline':
        return <DownloadCloud className="h-4 w-4 text-zinc-400" />
      case 'watch-together':
        return <Users className="h-4 w-4 text-zinc-400" />
      default:
        return <Link2 className="h-4 w-4 text-zinc-400" />
    }
  }

  return (
    <section
      id="capabilities"
      className="relative scroll-mt-24 border-t border-white/[0.06] bg-black py-24 sm:py-32"
    >
      <div className="mx-auto max-w-6xl px-4 sm:px-6 lg:px-8">
        {/* Centered Header */}
        <div className="mx-auto max-w-2xl text-center">
          <h2 className="text-balance text-3xl font-semibold tracking-tight text-[#f5f5f7] sm:text-5xl">
            硬核内核，静默支撑每一帧。
          </h2>
          <p className="mt-4 text-sm leading-relaxed text-[#a1a1aa] sm:text-base">
            从原生并发拉流、双核硬解到本地优先架构，为高码率与长久使用打磨每一处细节。
          </p>
        </div>

        {/* 2 Borderless Alternating Editorial Blocks */}
        <div className="mt-20 space-y-24">
          {CAPABILITY_BLOCKS.map((block, index) => {
            const reverse = index % 2 === 1
            return (
              <div
                key={block.id}
                className="grid items-center gap-10 lg:grid-cols-12 lg:gap-14"
              >
                {/* Text Column */}
                <div
                  className={`lg:col-span-5 ${reverse ? 'lg:order-2' : 'lg:order-1'}`}
                >
                  <h3 className="text-balance text-2xl font-semibold tracking-tight text-[#f5f5f7] sm:text-3xl">
                    {block.title}
                  </h3>
                  <p className="mt-4 text-sm leading-relaxed text-[#a1a1aa] sm:text-[15px]">
                    {block.description}
                  </p>

                  <ul className="mt-6 space-y-3">
                    {block.bullets.map((bullet) => (
                      <li
                        key={bullet}
                        className="flex items-start gap-2.5 text-xs leading-relaxed text-zinc-300 sm:text-sm"
                      >
                        <Check className="mt-0.5 h-4 w-4 shrink-0 text-[#ff9f1c]" />
                        <span>{bullet}</span>
                      </li>
                    ))}
                  </ul>
                </div>

                {/* Visual Column */}
                <div
                  className={`lg:col-span-7 ${reverse ? 'lg:order-1' : 'lg:order-2'}`}
                >
                  <button
                    type="button"
                    onClick={() => onOpenLightbox(lightboxItems, index)}
                    className="group relative block w-full cursor-zoom-in overflow-hidden rounded-2xl bg-[#07080a] ring-1 ring-white/[0.09] focus:outline-none"
                    aria-label={`放大查看：${block.imageTitle}`}
                  >
                    <div className="aspect-[16/10] w-full overflow-hidden">
                      <img
                        src={block.image}
                        alt={block.imageTitle}
                        className="h-full w-full object-cover transition-transform duration-500 group-hover:scale-[1.02]"
                      />
                    </div>
                    <span className="pointer-events-none absolute bottom-3 right-3 inline-flex items-center gap-1.5 rounded-full bg-black/70 px-3 py-1.5 text-[11px] font-medium text-zinc-200 ring-1 ring-white/15 backdrop-blur-md transition-opacity sm:opacity-0 sm:group-hover:opacity-100">
                      <Maximize2 className="h-3 w-3 text-[#ff9f1c]" />
                      <span>查看大图</span>
                    </span>
                  </button>
                </div>
              </div>
            )
          })}
        </div>

        {/* Quad-Device Interaction Strip */}
        <div
          id="devices"
          className="mt-24 scroll-mt-24 border-t border-white/[0.06] pt-16"
        >
          <h3 className="text-xl font-semibold tracking-tight text-[#f5f5f7] sm:text-2xl">
            四端原生交互，不止于拉伸适配
          </h3>
          <div className="mt-8 grid gap-8 sm:grid-cols-2 lg:grid-cols-4">
            {DEVICE_SUMMARIES.map((device) => (
              <div key={device.id}>
                <div className="flex items-center gap-2 text-sm font-semibold text-[#f5f5f7]">
                  {renderDeviceIcon(device.id)}
                  <span>{device.label}</span>
                </div>
                <p className="mt-2 text-xs leading-relaxed text-zinc-400 sm:text-[13px]">
                  {device.summary}
                </p>
              </div>
            ))}
          </div>
        </div>

        {/* 4 Incremental Extra Capabilities Strip */}
        <div className="mt-14 border-t border-white/[0.06] pt-12">
          <div className="grid gap-8 sm:grid-cols-2 lg:grid-cols-4">
            {MINI_FEATURES.map((feat) => (
              <div key={feat.id}>
                <div className="flex items-center gap-2 text-sm font-semibold text-[#f5f5f7]">
                  {renderMiniIcon(feat.id)}
                  <span>{feat.title}</span>
                </div>
                <p className="mt-2 text-xs leading-relaxed text-zinc-400 sm:text-[13px]">
                  {feat.detail}
                </p>
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  )
}
