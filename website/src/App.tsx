import { useCallback, useState } from 'react'
import { CapabilitiesSection } from './components/CapabilitiesSection'
import { DevicesSection } from './components/DevicesSection'
import { DownloadSection } from './components/DownloadSection'
import { Footer } from './components/Footer'
import { HelpModal } from './components/HelpModal'
import { HeroPreview } from './components/HeroPreview'
import { Lightbox } from './components/Lightbox'
import { Navbar } from './components/Navbar'
import { SourcesSection } from './components/SourcesSection'
import { useDetectOS } from './hooks/useDetectOS'
import { useLatestRelease } from './hooks/useLatestRelease'
import type { LightboxItem, ModalId } from './types'

export function App() {
  const { version, isLive } = useLatestRelease()
  const detectedOS = useDetectOS()

  const [activeModal, setActiveModal] = useState<ModalId | null>(null)
  const [highlightPulse, setHighlightPulse] = useState(false)
  const [lightboxState, setLightboxState] = useState<{
    items: LightboxItem[]
    index: number
  } | null>(null)

  const handleJumpDownload = useCallback(() => {
    const targetCardId = `download-${detectedOS.platformCard}`
    const cardEl =
      document.getElementById(targetCardId) || document.getElementById('download')
    if (cardEl) {
      cardEl.scrollIntoView({ behavior: 'smooth', block: 'center' })
    }
    setHighlightPulse(false)
    window.requestAnimationFrame(() => {
      setHighlightPulse(true)
    })
    window.setTimeout(() => setHighlightPulse(false), 2800)
  }, [detectedOS.platformCard])

  const handleOpenLightbox = useCallback(
    (items: LightboxItem[], startIndex: number) => {
      setLightboxState({ items, index: startIndex })
    },
    [],
  )

  return (
    <div className="cinema-backdrop min-h-screen text-zinc-100">
      <Navbar
        version={version}
        isLiveVersion={isLive}
        onJumpDownload={handleJumpDownload}
      />

      <main>
        <HeroPreview
          version={version}
          detectedOsLabel={detectedOS.label}
          onJumpDownload={handleJumpDownload}
          onOpenModal={setActiveModal}
          onOpenLightbox={handleOpenLightbox}
        />

        <SourcesSection onOpenModal={setActiveModal} />

        <CapabilitiesSection onOpenLightbox={handleOpenLightbox} />

        <DevicesSection onOpenLightbox={handleOpenLightbox} />

        <DownloadSection
          version={version}
          detectedPlatform={detectedOS.platformCard}
          detectedOsLabel={detectedOS.label}
          highlightPulse={highlightPulse}
          onOpenModal={setActiveModal}
        />
      </main>

      <Footer version={version} onOpenModal={setActiveModal} />

      {lightboxState && (
        <Lightbox
          items={lightboxState.items}
          currentIndex={lightboxState.index}
          onClose={() => setLightboxState(null)}
          onNavigate={(nextIndex) =>
            setLightboxState((prev) => (prev ? { ...prev, index: nextIndex } : null))
          }
        />
      )}

      {activeModal && (
        <HelpModal modalId={activeModal} onClose={() => setActiveModal(null)} />
      )}
    </div>
  )
}

export default App
