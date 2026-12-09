export type ModalId = 'fnmov' | 'ios' | 'tv' | 'smb' | 'legal'

export type PlatformId = 'windows' | 'android' | 'ios' | 'desktop-source'

export type DetectedOS = 'windows' | 'android' | 'ios' | 'macos' | 'linux'

export interface LightboxItem {
  src: string
  alt: string
  title: string
  subtitle: string
  badge?: string
}

export interface PreviewTabItem {
  id: string
  label: string
  shortLabel: string
  windowTitle: string
  badge: string
  title: string
  description: string
  highlights: string[]
  image: string
}

export interface DeviceModeItem {
  id: 'desktop' | 'pad' | 'phone' | 'tv'
  label: string
  tagline: string
  summary: string
  inputMode: string
  highlights: string[]
  image: string
  imageAlt: string
}
