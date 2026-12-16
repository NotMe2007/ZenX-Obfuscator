// Saves obfuscated output as a gist on the user's own GitHub account, straight from the browser.
// There is no server of ours in between: the request goes from this page to api.github.com
// with the user's own token, and the token is only kept in their browser.

export const GIST_API_URL = "https://api.github.com/gists"
export const GIST_TOKEN_STORAGE_KEY = "zenx-obfuscator:gist-token"
export const DEFAULT_GIST_FILE_NAME = "script.lua"

/** Opens GitHub's "new fine-grained token" page with the name and the Gists (write) permission filled in. */
export const NEW_TOKEN_URL =
  "https://github.com/settings/personal-access-tokens/new?name=ZenX+Obfuscator+gists&description=Lets+the+ZenX+Obfuscator+web+page+save+scripts+as+gists&expires_in=90&gists=write"

const RAW_URL_PREFIX = "https://gist.githubusercontent.com/"
const GIST_PAGE_PREFIX = "https://gist.github.com/"

export type GistUpload = {
  id: string
  htmlUrl: string
  rawUrl: string
  loadstring: string
}

export class GistError extends Error {
  readonly status: number | null

  constructor(message: string, status: number | null = null) {
    super(message)
    this.name = "GistError"
    this.status = status
  }
}

