import { useMemo } from 'react'
import { DOWNLOAD_LINKS } from '../data/content'
import type { DetectedOS, PlatformId } from '../types'

export interface OSDetectionResult {
  os: DetectedOS
  platform: PlatformId
  label: string
  primaryCtaLabel: string
  directDownloadUrl: string | null
}

export function useDetectOS(): OSDetectionResult {
  return useMemo(() => {
    if (typeof navigator === 'undefined') {
      return {
        os: 'windows',
        platform: 'windows',
        label: 'Windows',
        primaryCtaLabel: '下载 Windows 版',
        directDownloadUrl: DOWNLOAD_LINKS.windowsInstaller,
      }
    }

    const ua = navigator.userAgent || ''
    const platform = navigator.platform || ''

    if (/Android/i.test(ua)) {
      return {
        os: 'android',
        platform: 'android',
        label: 'Android / TV',
        primaryCtaLabel: '下载 Android 版',
        directDownloadUrl: DOWNLOAD_LINKS.androidArm64,
      }
    }

    if (
      /iPhone|iPad|iPod/i.test(ua) ||
      (/Macintosh/i.test(ua) &&
        typeof navigator.maxTouchPoints === 'number' &&
        navigator.maxTouchPoints > 1)
    ) {
      return {
        os: 'ios',
        platform: 'ios',
        label: 'iOS / iPadOS',
        primaryCtaLabel: '获取 iOS 安装包',
        directDownloadUrl: null,
      }
    }

    if (/Mac|Darwin/i.test(platform) || /Macintosh/i.test(ua)) {
      return {
        os: 'macos',
        platform: 'macos',
        label: 'macOS',
        primaryCtaLabel: '下载 macOS 版',
        directDownloadUrl: DOWNLOAD_LINKS.macosDmg,
      }
    }

    if (/Linux/i.test(platform) && !/Android/i.test(ua)) {
      return {
        os: 'linux',
        platform: 'linux',
        label: 'Linux',
        primaryCtaLabel: '下载 Linux 版',
        directDownloadUrl: null,
      }
    }

    return {
      os: 'windows',
      platform: 'windows',
      label: 'Windows',
      primaryCtaLabel: '下载 Windows 版',
      directDownloadUrl: DOWNLOAD_LINKS.windowsInstaller,
    }
  }, [])
}
