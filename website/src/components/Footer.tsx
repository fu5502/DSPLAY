import { ISSUES_URL, RELEASES_URL, REPO_URL } from '../data/content'
import type { ModalId } from '../types'

interface FooterProps {
  version: string
  onOpenModal: (modal: ModalId) => void
}

const HELP_BUTTONS: { id: ModalId; label: string }[] = [
  { id: 'fnmov', label: '飞牛影视接入' },
  { id: 'ios', label: 'iOS 重签说明' },
  { id: 'tv', label: 'TV 安装教程' },
  { id: 'smb', label: 'SMB 局域网发现' },
  { id: 'legal', label: '免责声明与隐私' },
]

export function Footer({ version, onOpenModal }: FooterProps) {
  return (
    <footer className="border-t border-white/[0.08] bg-[#040507] py-14">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Top Row: Brand & Attribution + Core Links */}
        <div className="flex flex-col justify-between gap-6 md:flex-row md:items-start">
          <div className="max-w-2xl">
            <div className="flex items-center gap-2.5">
              <img
                src="./assets/dsplay.png"
                alt="DSplay"
                width={22}
                height={22}
                className="h-5.5 w-5.5 rounded object-contain"
              />
              <span className="text-sm font-bold tracking-tight text-white">
                DS<span className="text-gradient-brand">PLAY</span>
              </span>
            </div>
            <p className="mt-3 text-xs leading-relaxed text-zinc-500">
              基于 Plezy 与 TTPlay 独立二次开发，无上游隶属或官方背书；遵循 GPL-3.0 开源协议，许可仅涵盖源码本身，不涵盖上游项目名称与徽标。
            </p>
          </div>

          <div className="flex flex-wrap items-center gap-5 text-xs font-medium text-zinc-400">
            <a href="/login" className="transition-colors hover:text-amber-300">
              登录
            </a>
            <a
              href={REPO_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="transition-colors hover:text-amber-300"
            >
              GitHub
            </a>
            <a
              href={RELEASES_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="transition-colors hover:text-amber-300"
            >
              Releases
            </a>
            <a
              href={ISSUES_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="transition-colors hover:text-amber-300"
            >
              Issues
            </a>
          </div>
        </div>

        {/* Middle Row: 5 Practical Help Guide Triggers */}
        <div className="mt-8 flex flex-wrap items-center gap-x-6 gap-y-2 border-t border-white/[0.06] pt-6">
          {HELP_BUTTONS.map((btn) => (
            <button
              key={btn.id}
              type="button"
              data-testid={`help-trigger-${btn.id}`}
              onClick={() => onOpenModal(btn.id)}
              className="cursor-pointer text-xs text-zinc-400 transition-colors hover:text-amber-300"
            >
              {btn.label}
            </button>
          ))}
        </div>

        {/* Bottom Row */}
        <div className="mt-6 flex flex-wrap items-center gap-2 text-xs text-zinc-500">
          <span className="font-semibold text-zinc-300">DSplay</span>
          <span>·</span>
          <span className="tabular-nums">{version}</span>
          <span>·</span>
          <span>GPL-3.0 Open Source</span>
        </div>
      </div>
    </footer>
  )
}
