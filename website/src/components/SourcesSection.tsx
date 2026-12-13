import {
  ChevronRight,
  Cloud,
  Disc3,
  FolderOpen,
  Globe,
  HardDrive,
  Radio,
  Server,
  Sparkles,
} from 'lucide-react'
import {
  CLOUD_DRIVES,
  FNMOV_HIGHLIGHTS,
  LAN_AND_LIVE_SOURCES,
  MEDIA_SERVERS,
} from '../data/content'
import type { ModalId } from '../types'
import { handleSpotlightMove } from '../utils/pointerSpotlight'
import { Reveal } from './Reveal'

interface SourcesSectionProps {
  onOpenModal: (modal: ModalId) => void
}

export function SourcesSection({ onOpenModal }: SourcesSectionProps) {
  const renderLanIcon = (id: string) => {
    switch (id) {
      case 'smb':
        return <HardDrive className="h-4 w-4 text-[#ff9f1c]" />
      case 'webdav':
        return <Globe className="h-4 w-4 text-[#ff9f1c]" />
      case 'local':
        return <FolderOpen className="h-4 w-4 text-[#ff9f1c]" />
      default:
        return <Radio className="h-4 w-4 text-[#ff9f1c]" />
    }
  }

  return (
    <section
      id="sources"
      className="section-divider relative scroll-mt-24 py-20 sm:py-28"
    >
      {/* Warm cinema ambient halo */}
      <div
        aria-hidden="true"
        className="animate-ambient-breath pointer-events-none absolute left-1/2 top-8 -z-10 h-[340px] w-[720px] rounded-full bg-[#ff8c1a]/[0.075] blur-[130px]"
      />

      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Centered Header */}
        <Reveal className="mx-auto max-w-2xl text-center">
          <div className="section-eyebrow">
            <Server className="icon-glow h-3.5 w-3.5 text-[#ff9f1c]" />
            <span>02 · SOURCE ECOSYSTEM</span>
          </div>
          <h2 className="mt-3 text-balance text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
            多源片库一站聚合，<span className="text-gradient-brand">归于同一面墙</span>
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
            媒体服务器、六大网盘与局域网片源无缝统一，跨库聚合刮削与续播。
          </p>
        </Reveal>

        {/* 3 Stylized Horizontal Sub-Groups */}
        <div className="mx-auto mt-14 max-w-6xl space-y-12">
          {/* 1. Media Servers */}
          <div>
            <Reveal className="subgroup-rule mb-5 flex flex-wrap items-center justify-between gap-2">
              <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
                <Server className="icon-glow h-4.5 w-4.5 text-[#ff9f1c]" />
                <span>主流媒体服务器</span>
              </h3>
              <span className="text-xs text-zinc-500">支持多实例并行 · 跨服统一聚合</span>
            </Reveal>

            <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
              {MEDIA_SERVERS.map((server, idx) => (
                <Reveal key={server.name} delay={idx * 55}>
                  <div
                    onMouseMove={handleSpotlightMove}
                    className={`spotlight-surface flex h-full items-center gap-3.5 rounded-2xl p-4 transition ${
                      server.featured
                        ? 'border border-[#ff9f1c]/35 bg-gradient-to-b from-[#ff9f1c]/[0.12] to-[#0b0d13]/95 shadow-[0_18px_40px_-24px_rgba(255,140,24,0.28)] hover:-translate-y-0.5 hover:border-[#ff9f1c]/60'
                        : 'glass-tile'
                    }`}
                  >
                    <div
                      className={`relative z-10 flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border ${
                        server.featured
                          ? 'border-[#ff9f1c]/35 bg-[#ff9f1c]/14'
                          : 'border-white/10 bg-white/[0.05]'
                      }`}
                    >
                      <img
                        src={server.icon}
                        alt={server.name}
                        className={`h-6 w-6 object-contain ${
                          server.featured ? '' : 'brightness-0 invert opacity-95'
                        }`}
                      />
                    </div>
                    <div className="relative z-10 min-w-0">
                      <div className="truncate text-sm font-bold text-white">
                        {server.name}
                      </div>
                      <div
                        className={`mt-1 truncate text-xs ${
                          server.featured
                            ? 'inline-block rounded-full border border-[#ff9f1c]/30 bg-[#ff9f1c]/15 px-2 py-0.5 text-[11px] font-semibold text-amber-300'
                            : 'text-zinc-400'
                        }`}
                      >
                        {server.note}
                      </div>
                    </div>
                  </div>
                </Reveal>
              ))}
            </div>
          </div>

          {/* 2. Strictly 6 Cloud Drives */}
          <div>
            <Reveal className="subgroup-rule mb-5 flex flex-wrap items-center justify-between gap-2">
              <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
                <Cloud className="icon-glow h-4.5 w-4.5 text-[#ff9f1c]" />
                <span>六大网盘 OAuth 原生挂载</span>
              </h3>
              <span className="text-xs text-zinc-500">
                dsplay_stream 多线程直放与无感续期
              </span>
            </Reveal>

            <div className="grid grid-cols-2 gap-3.5 sm:grid-cols-3 lg:grid-cols-6">
              {CLOUD_DRIVES.map((drive, idx) => (
                <Reveal key={drive.name} delay={idx * 45}>
                  <div
                    onMouseMove={handleSpotlightMove}
                    className="glass-tile spotlight-surface flex h-full flex-col items-center rounded-2xl px-3 py-4 text-center"
                  >
                    <img
                      src={drive.icon}
                      alt={`${drive.name} 图标`}
                      className="relative z-10 h-8 w-8 rounded-lg object-contain"
                    />
                    <div className="relative z-10 mt-3 text-xs font-bold text-white sm:text-[13px]">
                      {drive.name}
                    </div>
                    <span className="relative z-10 mt-1.5 rounded-full border border-[#ff9f1c]/20 bg-[#ff9f1c]/[0.08] px-2.5 py-0.5 text-[11px] font-medium text-amber-300/90">
                      {drive.mode}
                    </span>
                  </div>
                </Reveal>
              ))}
            </div>
          </div>

          {/* 3. LAN, Local & Live */}
          <div>
            <Reveal className="subgroup-rule mb-5 flex flex-wrap items-center justify-between gap-2">
              <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
                <HardDrive className="icon-glow h-4.5 w-4.5 text-[#ff9f1c]" />
                <span>局域网存储、本地目录与直播</span>
              </h3>
              <span className="text-xs text-zinc-500">NAS 局域网直连 · 零转码延迟</span>
            </Reveal>

            <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
              {LAN_AND_LIVE_SOURCES.map((source, idx) => (
                <Reveal key={source.id} delay={idx * 55}>
                  <div
                    onMouseMove={handleSpotlightMove}
                    className="glass-tile spotlight-surface flex h-full flex-col justify-between rounded-2xl p-4"
                  >
                    <div className="relative z-10">
                      <div className="flex items-center gap-2.5">
                        <span className="flex h-8 w-8 items-center justify-center rounded-lg border border-[#ff9f1c]/25 bg-[#ff9f1c]/10">
                          {renderLanIcon(source.id)}
                        </span>
                        <span className="text-sm font-bold text-white">
                          {source.name}
                        </span>
                      </div>
                      <p className="mt-2.5 text-xs leading-relaxed text-zinc-400">
                        {source.detail}
                      </p>
                    </div>

                    {source.hasModal && (
                      <button
                        type="button"
                        onClick={() => onOpenModal('smb')}
                        className="relative z-10 mt-3 inline-flex cursor-pointer items-center gap-0.5 self-start text-xs font-semibold text-amber-300 transition hover:text-amber-200"
                      >
                        <span>挂载指南</span>
                        <ChevronRight className="h-3.5 w-3.5" />
                      </button>
                    )}
                  </div>
                </Reveal>
              ))}
            </div>
          </div>
        </div>

        {/* Compact FnMOV Spotlight Bar */}
        <Reveal delay={80}>
          <div
            id="fnmov"
            onMouseMove={handleSpotlightMove}
            className="fnmov-spotlight spotlight-surface mx-auto mt-14 max-w-6xl scroll-mt-24 rounded-3xl p-6 sm:p-8"
          >
            <div className="relative z-10 flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
              <div>
                <div className="inline-flex items-center gap-1.5 rounded-full border border-[#ff9f1c]/35 bg-[#ff9f1c]/15 px-3 py-1 text-xs font-semibold text-amber-200">
                  <Sparkles className="h-3.5 w-3.5 text-[#ff9f1c]" />
                  <span>飞牛专区 · FnMOV 专属兼容层</span>
                </div>
                <h3 className="mt-3 text-lg font-extrabold tracking-tight text-white sm:text-2xl">
                  飞牛影视零插件直连与 ISO 原盘破局
                </h3>
                <p className="mt-1.5 text-sm leading-relaxed text-zinc-300">
                  通过 Jellyfin 协议接入，保留 FnMOV 或「飞牛」名称即可开启全套兼容优化。
                </p>
              </div>

              <button
                type="button"
                onClick={() => onOpenModal('fnmov')}
                data-testid="fnmov-guide-button"
                className="btn-amber-ghost inline-flex shrink-0 cursor-pointer items-center gap-1 self-start rounded-xl px-4 py-2.5 text-xs font-semibold sm:self-center"
              >
                <span>查看接入指南</span>
                <ChevronRight className="h-3.5 w-3.5" />
              </button>
            </div>

            <div className="relative z-10 mt-6 grid gap-3.5 border-t border-[#ff9f1c]/15 pt-5 sm:grid-cols-2 lg:grid-cols-4">
              {FNMOV_HIGHLIGHTS.map((item, idx) => {
                const stepNum = `0${idx + 1}`
                return (
                  <div
                    key={item.title}
                    className="rounded-2xl border border-white/[0.08] bg-[#07090f]/75 p-4 transition hover:border-[#ff9f1c]/40"
                  >
                    <div className="flex items-center justify-between gap-2">
                      <span className="font-mono text-[11px] font-bold tracking-wider text-[#ff9f1c]">
                        FNMOV · {stepNum}
                      </span>
                      {idx === 3 && (
                        <span className="inline-flex items-center gap-1 rounded-full bg-[#ff6b00]/20 px-2 py-0.5 text-[10px] font-semibold text-amber-300">
                          <Disc3 className="h-3 w-3" />
                          ISO HLS
                        </span>
                      )}
                    </div>
                    <div className="mt-2 text-xs font-bold text-white sm:text-sm">
                      {item.title}
                    </div>
                    <p className="mt-1 text-xs leading-relaxed text-zinc-400">
                      {item.detail}
                    </p>
                  </div>
                )
              })}
            </div>
          </div>
        </Reveal>
      </div>
    </section>
  )
}
