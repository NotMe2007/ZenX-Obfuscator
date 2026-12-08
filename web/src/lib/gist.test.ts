import { describe, expect, it, vi } from "vitest"

import {
  GIST_API_URL,
  GIST_TOKEN_STORAGE_KEY,
  GistError,
  buildLoadstring,
  createGist,
  forgetToken,
  loadSavedToken,
  normalizeToken,
  sanitizeFileName,
  saveToken,
} from "./gist"

const RAW = "https://gist.githubusercontent.com/someone/abc123/raw/def456/script.lua"

function jsonResponse(status: number, body: unknown, headers: Record<string, string> = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json", ...headers },
  })
}

function okFetch(fileName = "script.lua") {
  return vi.fn(async () =>
    jsonResponse(201, {
      id: "abc123",
      html_url: "https://gist.github.com/someone/abc123",
      files: { [fileName]: { raw_url: RAW.replace("script.lua", fileName) } },
    }),
  )
}

describe("buildLoadstring", () => {
  it("wraps the raw url in loadstring(game:HttpGet(...))()", () => {
    expect(buildLoadstring(RAW)).toBe(`loadstring(game:HttpGet("${RAW}"))()`)
  })

  it("escapes quotes and backslashes", () => {
    expect(buildLoadstring('https://x/"a\\b')).toBe('loadstring(game:HttpGet("https://x/\\"a\\\\b"))()')
  })
})

describe("sanitizeFileName", () => {
  it("keeps a normal name and adds .lua", () => {
    expect(sanitizeFileName("my script")).toBe("my-script.lua")
    expect(sanitizeFileName("hub.lua")).toBe("hub.lua")
    expect(sanitizeFileName("HUB.LUA")).toBe("HUB.lua")
  })

  it("drops folders and odd characters", () => {
    expect(sanitizeFileName("../secret/x")).toBe("secret-x.lua")
    expect(sanitizeFileName('a:b*c?"d')).toBe("a-b-c-d.lua")
  })

  it("falls back to script.lua", () => {
    expect(sanitizeFileName("")).toBe("script.lua")
    expect(sanitizeFileName("   ")).toBe("script.lua")
    expect(sanitizeFileName(".lua")).toBe("script.lua")
  })
})

describe("normalizeToken", () => {
  it("trims and drops a pasted Bearer or token prefix", () => {
    expect(normalizeToken("  abc  ")).toBe("abc")
    expect(normalizeToken("Bearer abc")).toBe("abc")
    expect(normalizeToken("token abc")).toBe("abc")
  })
})

describe("createGist", () => {
  it("posts a secret gist with the token and returns the loadstring", async () => {
    const fetchImpl = okFetch()
    const result = await createGist({ token: " test-token ", content: "print(1)", fetchImpl })

    expect(fetchImpl).toHaveBeenCalledTimes(1)
    const [url, init] = fetchImpl.mock.calls[0] as unknown as [string, RequestInit]
    expect(url).toBe(GIST_API_URL)
    expect(init.method).toBe("POST")
    const headers = init.headers as Record<string, string>
    expect(headers.Authorization).toBe("Bearer test-token")
    expect(headers.Accept).toBe("application/vnd.github+json")
    const body = JSON.parse(String(init.body))
    expect(body.public).toBe(false)
    expect(body.files).toEqual({ "script.lua": { content: "print(1)" } })

    expect(result.rawUrl).toBe(RAW)
    expect(result.htmlUrl).toBe("https://gist.github.com/someone/abc123")
    expect(result.loadstring).toBe(`loadstring(game:HttpGet("${RAW}"))()`)
  })

  it("uses the cleaned file name and the public switch", async () => {
    const fetchImpl = okFetch("my-hub.lua")
    const result = await createGist({ token: "t", content: "x", fileName: "my hub", isPublic: true, fetchImpl })
    const body = JSON.parse(String((fetchImpl.mock.calls[0] as unknown as [string, RequestInit])[1].body))
    expect(body.public).toBe(true)
    expect(Object.keys(body.files)).toEqual(["my-hub.lua"])
    expect(result.rawUrl.endsWith("/my-hub.lua")).toBe(true)
  })

  it("refuses to send without a token or output", async () => {
    const fetchImpl = okFetch()
    await expect(createGist({ token: "  ", content: "x", fetchImpl })).rejects.toThrow("Paste your GitHub token first.")
    await expect(createGist({ token: "a b", content: "x", fetchImpl })).rejects.toThrow("spaces")
    await expect(createGist({ token: "t", content: "  ", fetchImpl })).rejects.toThrow("no obfuscated output")
    expect(fetchImpl).not.toHaveBeenCalled()
  })

  it.each([
    [401, {}, "wrong or has expired"],
    [403, {}, "not allowed to make gists"],
    [403, { "x-ratelimit-remaining": "0" }, "rate limiting"],
    [404, {}, "did not accept this token"],
    [422, {}, "refused the file"],
    [500, {}, "error 500"],
  ])("explains a %i answer", async (status, headers, text) => {
    const fetchImpl = vi.fn(async () => jsonResponse(status, { message: "nope" }, headers))
    const failure = createGist({ token: "t", content: "x", fetchImpl })
    await expect(failure).rejects.toBeInstanceOf(GistError)
    await expect(createGist({ token: "t", content: "x", fetchImpl })).rejects.toThrow(text)
  })

  it("explains a network failure", async () => {
    const fetchImpl = vi.fn(async () => {
      throw new TypeError("Failed to fetch")
    })
    await expect(createGist({ token: "t", content: "x", fetchImpl })).rejects.toThrow("Could not reach GitHub")
  })

  it("rejects links that are not gist links", async () => {
    const fetchImpl = vi.fn(async () =>
      jsonResponse(201, {
        html_url: "https://evil.example/x",
        files: { "script.lua": { raw_url: "https://evil.example/raw" } },
      }),
    )
    await expect(createGist({ token: "t", content: "x", fetchImpl })).rejects.toThrow("unexpected link")
  })
})

describe("token storage", () => {
  function memoryStorage() {
    const data = new Map<string, string>()
    return {
      getItem: (key: string) => data.get(key) ?? null,
      setItem: (key: string, value: string) => void data.set(key, value),
      removeItem: (key: string) => void data.delete(key),
      data,
    }
  }

  it("saves, loads and forgets under one key", () => {
    const storage = memoryStorage()
    expect(loadSavedToken(storage)).toBe("")
    expect(saveToken("abc", storage)).toBe(true)
    expect(storage.data.get(GIST_TOKEN_STORAGE_KEY)).toBe("abc")
    expect(loadSavedToken(storage)).toBe("abc")
    forgetToken(storage)
    expect(loadSavedToken(storage)).toBe("")
  })

  it("survives blocked storage", () => {
    const blocked = {
      getItem: () => {
        throw new Error("blocked")
      },
      setItem: () => {
        throw new Error("blocked")
      },
      removeItem: () => {
        throw new Error("blocked")
      },
    }
    expect(loadSavedToken(blocked)).toBe("")
    expect(saveToken("abc", blocked)).toBe(false)
    expect(() => forgetToken(blocked)).not.toThrow()
  })
})
