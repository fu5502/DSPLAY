import { ChevronRight, FolderOpen, Globe, HardDrive, Radio, Sparkles } from 'lucide-react'
import {
  CLOUD_DRIVES,
  FNMOV_HIGHLIGHTS,
  LAN_AND_LIVE_SOURCES,
  MEDIA_SERVERS,
} from '../data/content'
import type { ModalId } from '../types'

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
      className="relative scroll-mt-24 border-t border-white/[0.06] py-20 sm:py-28"
    >
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Centered Header */}
        <div className="mx-auto max-w-2xl text-center">
          <h2 className="text-balance text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
            你收藏的一切，都归于同一面墙。
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
            媒体服务器、六大网盘与局域网片源无缝统一，跨库聚合刮削与续播。
          </p>
        </div>

        {/* 3 Clean Horizontal Bands */}
        <div className="mx-auto mt-14 max-w-6xl space-y-12">
          {/* 1. Media Servers */}
          <div>
            <div className="mb-4 text-xs font-semibold uppercase tracking-wider text-zinc-400">
              媒体服务器
            </div>
            <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
              {MEDIA_SERVERS.map((server) => (
                <div
                  key={server.name}
                  className={`flex items-center gap-3.5 rounded-2xl p-4 transition ${
                    server.featured
                      ? 'border border-[#ff9f1c]/35 bg-gradient-to-b from-[#ff9f1c]/[0.11] to-[#0b0d13]/95 hover:border-[#ff9f1c]/60'
                      : 'glass-tile'
                  }`}
                >
                  <div
                    className={`flex h-10 w-10 shrink-0 items-center justify-center rounded-xl border ${
                      server.featured
                        ? 'border-[#ff9f1c]/30 bg-[#ff9f1c]/12'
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
                  <div className="min-w-0">
                    <div className="truncate text-sm font-bold text-white">
                      {server.name}
                    </div>
                    <div
                      className={`mt-0.5 truncate text-xs ${
                        server.featured ? 'text-amber-300' : 'text-zinc-400'
                      }`}
                    >
                      {server.note}
                    </div>
                  </div>
                </div>
              ))}
            </div>
          </div>

          {/* 2. Strictly 6 Cloud Drives */}
          <div>
            <div className="mb-4 text-xs font-semibold uppercase tracking-wider text-zinc-400">
              六大网盘直连
            </div>
            <div className="grid grid-cols-2 gap-3.5 sm:grid-cols-3 lg:grid-cols-6">
              {CLOUD_DRIVES.map((drive) => (
                <div
                  key={drive.name}
                  className="glass-tile flex flex-col items-center rounded-2xl px-3 py-4 text-center"
                >
                  <img
                    src={drive.icon}
                    alt={`${drive.name} 图标`}
                    className="h-8 w-8 rounded-lg object-contain"
                  />
                  <div className="mt-3 text-xs font-bold text-white sm:text-[13px]">
                    {drive.name}
                  </div>
                  <div className="mt-0.5 text-[11px] text-amber-300/80">
                    {drive.mode}
                  </div>
                </div>
              ))}
            </div>
          </div>

          {/* 3. LAN, Local & Live */}
          <div>
            <div className="mb-4 text-xs font-semibold uppercase tracking-wider text-zinc-400">
              局域网与直播
            </div>
            <div className="grid gap-3.5 sm:grid-cols-2 lg:grid-cols-4">
              {LAN_AND_LIVE_SOURCES.map((source) => (
                <div
                  key={source.id}
                  className="glass-tile flex flex-col justify-between rounded-2xl p-4"
                >
                  <div>
                    <div className="flex items-center gap-2.5">
                      <span className="flex h-8 w-8 items-center justify-center rounded-lg border border-[#ff9f1c]/20 bg-[#ff9f1c]/10">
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
                      className="mt-3 inline-flex cursor-pointer items-center gap-0.5 self-start text-xs font-semibold text-amber-300 transition hover:text-amber-200"
                    >
                      <span>挂载指南</span>
                      <ChevronRight className="h-3.5 w-3.5" />
                    </button>
                  )}
                </div>
              ))}
            </div>
          </div>
        </div>

        {/* Compact FnMOV Spotlight Bar */}
        <div
          id="fnmov"
          className="fnmov-spotlight mx-auto mt-14 max-w-6xl scroll-mt-24 rounded-2xl p-6 sm:p-8"
        >
          <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
            <div>
              <div className="inline-flex items-center gap-1.5 text-xs font-semibold text-amber-300">
                <Sparkles className="h-3.5 w-3.5 text-[#ff9f1c]" />
                <span>飞牛影视（FnMOV）专属兼容层</span>
              </div>
              <p className="mt-1.5 text-sm leading-relaxed text-zinc-300">
                通过 Jellyfin 协议零插件直连，保留 FnMOV 或「飞牛」名称即可开启全套兼容优化。
              </p>
            </div>

            <button
              type="button"
              onClick={() => onOpenModal('fnmov')}
              data-testid="fnmov-guide-button"
              className="btn-amber-ghost inline-flex shrink-0 cursor-pointer items-center gap-1 self-start rounded-xl px-4 py-2 text-xs font-semibold sm:self-center"
            >
              <span>查看接入指南</span>
              <ChevronRight className="h-3.5 w-3.5" />
            </button>
          </div>

          <div className="mt-5 grid gap-5 border-t border-[#ff9f1c]/15 pt-5 sm:grid-cols-2 lg:grid-cols-4">
            {FNMOV_HIGHLIGHTS.map((item) => (
              <div key={item.title}>
                <div className="text-xs font-bold text-white">
                  {item.title}
                </div>
                <p className="mt-1 text-xs leading-relaxed text-zinc-400">
                  {item.detail}
                </p>
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  )
}
