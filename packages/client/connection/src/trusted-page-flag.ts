/**
 * Page trust flag shared by both halves of the connection plugin. The host
 * half injects the fence's configured authorities into the served index page;
 * the client half reads them to decide whether this origin may attempt
 * privileged RPCs. The server-side Host fence remains the authoritative gate;
 * the flag only lets the client attempt what the fence will answer, so a page
 * served without the flag (or by another server) stays conservative.
 */

/** The window global carrying the flag; absent when the page was served without it. */
interface TrustedPageGlobal {
  /** The fence authorities the serving deployment configured. */
  __DSH_TRUSTED_HOSTS__?: readonly string[]
}

/**
 * The index.html transform injecting the flag after the `<head>` open tag.
 * Entries passed here are validated bare `host[:port]` authorities, so the
 * JSON encoding cannot break out of the script element.
 * @param html - the raw index page body.
 * @param trustedHosts - the fence authorities to publish to the page.
 * @returns the page with the flag script, or the input untouched when it has no `<head>` tag.
 */
export function withTrustedPageFlag(html: string, trustedHosts: readonly string[]): string {
  const script = `<script>window.__DSH_TRUSTED_HOSTS__=${JSON.stringify([...trustedHosts])}</script>`
  const at = html.indexOf('<head>')
  if (at === -1) return html
  const end = at + '<head>'.length
  return `${html.slice(0, end)}\n    ${script}${html.slice(end)}`
}

/**
 * Whether the page's hostname matches a flag authority: a port-less entry
 * matches the bare hostname on any port, an exact-port entry matches its
 * hostname. A hostname that only prefixes an authority never matches.
 * @param hostname - the page location's hostname.
 * @returns true when the serving deployment listed this hostname.
 */
export function isFlaggedHostname(hostname: string): boolean {
  const flagged = (globalThis as TrustedPageGlobal).__DSH_TRUSTED_HOSTS__
  if (flagged === undefined) return false
  return flagged.some(entry => entry === hostname || entry.startsWith(`${hostname}:`))
}
