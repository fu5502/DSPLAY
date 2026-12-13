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
        return <HardDrive className="h-4 w-4 text-zinc-300" />
      case 'webdav':
        return <Globe className="h-4 w-4 text-zinc-300" />
      case 'local':
        return <FolderOpen className="h-4 w-4 text-zinc-300" />
      default:
        return <Radio className="h-4 w-4 text-zinc-300" />
    }
  }

  return (
    <section
      id="sources"
      className="relative scroll-mt-24 border-t border-white/[0.06] bg-black py-24 sm:py-32"
    >
      <div className="mx-auto max-w-6xl px-4 sm:px-6 lg:px-8">
        {/* Centered Header */}
        <div className="mx-auto max-w-2xl text-center">
          <h2 className="text-balance text-3xl font-semibold tracking-tight text-[#f5f5f7] sm:text-5xl">
            你收藏的一切，都归于同一面墙。
          </h2>
          <p className="mt-4 text-sm leading-relaxed text-[#a1a1aa] sm:text-base">
            媒体服务器、六大网盘与局域网片源无缝统一，跨库聚合刮削与续播。
          </p>
        </div>

        {/* 3 Clean Unboxed Horizontal Bands */}
        <div className="mx-auto mt-16 max-w-5xl space-y-12">
          {/* 1. Media Servers */}
          <div>
            <div className="mb-4 text-xs font-medium tracking-wider text-zinc-500">
              媒体服务器
            </div>
            <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
              {MEDIA_SERVERS.map((server) => (
                <div
                  key={server.name}
                  className={`flex items-center gap-3.5 rounded-2xl bg-[#0b0c10] p-4 ring-1 transition hover:bg-[#11131a] ${
                    server.featured
                      ? 'ring-[#ff9f1c]/30'
                      : 'ring-white/[0.07]'
                  }`}
                >
                  <div className="flex h-10 w-10 shrink-0 items-center justify-center rounded-xl bg-white/[0.04]">
                    <img
                      src={server.icon}
                      alt={server.name}
                      className={`h-6 w-6 object-contain ${
                        server.featured ? '' : 'brightness-0 invert opacity-90'
                      }`}
                    />
                  </div>
                  <div className="min-w-0">
                    <div className="truncate text-sm font-semibold text-[#f5f5f7]">
                      {server.name}
                    </div>
                    <div
                      className={`mt-0.5 truncate text-xs ${
                        server.featured ? 'text-[#ff9f1c]' : 'text-zinc-400'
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
            <div className="mb-4 text-xs font-medium tracking-wider text-zinc-500">
              六大网盘直连
            </div>
            <div className="grid grid-cols-2 gap-3 sm:grid-cols-3 lg:grid-cols-6">
              {CLOUD_DRIVES.map((drive) => (
                <div
                  key={drive.name}
                  className="flex flex-col items-center rounded-2xl bg-[#0b0c10] px-3 py-4 text-center ring-1 ring-white/[0.07] transition hover:bg-[#11131a]"
                >
                  <img
                    src={drive.icon}
                    alt={`${drive.name} 图标`}
                    className="h-8 w-8 rounded-lg object-contain"
                  />
                  <div className="mt-3 text-xs font-semibold text-[#f5f5f7] sm:text-[13px]">
                    {drive.name}
                  </div>
                  <div className="mt-0.5 text-[11px] text-zinc-500">
                    {drive.mode}
                  </div>
                </div>
              ))}
            </div>
          </div>

          {/* 3. LAN, Local & Live */}
          <div>
            <div className="mb-4 text-xs font-medium tracking-wider text-zinc-500">
              局域网与直播
            </div>
            <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-4">
              {LAN_AND_LIVE_SOURCES.map((source) => (
                <div
                  key={source.id}
                  className="flex flex-col justify-between rounded-2xl bg-[#0b0c10] p-4 ring-1 ring-white/[0.07] transition hover:bg-[#11131a]"
                >
                  <div>
                    <div className="flex items-center gap-2.5">
                      <span className="flex h-8 w-8 items-center justify-center rounded-lg bg-white/[0.05]">
                        {renderLanIcon(source.id)}
                      </span>
                      <span className="text-sm font-semibold text-[#f5f5f7]">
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
                      className="mt-3 inline-flex cursor-pointer items-center gap-0.5 self-start text-xs font-medium text-[#ff9f1c] transition hover:text-amber-300"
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
          className="mx-auto mt-14 max-w-5xl scroll-mt-24 rounded-2xl bg-gradient-to-br from-[#ff9f1c]/[0.08] via-[#0b0c10] to-[#0b0c10] p-6 ring-1 ring-[#ff9f1c]/25 sm:p-8"
        >
          <div className="flex flex-col justify-between gap-4 sm:flex-row sm:items-center">
            <div>
              <div className="inline-flex items-center gap-1.5 text-xs font-medium text-[#ff9f1c]">
                <Sparkles className="h-3.5 w-3.5" />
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
              className="btn-secondary inline-flex shrink-0 cursor-pointer items-center gap-1 self-start rounded-full px-4 py-2 text-xs font-medium sm:self-center"
            >
              <span>查看接入指南</span>
              <ChevronRight className="h-3.5 w-3.5" />
            </button>
          </div>

          <div className="mt-5 grid gap-5 border-t border-white/[0.07] pt-5 sm:grid-cols-2 lg:grid-cols-4">
            {FNMOV_HIGHLIGHTS.map((item) => (
              <div key={item.title}>
                <div className="text-xs font-semibold text-[#f5f5f7]">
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
