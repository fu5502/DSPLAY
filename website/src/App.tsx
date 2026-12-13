import { useCallback, useState } from 'react'
import { CapabilitiesSection } from './components/CapabilitiesSection'
import { DownloadSection } from './components/DownloadSection'
import { Footer } from './components/Footer'
import { HelpModal } from './components/HelpModal'
import { HeroPreview } from './components/HeroPreview'
import { Lightbox } from './components/Lightbox'
import { Navbar } from './components/Navbar'
import { SourcesSection } from './components/SourcesSection'
import { useDetectOS } from './hooks/useDetectOS'
import { useLatestRelease } from './hooks/useLatestRelease'
import type { LightboxItem, ModalId, PlatformId } from './types'

export function App() {
  const { version, isLive } = useLatestRelease()
  const detectedOS = useDetectOS()

  const [selectedPlatform, setSelectedPlatform] = useState<PlatformId>(detectedOS.platform)
  const [activeModal, setActiveModal] = useState<ModalId | null>(null)
  const [lightboxState, setLightboxState] = useState<{
    items: LightboxItem[]
    index: number
  } | null>(null)

  const handleJumpDownload = useCallback(
    (platform?: PlatformId) => {
      setSelectedPlatform(platform ?? detectedOS.platform)
      const downloadEl = document.getElementById('download')
      if (downloadEl) {
        downloadEl.scrollIntoView({ behavior: 'smooth', block: 'center' })
      }
    },
    [detectedOS.platform],
  )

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
        onJumpDownload={() => handleJumpDownload()}
      />

      <main>
        <HeroPreview
          version={version}
          detectedOS={detectedOS}
          onJumpDownload={handleJumpDownload}
          onOpenModal={setActiveModal}
          onOpenLightbox={handleOpenLightbox}
        />

        <SourcesSection onOpenModal={setActiveModal} />

        <CapabilitiesSection onOpenLightbox={handleOpenLightbox} />

        <DownloadSection
          version={version}
          selectedPlatform={selectedPlatform}
          detectedPlatform={detectedOS.platform}
          onSelectPlatform={setSelectedPlatform}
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
