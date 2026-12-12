import {
  BookOpen,
  Bug,
  Github,
  HardDrive,
  Scale,
  ShieldCheck,
  Smartphone,
  Tv,
} from 'lucide-react'
import { ISSUES_URL, REPO_URL } from '../data/content'
import type { ModalId } from '../types'

interface FooterProps {
  version: string
  onOpenModal: (modal: ModalId) => void
}

const HELP_BUTTONS: { id: ModalId; label: string }[] = [
  { id: 'fnmov', label: '飞牛影视接入指南' },
  { id: 'ios', label: 'iOS 重签说明' },
  { id: 'tv', label: 'TV 安装教程' },
  { id: 'smb', label: 'SMB 局域网发现' },
  { id: 'legal', label: '免责声明与隐私说明' },
]

export function Footer({ version, onOpenModal }: FooterProps) {
  const renderHelpIcon = (id: ModalId) => {
    switch (id) {
      case 'fnmov':
        return <BookOpen className="h-3.5 w-3.5 text-[#ff9f1c]" />
      case 'ios':
        return <Smartphone className="h-3.5 w-3.5 text-[#ff9f1c]" />
      case 'tv':
        return <Tv className="h-3.5 w-3.5 text-[#ff9f1c]" />
      case 'smb':
        return <HardDrive className="h-3.5 w-3.5 text-[#ff9f1c]" />
      default:
        return <ShieldCheck className="h-3.5 w-3.5 text-[#ff9f1c]" />
    }
  }

  return (
    <footer className="relative border-t border-white/[0.08] bg-[#040507] pb-14 pt-16">
      <div className="mx-auto max-w-7xl px-4 sm:px-6 lg:px-8">
        {/* Open Source Compliance & Trademark Statement */}
        <div className="glass-card rounded-3xl p-6 sm:p-8">
          <div className="flex flex-col gap-5 lg:flex-row lg:items-start lg:justify-between">
            <div className="max-w-3xl">
              <div className="inline-flex items-center gap-2 text-xs font-semibold uppercase tracking-widest text-amber-300">
                <Scale className="h-4 w-4 text-[#ff9f1c]" />
                <span>GPL-3.0 开源协议与商标合规声明</span>
              </div>
              <h3 className="mt-2.5 text-lg font-bold text-white">
                基于 Plezy 与 TTPlay 二次开发与致谢
              </h3>
              <p className="mt-2.5 text-xs leading-relaxed text-zinc-400 sm:text-sm">
                DSplay 基于开源项目 Plezy 与 TTPlay 进行二次开发，由本项目维护者独立开发与维护，拥有独立的应用名称、图标徽标、URL
                Scheme（
                <code className="rounded bg-white/10 px-1.5 py-0.5 text-zinc-200">
                  dsplay://
                </code>
                ）、自托管服务端与发布体系。
                <strong className="text-zinc-200">
                  DSplay 为独立衍生版本，与上游项目无隶属或官方背书关系。
                </strong>
                源码遵循 GNU General Public License v3.0（GPL-3.0）协议开源，该协议仅涵盖源码本身，不涵盖上游项目名称与徽标；再次分发请同时遵守
                GPL-3.0 与仓库内 TRADEMARKS.md 规范。
              </p>
            </div>

            <div className="flex shrink-0 flex-wrap gap-2.5">
              <a
                href={REPO_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="btn-secondary inline-flex items-center gap-2 rounded-xl px-4 py-2.5 text-xs font-semibold sm:text-sm"
              >
                <Github className="h-4 w-4" />
                <span>GitHub</span>
              </a>
              <a
                href={ISSUES_URL}
                target="_blank"
                rel="noopener noreferrer"
                className="btn-secondary inline-flex items-center gap-2 rounded-xl px-4 py-2.5 text-xs font-semibold sm:text-sm"
              >
                <Bug className="h-4 w-4 text-[#ff9f1c]" />
                <span>Issues</span>
              </a>
            </div>
          </div>

          {/* 5 Practical Help Guide Triggers */}
          <div className="mt-6 border-t border-white/[0.07] pt-5">
            <div className="mb-3 text-xs font-semibold text-zinc-400">
              实用帮助文档与接入指引（站内查阅）
            </div>
            <div className="flex flex-wrap gap-2.5">
              {HELP_BUTTONS.map((btn) => (
                <button
                  key={btn.id}
                  type="button"
                  data-testid={`help-trigger-${btn.id}`}
                  onClick={() => onOpenModal(btn.id)}
                  className="inline-flex cursor-pointer items-center gap-2 rounded-xl border border-white/10 bg-white/[0.04] px-3.5 py-2 text-xs font-medium text-zinc-200 transition hover:border-[#ff9f1c]/45 hover:bg-[#ff9f1c]/10 hover:text-white"
                >
                  {renderHelpIcon(btn.id)}
                  <span>{btn.label}</span>
                </button>
              ))}
            </div>
          </div>
        </div>

        {/* Clean Bottom Bar */}
        <div className="mt-10 flex flex-col items-center justify-between gap-4 border-t border-white/[0.06] pt-6 text-xs text-zinc-500 sm:flex-row">
          <div className="flex items-center gap-2.5">
            <img
              src="./assets/dsplay.png"
              alt="DSplay"
              width={22}
              height={22}
              className="h-5.5 w-5.5 object-contain"
            />
            <span className="font-semibold text-zinc-300">DSplay</span>
            <span>·</span>
            <span>{version}</span>
            <span>·</span>
            <span>GPL-3.0 Open Source</span>
          </div>

          <div className="flex items-center gap-5">
            <a
              href={REPO_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="transition hover:text-amber-300"
            >
              GitHub
            </a>
            <a
              href={ISSUES_URL}
              target="_blank"
              rel="noopener noreferrer"
              className="transition hover:text-amber-300"
            >
              Issues
            </a>
          </div>
        </div>
      </div>
    </footer>
  )
}
