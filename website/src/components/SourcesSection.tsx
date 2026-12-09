import {
  ArrowRight,
  BookOpen,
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

interface SourcesSectionProps {
  onOpenModal: (modal: ModalId) => void
}

export function SourcesSection({ onOpenModal }: SourcesSectionProps) {
  const renderLanIcon = (id: string) => {
    switch (id) {
      case 'smb':
        return <HardDrive className="h-5 w-5 text-[#ff9f1c]" />
      case 'webdav':
        return <Globe className="h-5 w-5 text-[#ff9f1c]" />
      case 'local':
        return <FolderOpen className="h-5 w-5 text-[#ff9f1c]" />
      default:
        return <Radio className="h-5 w-5 text-[#ff9f1c]" />
    }
  }

  return (
    <section
      id="sources"
      className="relative scroll-mt-24 border-t border-white/[0.06] py-20 sm:py-28"
    >
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Section Heading */}
        <div className="max-w-3xl">
          <div className="section-eyebrow">
            <Server className="h-3.5 w-3.5" />
            <span>02 · SOURCE ECOSYSTEM</span>
          </div>
          <h2 className="mt-3 text-2xl font-extrabold tracking-tight text-white sm:text-4xl">
            多源片库一站聚合，真实能力绝不虚标
          </h2>
          <p className="mt-3 text-sm leading-relaxed text-zinc-400 sm:text-base">
            同时连接多台主流媒体服务器、飞牛影视、六大网盘与局域网 SMB/NAS，所有片源统一汇聚在同一面智能海报墙之下，跨服搜索与续播一步到位。
          </p>
        </div>

        {/* 1. Mainstream Media Servers */}
        <div className="mt-12">
          <div className="mb-4 flex items-center justify-between">
            <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
              <Server className="h-4.5 w-4.5 text-[#ff9f1c]" />
              <span>主流媒体服务器</span>
            </h3>
            <span className="text-xs text-zinc-500">支持同时挂载多实例与跨服聚合</span>
          </div>

          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {MEDIA_SERVERS.map((server) => {
              const isFeatured = 'featured' in server && server.featured
              return (
                <div
                  key={server.name}
                  className={`rounded-2xl p-5 glass-card-hover ${
                    isFeatured
                      ? 'border border-[#ff9f1c]/40 bg-gradient-to-b from-[#ff9f1c]/[0.12] to-[#0b0d13]/95'
                      : 'glass-card'
                  }`}
                >
                  <div className="flex items-center justify-between gap-3">
                    <div
                      className={`flex h-11 w-11 items-center justify-center rounded-xl border p-2 ${
                        isFeatured
                          ? 'border-[#ff9f1c]/35 bg-[#ff9f1c]/12'
                          : 'border-white/15 bg-white/[0.07]'
                      }`}
                    >
                      <img
                        src={server.icon}
                        alt={server.name}
                        className={`h-7 w-7 object-contain ${
                          isFeatured ? '' : 'brightness-0 invert opacity-95'
                        }`}
                      />
                    </div>
                    <span
                      className={`rounded-full px-2.5 py-0.5 text-[11px] font-semibold ${
                        isFeatured
                          ? 'bg-[#ff9f1c]/20 text-amber-300 border border-[#ff9f1c]/40'
                          : 'bg-white/[0.06] text-zinc-300 border border-white/10'
                      }`}
                    >
                      {server.tag}
                    </span>
                  </div>
                  <h4 className="mt-4 text-base font-bold text-white">{server.name}</h4>
                  <p className="mt-2 text-xs leading-relaxed text-zinc-400">
                    {server.description}
                  </p>
                </div>
              )
            })}
          </div>
        </div>

        {/* 2. Dedicated FnMOV Exclusive Enhancement Zone (#fnmov) */}
        <div
          id="fnmov"
          className="fnmov-card mt-10 scroll-mt-24 rounded-3xl p-6 sm:p-8 lg:p-10"
        >
          <div className="flex flex-col justify-between gap-5 border-b border-[#ff9f1c]/20 pb-6 lg:flex-row lg:items-end">
            <div className="max-w-2xl">
              <div className="inline-flex items-center gap-2 rounded-full border border-[#ff9f1c]/35 bg-[#ff9f1c]/15 px-3 py-1 text-xs font-semibold text-amber-200">
                <Sparkles className="h-3.5 w-3.5 text-[#ff9f1c]" />
                <span>飞牛专区 · FnMOV 深度兼容层</span>
              </div>
              <h3 className="mt-3 text-xl font-extrabold tracking-tight text-white sm:text-3xl">
                飞牛影视（FnMOV）专属增强，零插件直连与 ISO 原盘破局
              </h3>
              <p className="mt-2.5 text-sm leading-relaxed text-zinc-300">
                无需安装服务端插件或额外反代。在添加服务器时选择{' '}
                <strong className="text-white">Jellyfin</strong>{' '}
                并填入飞牛影视地址与账号，只要服务器名称保留{' '}
                <code className="rounded bg-white/10 px-1.5 py-0.5 text-amber-300">
                  FnMOV
                </code>{' '}
                或{' '}
                <code className="rounded bg-white/10 px-1.5 py-0.5 text-amber-300">
                  飞牛
                </code>{' '}
                关键字，DSPLAY 即自动开启全套兼容优化。
              </p>
            </div>

            <div className="flex shrink-0 flex-wrap items-center gap-3">
              <button
                type="button"
                onClick={() => onOpenModal('fnmov')}
                data-testid="fnmov-guide-button"
                className="btn-primary inline-flex cursor-pointer items-center gap-2 rounded-xl px-5 py-3 text-sm font-bold"
              >
                <BookOpen className="h-4 w-4" />
                <span>查看接入指南</span>
                <ArrowRight className="h-4 w-4" />
              </button>
            </div>
          </div>

          <div className="mt-7 grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {FNMOV_HIGHLIGHTS.map((item) => (
              <div
                key={item.step}
                className="rounded-2xl border border-white/[0.08] bg-[#07090f]/80 p-5 transition hover:border-[#ff9f1c]/40"
              >
                <div className="flex items-center justify-between">
                  <span className="font-mono text-xs font-bold text-[#ff9f1c]">
                    FNMOV · {item.step}
                  </span>
                  {item.step === '04' && (
                    <span className="inline-flex items-center gap-1 rounded-full bg-[#ff6b00]/20 px-2 py-0.5 text-[10px] font-semibold text-amber-300">
                      <Disc3 className="h-3 w-3" />
                      v2.27.3 新增强
                    </span>
                  )}
                </div>
                <h4 className="mt-3 text-sm font-bold text-white sm:text-base">
                  {item.title}
                </h4>
                <p className="mt-2 text-xs leading-relaxed text-zinc-400">
                  {item.description}
                </p>
              </div>
            ))}
          </div>
        </div>

        {/* 3. Six Supported Cloud Drives (STRICTLY 6) */}
        <div className="mt-14">
          <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
            <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
              <Cloud className="h-4.5 w-4.5 text-[#ff9f1c]" />
              <span>六大网盘 OAuth 原生挂载</span>
            </h3>
            <span className="text-xs text-zinc-500">
              官方真实支持列表 · 结合 dsplay_stream 引擎多线程直放与无感续期
            </span>
          </div>

          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-3">
            {CLOUD_DRIVES.map((drive) => (
              <div
                key={drive.name}
                className="glass-card glass-card-hover flex items-start gap-4 rounded-2xl p-5"
              >
                <div className="flex h-12 w-12 shrink-0 items-center justify-center rounded-xl border border-white/10 bg-white/[0.04] p-2">
                  <img
                    src={drive.icon}
                    alt={`${drive.name} 图标`}
                    className="h-8 w-8 rounded-md object-contain"
                  />
                </div>
                <div className="min-w-0 flex-1">
                  <div className="flex flex-wrap items-center gap-2">
                    <h4 className="text-sm font-bold text-white sm:text-base">
                      {drive.name}
                    </h4>
                    <span className="rounded-md border border-[#ff9f1c]/25 bg-[#ff9f1c]/10 px-2 py-0.5 text-[11px] font-medium text-amber-300">
                      {drive.mode}
                    </span>
                  </div>
                  <p className="mt-1.5 text-xs leading-relaxed text-zinc-400">
                    {drive.detail}
                  </p>
                </div>
              </div>
            ))}
          </div>
        </div>

        {/* 4. LAN, Local & Live IPTV */}
        <div className="mt-14">
          <div className="mb-4 flex flex-wrap items-center justify-between gap-2">
            <h3 className="flex items-center gap-2 text-base font-bold text-white sm:text-lg">
              <HardDrive className="h-4.5 w-4.5 text-[#ff9f1c]" />
              <span>局域网存储、本地目录与直播</span>
            </h3>
            <span className="text-xs text-zinc-500">NAS 直连 · 零转码延迟 · 直播频道全覆盖</span>
          </div>

          <div className="grid gap-4 sm:grid-cols-2 lg:grid-cols-4">
            {LAN_AND_LIVE_SOURCES.map((source) => (
              <div
                key={source.id}
                className="glass-card glass-card-hover flex flex-col justify-between rounded-2xl p-5"
              >
                <div>
                  <div className="flex items-center justify-between gap-2">
                    <div className="flex h-10 w-10 items-center justify-center rounded-xl border border-[#ff9f1c]/25 bg-[#ff9f1c]/10">
                      {renderLanIcon(source.id)}
                    </div>
                    <span className="rounded-full border border-white/10 bg-white/[0.04] px-2.5 py-0.5 text-[11px] font-medium text-zinc-300">
                      {source.badge}
                    </span>
                  </div>
                  <h4 className="mt-4 text-base font-bold text-white">{source.name}</h4>
                  <p className="mt-2 text-xs leading-relaxed text-zinc-400">
                    {source.description}
                  </p>
                </div>

                {source.hasModal && (
                  <button
                    type="button"
                    onClick={() => onOpenModal('smb')}
                    className="mt-4 inline-flex cursor-pointer items-center gap-1.5 text-xs font-semibold text-amber-300 transition hover:text-amber-200"
                  >
                    <span>查看 SMB 局域网发现与 UNC 指南</span>
                    <ArrowRight className="h-3.5 w-3.5" />
                  </button>
                )}
              </div>
            ))}
          </div>
        </div>
      </div>
    </section>
  )
}
