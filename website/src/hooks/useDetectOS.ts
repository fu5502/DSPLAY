import { useMemo } from 'react'
import type { DetectedOS, PlatformId } from '../types'

interface OSDetectionResult {
  os: DetectedOS
  platformCard: PlatformId
  label: string
  ctaLabel: string
}

export function useDetectOS(): OSDetectionResult {
  return useMemo(() => {
    if (typeof navigator === 'undefined') {
      return {
        os: 'windows',
        platformCard: 'windows',
        label: 'Windows',
        ctaLabel: '立即下载客户端',
      }
    }

    const ua = navigator.userAgent || ''
    const platform = navigator.platform || ''

    if (/Android/i.test(ua)) {
      return {
        os: 'android',
        platformCard: 'android',
        label: 'Android / TV',
        ctaLabel: '立即下载 Android 客户端',
      }
    }

    if (
      /iPhone|iPad|iPod/i.test(ua) ||
      (/Macintosh/i.test(ua) && typeof navigator.maxTouchPoints === 'number' && navigator.maxTouchPoints > 1)
    ) {
      return {
        os: 'ios',
        platformCard: 'ios',
        label: 'iOS / iPadOS',
        ctaLabel: '获取 iOS / iPadOS 客户端',
      }
    }

    if (/Mac|Darwin/i.test(platform) || /Macintosh/i.test(ua)) {
      return {
        os: 'macos',
        platformCard: 'desktop-source',
        label: 'macOS',
        ctaLabel: '查看 macOS 获取方式',
      }
    }

    if (/Linux/i.test(platform) && !/Android/i.test(ua)) {
      return {
        os: 'linux',
        platformCard: 'desktop-source',
        label: 'Linux',
        ctaLabel: '查看 Linux 构建指南',
      }
    }

    return {
      os: 'windows',
      platformCard: 'windows',
      label: 'Windows',
      ctaLabel: '立即下载 Windows 客户端',
    }
  }, [])
}
