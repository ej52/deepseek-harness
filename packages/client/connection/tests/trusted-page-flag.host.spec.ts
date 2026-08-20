/** Page trust flag: the host half injects the fence authorities into the served index page; the client half reads them. */
import { afterEach, describe, expect, it } from 'vitest'
import { isFlaggedHostname, withTrustedPageFlag } from '../src/trusted-page-flag.ts'

const PAGE = '<!doctype html>\n<html>\n  <head>\n    <title>DSH</title>\n  </head>\n  <body></body>\n</html>'

type FlagGlobal = { __DSH_TRUSTED_HOSTS__?: readonly string[] }

afterEach(() => {
  delete (globalThis as FlagGlobal).__DSH_TRUSTED_HOSTS__
})

describe('withTrustedPageFlag', () => {
  it('injects the configured authorities as a script after the head open tag', () => {
    const out = withTrustedPageFlag(PAGE, ['192.168.1.5', 'harness.example:3080'])
    expect(out).toBe(
      '<!doctype html>\n<html>\n  <head>\n    <script>window.__DSH_TRUSTED_HOSTS__=["192.168.1.5","harness.example:3080"]</script>\n    <title>DSH</title>\n  </head>\n  <body></body>\n</html>',
    )
  })

  it('injects an empty list and leaves a head-less document untouched', () => {
    expect(withTrustedPageFlag(PAGE, [])).toContain('<script>window.__DSH_TRUSTED_HOSTS__=[]</script>')
    expect(withTrustedPageFlag('<html><body></body></html>', ['harness.example'])).toBe('<html><body></body></html>')
  })
})

describe('isFlaggedHostname', () => {
  it('is false when the page carries no flag', () => {
    expect(isFlaggedHostname('harness.example')).toBe(false)
  })

  it('matches a port-less authority on the bare hostname', () => {
    ;(globalThis as FlagGlobal).__DSH_TRUSTED_HOSTS__ = ['harness.example']
    expect(isFlaggedHostname('harness.example')).toBe(true)
  })

  it('matches an exact-port authority on the bare hostname', () => {
    ;(globalThis as FlagGlobal).__DSH_TRUSTED_HOSTS__ = ['harness.example:3080']
    expect(isFlaggedHostname('harness.example')).toBe(true)
  })

  it('refuses hostnames that only prefix an authority', () => {
    ;(globalThis as FlagGlobal).__DSH_TRUSTED_HOSTS__ = ['harness.example:3080', 'harness.example.evil']
    expect(isFlaggedHostname('harness')).toBe(false)
    expect(isFlaggedHostname('harness.example.e')).toBe(false)
  })
})
