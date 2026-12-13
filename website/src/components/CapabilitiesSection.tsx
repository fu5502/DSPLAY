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
      className="relative scroll-mt-24 border-t border-white/[0.06] py-20 sm:py-28"
    >
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Centered Header */}
        <div className="mx-auto max-w-2xl text-center">
          <h2 className="text-balance text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
            硬核内核，静默支撑每一帧。
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
            从原生并发拉流、双核硬解到本地优先架构，为高码率与长久使用打磨每一处细节。
          </p>
        </div>

        {/* 2 Alternating Editorial Feature Showcases */}
        <div className="mx-auto mt-16 max-w-6xl space-y-20">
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
                  <h3 className="text-balance text-xl font-extrabold tracking-tight text-white sm:text-3xl">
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
                </div>

                {/* Visual Column */}
                <div
                  className={`relative lg:col-span-7 ${reverse ? 'lg:order-1' : 'lg:order-2'}`}
                >
                  <div
                    aria-hidden="true"
                    className="pointer-events-none absolute -inset-4 -z-10 rounded-3xl bg-[#ff8c1a]/[0.06] blur-3xl"
                  />
                  <button
                    type="button"
                    onClick={() => onOpenLightbox(lightboxItems, index)}
                    className="group relative block w-full cursor-zoom-in overflow-hidden rounded-2xl border border-white/[0.1] bg-[#06070a] shadow-[0_32px_80px_-28px_rgba(0,0,0,0.9),0_0_64px_-32px_rgba(255,140,24,0.16)] transition hover:border-[#ff9f1c]/40 focus:outline-none"
                    aria-label={`放大查看：${block.imageTitle}`}
                  >
                    <div className="aspect-[16/10] w-full overflow-hidden">
                      <img
                        src={block.image}
                        alt={block.imageTitle}
                        className="h-full w-full object-cover transition-transform duration-500 group-hover:scale-[1.02]"
                      />
                    </div>
                    <span className="pointer-events-none absolute bottom-3 right-3 inline-flex items-center gap-1.5 rounded-full border border-white/15 bg-black/70 px-3 py-1.5 text-xs font-medium text-zinc-100 backdrop-blur-md transition group-hover:border-[#ff9f1c]/50 group-hover:bg-black/85">
                      <Maximize2 className="h-3.5 w-3.5 text-[#ff9f1c]" />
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
          className="mx-auto mt-20 max-w-6xl scroll-mt-24 border-t border-white/[0.07] pt-14"
        >
          <h3 className="text-lg font-extrabold tracking-tight text-white sm:text-2xl">
            四端原生交互，不止于拉伸适配
          </h3>
          <div className="mt-7 grid gap-6 sm:grid-cols-2 lg:grid-cols-4">
            {DEVICE_SUMMARIES.map((device) => (
              <div key={device.id}>
                <div className="flex items-center gap-2.5 text-sm font-bold text-white">
                  <span className="flex h-7 w-7 items-center justify-center rounded-lg border border-[#ff9f1c]/20 bg-[#ff9f1c]/10">
                    {renderDeviceIcon(device.id)}
                  </span>
                  <span>{device.label}</span>
                </div>
                <p className="mt-2.5 text-xs leading-relaxed text-zinc-400 sm:text-[13px]">
                  {device.summary}
                </p>
              </div>
            ))}
          </div>
        </div>

        {/* 4 Incremental Extra Capabilities Strip */}
        <div className="mx-auto mt-12 max-w-6xl border-t border-white/[0.07] pt-12">
          <div className="grid gap-6 sm:grid-cols-2 lg:grid-cols-4">
            {MINI_FEATURES.map((feat) => (
              <div key={feat.id}>
                <div className="flex items-center gap-2.5 text-sm font-bold text-white">
                  <span className="flex h-7 w-7 items-center justify-center rounded-lg border border-[#ff9f1c]/20 bg-[#ff9f1c]/10">
                    {renderMiniIcon(feat.id)}
                  </span>
                  <span>{feat.title}</span>
                </div>
                <p className="mt-2.5 text-xs leading-relaxed text-zinc-400 sm:text-[13px]">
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
