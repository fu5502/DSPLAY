import { useEffect, useState } from 'react'

export const FALLBACK_VERSION = 'v2.27.17'
const RELEASE_API_URL = 'https://api.github.com/repos/fu5502/DSPLAY/releases/latest'
const CACHE_KEY = 'dsplay_latest_release_v1'
const CACHE_TTL_MS = 1000 * 60 * 15

interface ReleaseState {
  version: string
  isLive: boolean
  publishedAt: string | null
}

export function useLatestRelease(): ReleaseState {
  const [state, setState] = useState<ReleaseState>(() => {
    try {
      const raw = sessionStorage.getItem(CACHE_KEY)
      if (raw) {
        const parsed = JSON.parse(raw) as {
          version?: string
          publishedAt?: string | null
          fetchedAt?: number
        }
        if (
          parsed.version &&
          parsed.fetchedAt &&
          Date.now() - parsed.fetchedAt < CACHE_TTL_MS
        ) {
          return {
            version: parsed.version,
            isLive: true,
            publishedAt: parsed.publishedAt ?? null,
          }
        }
      }
    } catch {
      // Ignore storage access failures in private browsing
    }
    return {
      version: FALLBACK_VERSION,
      isLive: false,
      publishedAt: null,
    }
  })

  useEffect(() => {
    let cancelled = false
    const controller = new AbortController()
    const timer = window.setTimeout(() => controller.abort(), 5000)

    fetch(RELEASE_API_URL, {
      headers: {
        Accept: 'application/vnd.github+json',
      },
      signal: controller.signal,
    })
      .then((res) => {
        if (!res.ok) {
          throw new Error(`status_${res.status}`)
        }
        return res.json() as Promise<{ tag_name?: string; published_at?: string }>
      })
      .then((data) => {
        if (cancelled) return
        const tag = typeof data.tag_name === 'string' ? data.tag_name.trim() : ''
        if (!tag) return
        const normalized = tag.startsWith('v') ? tag : `v${tag}`
        const publishedAt = typeof data.published_at === 'string' ? data.published_at : null
        setState({
          version: normalized,
          isLive: true,
          publishedAt,
        })
        try {
          sessionStorage.setItem(
            CACHE_KEY,
            JSON.stringify({
              version: normalized,
              publishedAt,
              fetchedAt: Date.now(),
            }),
          )
        } catch {
          // Ignore storage quota/access issues
        }
      })
      .catch(() => {
        // Silently fall back to FALLBACK_VERSION when offline, rate-limited, or blocked
      })
      .finally(() => {
        window.clearTimeout(timer)
      })

    return () => {
      cancelled = true
      window.clearTimeout(timer)
      controller.abort()
    }
  }, [])

  return state
}