/** Cleans a user-typed file name: no folders or odd characters, and always ends in .lua. */
export function sanitizeFileName(name: string): string {
  let clean = name
    .trim()
    .replace(/[\\/:*?"<>|\u0000-\u001f]+/g, "-")
    .replace(/\s+/g, "-")
  if (clean.toLowerCase().endsWith(".lua")) {
    clean = clean.slice(0, -4)
  }
  clean = clean.replace(/^[.-]+/, "").replace(/[.-]+$/, "").slice(0, 60)
  return clean ? `${clean}.lua` : DEFAULT_GIST_FILE_NAME
}

/** Trims a pasted token and drops a "Bearer " or "token " prefix if one was copied along. */
export function normalizeToken(token: string): string {
  return token.trim().replace(/^(?:bearer|token)\s+/i, "").trim()
}

/** The one line people paste into their executor. */
export function buildLoadstring(rawUrl: string): string {
  const safe = rawUrl.replace(/\\/g, "\\\\").replace(/"/g, '\\"')
  return `loadstring(game:HttpGet("${safe}"))()`
}

type GistResponse = {
  id?: unknown
  html_url?: unknown
  files?: Record<string, { raw_url?: unknown } | undefined>
}

async function readGithubMessage(response: Response): Promise<string> {
  try {
    const body = (await response.json()) as { message?: unknown; errors?: unknown }
    const parts: string[] = []
    if (typeof body.message === "string") {
      parts.push(body.message)
    }
    if (Array.isArray(body.errors)) {
      for (const item of body.errors) {
        if (item && typeof item === "object" && typeof (item as { message?: unknown }).message === "string") {
          parts.push((item as { message: string }).message)
        }
      }
    }
    return parts.join(" ")
  } catch {
    return ""
  }
}

async function errorFor(response: Response): Promise<GistError> {
  const status = response.status
  const detail = await readGithubMessage(response)
  if (status === 401) {
    return new GistError("GitHub says this token is wrong or has expired. Make a new one and paste it again.", status)
  }
  if (status === 403 || status === 429) {
    const remaining = response.headers.get("x-ratelimit-remaining")
    if (status === 429 || remaining === "0" || /rate limit/i.test(detail)) {
      return new GistError("GitHub is rate limiting this token right now. Wait a few minutes and try again.", status)
    }
    return new GistError(
      "This token is not allowed to make gists. Make a token with the Gists permission (or the gist scope for a classic token).",
      status,
    )
  }
  if (status === 404) {
    return new GistError(
      "GitHub did not accept this token for gists. Make a token with the Gists permission (or the gist scope for a classic token).",
      status,
    )
  }
  if (status === 413 || status === 422) {
    return new GistError(`GitHub refused the file${detail ? `: ${detail}` : "."} It may be too big.`, status)
  }
  return new GistError(`GitHub answered with error ${status}${detail ? `: ${detail}` : "."}`, status)
}

export type CreateGistOptions = {
  token: string
  content: string
  fileName?: string
  isPublic?: boolean
  description?: string
  fetchImpl?: typeof fetch
}

/** Creates a gist with one file and returns its links plus the ready-made loadstring line. */
export async function createGist({
  token,
  content,
  fileName = DEFAULT_GIST_FILE_NAME,
  isPublic = false,
  description = "Obfuscated with ZenX Obfuscator",
  fetchImpl = fetch,
}: CreateGistOptions): Promise<GistUpload> {
  const cleanToken = normalizeToken(token)
  if (!cleanToken) {
    throw new GistError("Paste your GitHub token first.")
  }
  if (/\s/.test(cleanToken)) {
    throw new GistError("That token has spaces in it. Copy it again from GitHub.")
  }
  if (!content.trim()) {
    throw new GistError("There is no obfuscated output to upload yet.")
  }

  const name = sanitizeFileName(fileName)
  let response: Response
  try {
    response = await fetchImpl(GIST_API_URL, {
      method: "POST",
      headers: {
        Accept: "application/vnd.github+json",
        Authorization: `Bearer ${cleanToken}`,
        "Content-Type": "application/json",
        "X-GitHub-Api-Version": "2022-11-28",
      },
      body: JSON.stringify({
        description,
        public: isPublic,
        files: { [name]: { content } },
      }),
    })
  } catch {
    throw new GistError("Could not reach GitHub. Check your internet, or turn off an ad blocker or VPN that blocks api.github.com.")
  }

  if (!response.ok) {
    throw await errorFor(response)
  }

  let body: GistResponse
  try {
    body = (await response.json()) as GistResponse
  } catch {
    throw new GistError("GitHub sent back something unexpected. Try again.", response.status)
  }

  const files = body.files ?? {}
  const file = files[name] ?? Object.values(files)[0]
  const rawUrl = typeof file?.raw_url === "string" ? file.raw_url : ""
  const htmlUrl = typeof body.html_url === "string" ? body.html_url : ""
  if (!rawUrl.startsWith(RAW_URL_PREFIX) || !htmlUrl.startsWith(GIST_PAGE_PREFIX)) {
    throw new GistError("GitHub made the gist but sent back an unexpected link. Open gist.github.com to find it.", response.status)
  }

  return {
    id: typeof body.id === "string" ? body.id : "",
    htmlUrl,
    rawUrl,
    loadstring: buildLoadstring(rawUrl),
  }
}

// The token is kept in sessionStorage: it is gone when the tab closes, and
// never sits in localStorage, which every page on this origin can read (on
// GitHub Pages that is every page of the account's *.github.io site).
function sessionStore(): Storage | undefined {
  try {
    return globalThis.sessionStorage
  } catch {
    return undefined
  }
}

function localStore(): Storage | undefined {
  try {
    return globalThis.localStorage
  } catch {
    return undefined
  }
}

/** Removes a token an older version saved in localStorage. Never throws. */
export function dropLegacyToken(storage: Pick<Storage, "removeItem"> | undefined = localStore()): void {
  try {
    storage?.removeItem(GIST_TOKEN_STORAGE_KEY)
  } catch {
    // Storage blocked: nothing was saved there.
  }
}

/** Reads a token saved with "Remember until I close this tab". Never throws (storage can be blocked). */
export function loadSavedToken(storage: Pick<Storage, "getItem"> | undefined = sessionStore()): string {
  try {
    return storage?.getItem(GIST_TOKEN_STORAGE_KEY) ?? ""
  } catch {
    return ""
  }
}

export function saveToken(token: string, storage: Pick<Storage, "setItem"> | undefined = sessionStore()): boolean {
  try {
    storage?.setItem(GIST_TOKEN_STORAGE_KEY, token)
    return Boolean(storage)
  } catch {
    return false
  }
}

export function forgetToken(storage: Pick<Storage, "removeItem"> | undefined = sessionStore()): void {
  try {
    storage?.removeItem(GIST_TOKEN_STORAGE_KEY)
  } catch {
    // Storage blocked: nothing was saved, so nothing to forget.
  }
}
