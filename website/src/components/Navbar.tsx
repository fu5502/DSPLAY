import { useEffect, useState } from 'react'
import { Download, Github, LogIn, Menu, Sparkles, X } from 'lucide-react'
import { NAV_LINKS, REPO_URL } from '../data/content'

interface NavbarProps {
  version: string
  isLiveVersion: boolean
  onJumpDownload: () => void
}

const SPY_IDS = ['preview', 'sources', 'fnmov', 'capabilities', 'download'] as const

export function Navbar({ version, isLiveVersion, onJumpDownload }: NavbarProps) {
  const [mobileOpen, setMobileOpen] = useState(false)
  const [scrolled, setScrolled] = useState(false)
  const [scrollProgress, setScrollProgress] = useState(0)
  const [activeSection, setActiveSection] = useState<string>('')

  useEffect(() => {
    let rafId = 0

    const updateScrollState = () => {
      rafId = 0
      const y = window.scrollY
      setScrolled(y > 18)

      const docHeight = document.documentElement.scrollHeight - window.innerHeight
      setScrollProgress(docHeight > 0 ? Math.min(1, Math.max(0, y / docHeight)) : 0)

      if (y < 40) {
        setActiveSection('')
        return
      }

      let current = ''
      for (const id of SPY_IDS) {
        const el = document.getElementById(id)
        if (el && el.getBoundingClientRect().top <= 160) {
          current = `#${id}`
        }
      }
      setActiveSection(current)
    }

    const onScroll = () => {
      if (!rafId) {
        rafId = window.requestAnimationFrame(updateScrollState)
      }
    }

    updateScrollState()
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => {
      window.removeEventListener('scroll', onScroll)
      if (rafId) window.cancelAnimationFrame(rafId)
    }
  }, [])

  useEffect(() => {
    if (!mobileOpen) return
    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') setMobileOpen(false)
    }
    window.addEventListener('keydown', onKeyDown)
    return () => window.removeEventListener('keydown', onKeyDown)
  }, [mobileOpen])

  const handleDownloadClick = () => {
    setMobileOpen(false)
    onJumpDownload()
  }

  return (
    <header
      className={`fixed inset-x-0 top-0 z-40 transition-all duration-300 ${
        scrolled
          ? 'glass-nav shadow-[0_12px_36px_-18px_rgba(0,0,0,0.9)]'
          : 'bg-[#050608]/55 backdrop-blur-md border-b border-white/[0.04]'
      }`}
    >
      <div className="mx-auto flex h-16 max-w-7xl items-center justify-between px-4 sm:px-6 lg:px-8">
        {/* Brand + Dynamic Version Badge */}
        <div className="flex items-center gap-3">
          <a
            href="#top"
            className="group flex items-center gap-2.5 focus:outline-none"
            aria-label="DSplay 返回顶部"
          >
            <img
              src="./assets/dsplay.png"
              alt="DSplay Logo"
              width={32}
              height={32}
              className="h-8 w-8 rounded-lg object-contain transition-transform duration-200 group-hover:scale-105"
            />
            <span className="text-lg font-bold tracking-tight text-white">
              DS<span className="text-gradient-brand">PLAY</span>
            </span>
          </a>

          <a
            href="#download"
            data-testid="version-badge"
            title={isLiveVersion ? '实时同步自 GitHub Releases' : '当前稳定版本'}
            className="inline-flex items-center gap-1.5 rounded-full border border-[#ff9f1c]/30 bg-[#ff9f1c]/10 px-2.5 py-0.5 text-xs font-semibold tabular-nums text-amber-300 transition hover:border-[#ff9f1c]/60 hover:bg-[#ff9f1c]/15"
          >
            <span className="relative flex h-2 w-2 items-center justify-center">
              {isLiveVersion && (
                <span className="absolute inline-flex h-full w-full animate-ping rounded-full bg-emerald-400 opacity-75" />
              )}
              <span
                className={`relative inline-flex h-1.5 w-1.5 rounded-full ${
                  isLiveVersion ? 'bg-emerald-400' : 'bg-[#ff9f1c]'
                }`}
              />
            </span>
            <span>{version}</span>
          </a>
        </div>

        {/* Desktop Anchor Navigation with Scroll-Spy */}
        <nav aria-label="主导航" className="hidden items-center gap-1 lg:flex">
          {NAV_LINKS.map((item) => {
            const isActive = activeSection === item.href
            const isFnmov = item.href === '#fnmov'
            return (
              <a
                key={item.href}
                href={item.href}
                className={`rounded-lg px-3.5 py-2 text-sm font-medium transition ${
                  isFnmov
                    ? isActive
                      ? 'bg-[#ff9f1c]/16 text-amber-200'
                      : 'text-amber-300/90 hover:bg-[#ff9f1c]/10 hover:text-amber-200'
                    : isActive
                      ? 'bg-white/[0.08] text-white'
                      : 'text-zinc-300 hover:bg-white/[0.06] hover:text-white'
                }`}
              >
                {isFnmov && (
                  <Sparkles className="mr-1.5 inline-block h-3.5 w-3.5 text-[#ff9f1c]" />
                )}
                {item.label}
              </a>
            )
          })}
        </nav>

        {/* Desktop Actions */}
        <div className="hidden items-center gap-2.5 lg:flex">
          <a
            href="/login"
            className="btn-secondary inline-flex items-center gap-2 rounded-xl px-3.5 py-2 text-sm font-medium"
          >
            <LogIn className="h-4 w-4" />
            <span>登录</span>
          </a>
          <a
            href={REPO_URL}
            target="_blank"
            rel="noopener noreferrer"
            className="btn-secondary inline-flex items-center gap-2 rounded-xl px-3.5 py-2 text-sm font-medium"
          >
            <Github className="h-4 w-4" />
            <span>GitHub</span>
          </a>
          <button
            type="button"
            onClick={handleDownloadClick}
            className="btn-primary inline-flex cursor-pointer items-center gap-2 rounded-xl px-4 py-2 text-sm font-semibold"
          >
            <Download className="h-4 w-4" />
            <span>获取客户端</span>
          </button>
        </div>

        {/* Mobile Actions */}
        <div className="flex items-center gap-2 lg:hidden">
          <button
            type="button"
            onClick={handleDownloadClick}
            className="btn-primary inline-flex cursor-pointer items-center gap-1.5 rounded-lg px-3 py-1.5 text-xs font-semibold"
          >
            <Download className="h-3.5 w-3.5" />
            <span>获取客户端</span>
          </button>
          <button
            type="button"
            onClick={() => setMobileOpen((prev) => !prev)}
            aria-label={mobileOpen ? '关闭导航菜单' : '打开导航菜单'}
            aria-expanded={mobileOpen}
            className="inline-flex h-9 w-9 cursor-pointer items-center justify-center rounded-lg border border-white/10 bg-white/[0.05] text-zinc-200 transition hover:border-[#ff9f1c]/40 hover:text-white"
          >
            {mobileOpen ? <X className="h-5 w-5" /> : <Menu className="h-5 w-5" />}
          </button>
        </div>
      </div>

      {/* Scroll Progress Beam */}
      <div
        aria-hidden="true"
        style={{
          transform: `scaleX(${scrollProgress})`,
          opacity: scrolled ? 1 : 0,
        }}
        className="pointer-events-none absolute inset-x-0 bottom-0 h-[2px] origin-left bg-gradient-to-r from-[#ff9f1c]/40 via-[#ffad33] to-[#ff6b00] shadow-[0_0_12px_rgba(255,159,28,0.65)] transition-opacity duration-300"
      />

      {/* Mobile Drawer */}
      {mobileOpen && (
        <div className="animate-panel-enter border-t border-white/[0.08] bg-[#07090e]/95 px-4 pb-5 pt-3 backdrop-blur-xl lg:hidden">
          <nav aria-label="移动端导航" className="flex flex-col gap-1">
            {NAV_LINKS.map((item) => (
              <a
                key={item.href}
                href={item.href}
                onClick={() => setMobileOpen(false)}
                className={`flex items-center justify-between rounded-xl px-3.5 py-3 text-sm font-medium transition hover:bg-white/[0.06] ${
                  item.href === '#fnmov' ? 'text-amber-300' : 'text-zinc-200 hover:text-white'
                }`}
              >
                <span className="flex items-center gap-2">
                  {item.href === '#fnmov' && (
                    <Sparkles className="h-4 w-4 text-[#ff9f1c]" />
                  )}
                  {item.label}
                </span>
                <span className="text-xs text-zinc-500">跳转</span>
              </a>
            ))}
          </nav>

          <div className="mt-3 grid grid-cols-3 gap-2.5 border-t border-white/[0.08] pt-3">
            <a
              href="/login"
              onClick={() => setMobileOpen(false)}
              className="btn-secondary inline-flex items-center justify-center gap-1.5 rounded-xl px-2.5 py-2.5 text-xs font-medium"
            >
              <LogIn className="h-4 w-4" />
              <span>登录</span>
            </a>
            <a
              href={REPO_URL}
              target="_blank"
              rel="noopener noreferrer"
              onClick={() => setMobileOpen(false)}
              className="btn-secondary inline-flex items-center justify-center gap-1.5 rounded-xl px-2.5 py-2.5 text-xs font-medium"
            >
              <Github className="h-4 w-4" />
              <span>GitHub</span>
            </a>
            <button
              type="button"
              onClick={handleDownloadClick}
              className="btn-primary inline-flex cursor-pointer items-center justify-center gap-1.5 rounded-xl px-2.5 py-2.5 text-xs font-semibold"
            >
              <Download className="h-4 w-4" />
              <span>立即下载</span>
            </button>
          </div>
        </div>
      )}
    </header>
  )
}
