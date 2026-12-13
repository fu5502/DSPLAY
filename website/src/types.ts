export type ModalId = 'fnmov' | 'ios' | 'tv' | 'smb' | 'legal'

export type PlatformId = 'windows' | 'macos' | 'android' | 'ios' | 'linux'

export type DetectedOS = PlatformId

export type LinuxArch = 'x64' | 'arm64'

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
  title: string
  caption: string
  image: string
  fit?: 'cover' | 'contain'
}

export interface DeviceSummaryItem {
  id: 'desktop' | 'pad' | 'phone' | 'tv'
  label: string
  summary: string
}
