import { useEffect, useState } from 'react'
import { Download, Github, Menu, X } from 'lucide-react'
import { NAV_LINKS, REPO_URL } from '../data/content'

interface NavbarProps {
  onJumpDownload: () => void
}

export function Navbar({ onJumpDownload }: NavbarProps) {
  const [mobileOpen, setMobileOpen] = useState(false)
  const [scrolled, setScrolled] = useState(false)

  useEffect(() => {
    const onScroll = () => setScrolled(window.scrollY > 12)
    onScroll()
    window.addEventListener('scroll', onScroll, { passive: true })
    return () => window.removeEventListener('scroll', onScroll)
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
      className={`fixed inset-x-0 top-0 z-40 transition-colors duration-300 ${
        scrolled
          ? 'nav-blur border-b border-white/[0.08]'
          : 'bg-black/40 backdrop-blur-md border-b border-transparent'
      }`}
    >
      <div className="mx-auto flex h-14 max-w-6xl items-center justify-between px-4 sm:px-6 lg:px-8">
        {/* Brand */}
        <a
          href="#top"
          className="flex items-center gap-2.5 focus:outline-none"
          aria-label="DSplay 返回顶部"
        >
          <img
            src="./assets/dsplay.png"
            alt="DSplay Logo"
            width={28}
            height={28}
            className="h-7 w-7 rounded-md object-contain"
          />
          <span className="text-[15px] font-semibold tracking-tight text-[#f5f5f7]">
            DSplay
          </span>
        </a>

        {/* Desktop Anchor Navigation */}
        <nav aria-label="主导航" className="hidden items-center gap-7 md:flex">
          {NAV_LINKS.map((item) => (
            <a
              key={item.href}
              href={item.href}
              className="text-[13px] font-medium text-zinc-400 transition-colors hover:text-white"
            >
              {item.label}
            </a>
          ))}
        </nav>

        {/* Desktop Actions */}
        <div className="hidden items-center gap-5 md:flex">
          <a
            href="/login"
            className="text-[13px] font-medium text-zinc-400 transition-colors hover:text-white"
          >
            登录
          </a>
          <a
            href={REPO_URL}
            target="_blank"
            rel="noopener noreferrer"
            className="inline-flex items-center gap-1.5 text-[13px] font-medium text-zinc-400 transition-colors hover:text-white"
          >
            <Github className="h-3.5 w-3.5" />
            <span>GitHub</span>
          </a>
          <button
            type="button"
            onClick={handleDownloadClick}
            className="btn-primary inline-flex cursor-pointer items-center gap-1.5 rounded-full px-3.5 py-1.5 text-xs font-semibold"
          >
            <Download className="h-3.5 w-3.5" />
            <span>下载</span>
          </button>
        </div>

        {/* Mobile Actions */}
        <div className="flex items-center gap-2.5 md:hidden">
          <button
            type="button"
            onClick={handleDownloadClick}
            className="btn-primary inline-flex cursor-pointer items-center gap-1 rounded-full px-3 py-1 text-xs font-semibold"
          >
            <Download className="h-3 w-3" />
            <span>下载</span>
          </button>
          <button
            type="button"
            onClick={() => setMobileOpen((prev) => !prev)}
            aria-label={mobileOpen ? '关闭导航菜单' : '打开导航菜单'}
            aria-expanded={mobileOpen}
            className="inline-flex h-8 w-8 cursor-pointer items-center justify-center rounded-full border border-white/10 bg-white/[0.05] text-zinc-300 transition hover:text-white"
          >
            {mobileOpen ? <X className="h-4 w-4" /> : <Menu className="h-4 w-4" />}
          </button>
        </div>
      </div>

      {/* Mobile Drawer */}
      {mobileOpen && (
        <div className="border-t border-white/[0.08] bg-black/95 px-4 pb-5 pt-3 backdrop-blur-xl md:hidden">
          <nav aria-label="移动端导航" className="flex flex-col gap-1">
            {NAV_LINKS.map((item) => (
              <a
                key={item.href}
                href={item.href}
                onClick={() => setMobileOpen(false)}
                className="rounded-xl px-3 py-2.5 text-sm font-medium text-zinc-300 transition hover:bg-white/[0.06] hover:text-white"
              >
                {item.label}
              </a>
            ))}
          </nav>

          <div className="mt-3 grid grid-cols-2 gap-2.5 border-t border-white/[0.08] pt-3">
            <a
              href="/login"
              onClick={() => setMobileOpen(false)}
              className="btn-secondary inline-flex items-center justify-center rounded-full px-3 py-2 text-xs font-medium"
            >
              登录
            </a>
            <a
              href={REPO_URL}
              target="_blank"
              rel="noopener noreferrer"
              onClick={() => setMobileOpen(false)}
              className="btn-secondary inline-flex items-center justify-center gap-1.5 rounded-full px-3 py-2 text-xs font-medium"
            >
              <Github className="h-3.5 w-3.5" />
              <span>GitHub</span>
            </a>
          </div>
        </div>
      )}
    </header>
  )
}
