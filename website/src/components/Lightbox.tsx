import { useEffect } from 'react'
import { ChevronLeft, ChevronRight, X } from 'lucide-react'
import type { LightboxItem } from '../types'

interface LightboxProps {
  items: LightboxItem[]
  currentIndex: number
  onClose: () => void
  onNavigate: (nextIndex: number) => void
}

export function Lightbox({
  items,
  currentIndex,
  onClose,
  onNavigate,
}: LightboxProps) {
  const current = items[currentIndex]

  useEffect(() => {
    const prevOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'

    const onKeyDown = (e: KeyboardEvent) => {
      if (e.key === 'Escape') {
        onClose()
      } else if (e.key === 'ArrowRight' && items.length > 1) {
        onNavigate((currentIndex + 1) % items.length)
      } else if (e.key === 'ArrowLeft' && items.length > 1) {
        onNavigate((currentIndex - 1 + items.length) % items.length)
      }
    }

    window.addEventListener('keydown', onKeyDown)
    return () => {
      document.body.style.overflow = prevOverflow
      window.removeEventListener('keydown', onKeyDown)
    }
  }, [currentIndex, items.length, onClose, onNavigate])

  if (!current) return null

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={`高清图片预览：${current.title}`}
      data-testid="lightbox-overlay"
      className="animate-modal-backdrop fixed inset-0 z-50 flex items-center justify-center bg-black/90 p-4 backdrop-blur-xl sm:p-8"
      onClick={onClose}
    >
      <div
        className="animate-modal-panel relative flex max-h-[92vh] w-full max-w-6xl flex-col overflow-hidden rounded-2xl border border-white/15 bg-[#090b10] shadow-2xl"
        onClick={(e) => e.stopPropagation()}
      >
        {/* Top bar */}
        <div className="flex items-center justify-between gap-4 border-b border-white/[0.08] bg-[#0e1118] px-4 py-3 sm:px-6">
          <div className="min-w-0">
            <div className="flex flex-wrap items-center gap-2">
              <h3 className="truncate text-sm font-bold text-white sm:text-base">
                {current.title}
              </h3>
              {current.badge && (
                <span className="rounded-full border border-[#ff9f1c]/35 bg-[#ff9f1c]/12 px-2.5 py-0.5 text-[11px] font-semibold text-amber-300">
                  {current.badge}
                </span>
              )}
            </div>
            <p className="mt-0.5 truncate text-xs text-zinc-400">
              {current.subtitle}
            </p>
          </div>

          <div className="flex shrink-0 items-center gap-2">
            {items.length > 1 && (
              <span className="hidden font-mono text-xs text-zinc-400 sm:inline">
                {currentIndex + 1} / {items.length}
              </span>
            )}
            <button
              type="button"
              data-testid="lightbox-close"
              onClick={onClose}
              aria-label="关闭灯箱"
              className="inline-flex h-9 w-9 cursor-pointer items-center justify-center rounded-xl border border-white/15 bg-white/[0.06] text-zinc-200 transition hover:border-[#ff9f1c]/50 hover:bg-white/10 hover:text-white"
            >
              <X className="h-5 w-5" />
            </button>
          </div>
        </div>

        {/* Image Stage */}
        <div className="relative flex flex-1 items-center justify-center overflow-hidden bg-[#050608] p-2 sm:p-4">
          <img
            src={current.src}
            alt={current.alt}
            className="max-h-[72vh] w-auto max-w-full rounded-xl object-contain"
          />

          {items.length > 1 && (
            <>
              <button
                type="button"
                onClick={() =>
                  onNavigate((currentIndex - 1 + items.length) % items.length)
                }
                aria-label="上一张预览"
                className="absolute left-3 top-1/2 inline-flex h-10 w-10 -translate-y-1/2 cursor-pointer items-center justify-center rounded-full border border-white/15 bg-black/70 text-white backdrop-blur-md transition hover:border-[#ff9f1c]/60 hover:bg-black/90"
              >
                <ChevronLeft className="h-5 w-5" />
              </button>
              <button
                type="button"
                onClick={() => onNavigate((currentIndex + 1) % items.length)}
                aria-label="下一张预览"
                className="absolute right-3 top-1/2 inline-flex h-10 w-10 -translate-y-1/2 cursor-pointer items-center justify-center rounded-full border border-white/15 bg-black/70 text-white backdrop-blur-md transition hover:border-[#ff9f1c]/60 hover:bg-black/90"
              >
                <ChevronRight className="h-5 w-5" />
              </button>
            </>
          )}
        </div>

        {/* Bottom hint */}
        <div className="flex items-center justify-between border-t border-white/[0.07] bg-[#0b0e15] px-5 py-2.5 text-[11px] text-zinc-500">
          <span>按 Esc 键或点击遮罩区域即可关闭</span>
          {items.length > 1 && <span>支持方向键 ← / → 切换</span>}
        </div>
      </div>
    </div>
  )
}
