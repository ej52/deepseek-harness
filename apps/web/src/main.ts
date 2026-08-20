/**
 * Web application entry: thin bootstrap over the shell library. Everything —
 * module-table seeding, the boot page, and the UI-renderer handoff — lives
 * in @deepseek-ai/dsh-client-web; this file only finds the mount point.
 */
import { AppWebEntry } from '@deepseek-ai/dsh-client-web'

// crypto.randomUUID exists only in secure contexts (HTTPS or localhost). A
// plain-HTTP LAN origin (http://192.168.x.x:3080) gets a standards-shaped
// fallback so client code that mints ids keeps working; no-op under HTTPS.
// Installed before any app code runs: this entry module evaluates first.
if (typeof globalThis.crypto === 'object' && typeof globalThis.crypto.randomUUID !== 'function') {
  try {
    globalThis.crypto.randomUUID = (() =>
      'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g, (c) => {
        const r = (Math.random() * 16) | 0
        const v = c === 'x' ? r : (r & 0x3) | 0x8
        return v.toString(16)
      })) as typeof globalThis.crypto.randomUUID
  } catch {
    // crypto may be read-only in exotic embeds; leave the missing function
    // and let the caller surface its own error.
  }
}

const el = document.getElementById('root')
if (el === null) throw new Error('web app: missing #root')
void new AppWebEntry(el).run()
