import {
  CheckCircle2,
  Cpu,
  DownloadCloud,
  Film,
  Link2,
  Maximize2,
  Palette,
  Tv,
  Users,
} from 'lucide-react'
import { CAPABILITY_BLOCKS, MINI_FEATURES } from '../data/content'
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
    badge: block.eyebrow,
  }))

  const renderMiniIcon = (id: string) => {
    switch (id) {
      case 'tmdb':
        return <Film className="h-5 w-5 text-[#ff9f1c]" />
      case 'iptv':
        return <Tv className="h-5 w-5 text-[#ff9f1c]" />
      case 'offline':
        return <DownloadCloud className="h-5 w-5 text-[#ff9f1c]" />
      case 'watch-together':
        return <Users className="h-5 w-5 text-[#ff9f1c]" />
      case 'deeplink':
        return <Link2 className="h-5 w-5 text-[#ff9f1c]" />
      default:
        return <Palette className="h-5 w-5 text-[#ff9f1c]" />
    }
  }

  return (
    <section
      id="capabilities"
      className="relative scroll-mt-24 border-t border-white/[0.06] py-20 sm:py-28"
    >
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Heading */}
        <div className="max-w-3xl">
          <div className="section-eyebrow">
            <Cpu className="h-3.5 w-3.5" />
            <span>03 · CORE ENGINEERING</span>
          </div>
          <h2 className="mt-3 text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
            硬核底层架构，成就丝滑的私人影院
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
            从原生 Rust 并发拉流引擎到双核硬解、专业字幕工坊与桌面端窗口手势，每一处工程细节都为稳定流畅的高码率观影而生。
          </p>
        </div>

        {/* 3 Alternating Feature Showcases */}
        <div className="mt-14 space-y-12 lg:space-y-16">
          {CAPABILITY_BLOCKS.map((block, index) => {
            const reverse = index % 2 === 1
            return (
              <div
                key={block.eyebrow}
                className="glass-card grid items-center gap-8 overflow-hidden rounded-3xl p-6 sm:p-8 lg:grid-cols-12 lg:gap-10 lg:p-10"
              >
                {/* Text Column */}
                <div
                  className={`lg:col-span-6 ${reverse ? 'lg:order-2' : 'lg:order-1'}`}
                >
                  <div className="font-mono text-xs font-semibold tracking-wider text-[#ff9f1c]">
                    {block.eyebrow}
                  </div>
                  <h3 className="mt-3 text-xl font-extrabold leading-snug text-white sm:text-2xl lg:text-[1.75rem]">
                    {block.title}
                  </h3>
                  <p className="mt-3.5 text-sm leading-relaxed text-zinc-400 sm:text-[15px]">
                    {block.description}
                  </p>

                  <ul className="mt-6 space-y-2.5">
                    {block.bullets.map((bullet) => (
                      <li
                        key={bullet}
                        className="flex items-start gap-2.5 text-xs leading-relaxed text-zinc-200 sm:text-sm"
                      >
                        <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-[#ff9f1c]" />
                        <span>{bullet}</span>
                      </li>
                    ))}
                  </ul>
                </div>

                {/* Visual Column */}
                <div
                  className={`lg:col-span-6 ${reverse ? 'lg:order-1' : 'lg:order-2'}`}
                >
                  <button
                    type="button"
                    onClick={() => onOpenLightbox(lightboxItems, index)}
                    className="group relative block w-full cursor-zoom-in overflow-hidden rounded-2xl border border-white/10 bg-[#06070a] text-left focus:outline-none"
                    aria-label={`放大查看：${block.imageTitle}`}
                  >
                    <div className="aspect-[16/10] w-full overflow-hidden">
                      <img
                        src={block.image}
                        alt={block.imageTitle}
                        className="h-full w-full object-cover transition duration-500 group-hover:scale-[1.03]"
                      />
                    </div>
                    <div className="flex items-center justify-between border-t border-white/[0.07] bg-[#0b0e15] px-4 py-3">
                      <div className="min-w-0 pr-3">
                        <div className="truncate text-xs font-semibold text-white">
                          {block.imageTitle}
                        </div>
                        <div className="truncate text-[11px] text-zinc-400">
                          {block.imageSubtitle}
                        </div>
                      </div>
                      <span className="inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-lg border border-white/10 bg-white/[0.04] text-zinc-300 transition group-hover:border-[#ff9f1c]/50 group-hover:text-amber-300">
                        <Maximize2 className="h-3.5 w-3.5" />
                      </span>
                    </div>
                  </button>
                </div>
              </div>
            )
          })}
        </div>

        {/* 6 Mini Feature Cards */}
        <div className="mt-12 grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
          {MINI_FEATURES.map((feat) => (
            <div
              key={feat.id}
              className="glass-card glass-card-hover rounded-2xl p-6"
            >
              <div className="flex h-10 w-10 items-center justify-center rounded-xl border border-[#ff9f1c]/25 bg-[#ff9f1c]/10">
                {renderMiniIcon(feat.id)}
              </div>
              <h4 className="mt-4 text-base font-bold text-white">{feat.title}</h4>
              <p className="mt-2 text-xs leading-relaxed text-zinc-400 sm:text-sm">
                {feat.description}
              </p>
            </div>
          ))}
        </div>
      </div>
    </section>
  )
}
