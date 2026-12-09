import { useState } from 'react'
import {
  CheckCircle2,
  Layers,
  Maximize2,
  Monitor,
  Smartphone,
  Tablet,
  Tv,
} from 'lucide-react'
import { DEVICE_MODES } from '../data/content'
import type { LightboxItem } from '../types'

interface DevicesSectionProps {
  onOpenLightbox: (items: LightboxItem[], startIndex: number) => void
}

export function DevicesSection({ onOpenLightbox }: DevicesSectionProps) {
  const [activeIdx, setActiveIdx] = useState(0)
  const current = DEVICE_MODES[activeIdx]

  const lightboxItems: LightboxItem[] = DEVICE_MODES.map((d) => ({
    src: d.image,
    alt: d.imageAlt,
    title: `${d.label} — ${d.tagline}`,
    subtitle: d.summary,
    badge: d.inputMode,
  }))

  const renderDeviceIcon = (id: string) => {
    switch (id) {
      case 'desktop':
        return <Monitor className="h-4 w-4" />
      case 'pad':
        return <Tablet className="h-4 w-4" />
      case 'phone':
        return <Smartphone className="h-4 w-4" />
      default:
        return <Tv className="h-4 w-4" />
    }
  }

  return (
    <section
      id="devices"
      className="relative scroll-mt-24 border-t border-white/[0.06] py-20 sm:py-28"
    >
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        <div className="flex flex-col justify-between gap-6 lg:flex-row lg:items-end">
          <div className="max-w-2xl">
            <div className="section-eyebrow">
              <Layers className="h-3.5 w-3.5" />
              <span>04 · QUAD-DEVICE CRAFT</span>
            </div>
            <h2 className="mt-3 text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
              四端专属设计，而非简单拉伸适配
            </h2>
            <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
              桌面、平板、手机与客厅 TV 各自拥有针对输入设备与观看距离量身打造的导航范式，在每一块屏幕上都顺手自然。
            </p>
          </div>

          {/* 4-Device Interactive Tabs */}
          <div
            role="tablist"
            aria-label="四端专属设计切换"
            className="inline-flex flex-wrap gap-2 rounded-2xl border border-white/[0.09] bg-[#0b0e15] p-1.5"
          >
            {DEVICE_MODES.map((mode, idx) => {
              const isActive = idx === activeIdx
              return (
                <button
                  key={mode.id}
                  type="button"
                  role="tab"
                  aria-selected={isActive}
                  data-testid={`device-tab-${mode.id}`}
                  onClick={() => setActiveIdx(idx)}
                  className={`inline-flex cursor-pointer items-center gap-2 rounded-xl px-4 py-2 text-xs font-semibold transition sm:text-sm ${
                    isActive
                      ? 'bg-gradient-to-r from-[#ffad33] to-[#ff6b00] text-[#08090c] shadow-[0_6px_18px_-6px_rgba(255,140,24,0.7)]'
                      : 'text-zinc-300 hover:bg-white/[0.06] hover:text-white'
                  }`}
                >
                  {renderDeviceIcon(mode.id)}
                  <span>{mode.label}</span>
                </button>
              )
            })}
          </div>
        </div>

        {/* Active Device Panel */}
        <div
          role="tabpanel"
          className="glass-card mt-8 grid items-center gap-8 rounded-3xl p-6 sm:p-8 lg:grid-cols-12 lg:gap-10 lg:p-10"
        >
          <div className="lg:col-span-5">
            <span className="inline-flex items-center gap-2 rounded-full border border-[#ff9f1c]/30 bg-[#ff9f1c]/10 px-3 py-1 text-xs font-semibold text-amber-300">
              {renderDeviceIcon(current.id)}
              <span>{current.label} 交互规范</span>
            </span>

            <h3 className="mt-4 text-xl font-extrabold text-white sm:text-2xl">
              {current.tagline}
            </h3>

            <p className="mt-3 text-sm leading-relaxed text-zinc-400">
              {current.summary}
            </p>

            <div className="mt-5 rounded-xl border border-white/[0.08] bg-white/[0.03] px-4 py-3">
              <div className="text-[11px] font-semibold uppercase tracking-wider text-zinc-500">
                核心交互范式
              </div>
              <div className="mt-1 text-xs font-semibold text-amber-200 sm:text-sm">
                {current.inputMode}
              </div>
            </div>

            <ul className="mt-5 space-y-2.5">
              {current.highlights.map((h) => (
                <li
                  key={h}
                  className="flex items-start gap-2.5 text-xs leading-relaxed text-zinc-200 sm:text-sm"
                >
                  <CheckCircle2 className="mt-0.5 h-4 w-4 shrink-0 text-[#ff9f1c]" />
                  <span>{h}</span>
                </li>
              ))}
            </ul>
          </div>

          <div className="lg:col-span-7">
            <button
              type="button"
              onClick={() => onOpenLightbox(lightboxItems, activeIdx)}
              className="group relative block w-full cursor-zoom-in overflow-hidden rounded-2xl border border-white/10 bg-[#06070a] text-left focus:outline-none"
              aria-label={`放大查看 ${current.label} 端界面预览`}
            >
              <div className="aspect-[16/9] w-full overflow-hidden">
                <img
                  key={current.image}
                  src={current.image}
                  alt={current.imageAlt}
                  className="h-full w-full object-cover transition duration-500 group-hover:scale-[1.02]"
                />
              </div>
              <div className="pointer-events-none absolute bottom-3 right-3 inline-flex items-center gap-1.5 rounded-full border border-white/15 bg-black/75 px-3 py-1.5 text-xs font-medium text-zinc-100 backdrop-blur-md">
                <Maximize2 className="h-3.5 w-3.5 text-[#ff9f1c]" />
                <span>放大预览</span>
              </div>
            </button>
          </div>
        </div>
      </div>
    </section>
  )
}
