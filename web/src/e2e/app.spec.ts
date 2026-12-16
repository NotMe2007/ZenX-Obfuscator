import { expect, test } from "@playwright/test"

test("loads under the GitHub Pages base and obfuscates input", async ({ page }) => {
  await page.goto("/")
  await expect(page.getByRole("heading", { name: "ZenX Obfuscator" })).toBeVisible()

  const input = page.getByLabel("Lua input").locator(".cm-content")
  await input.click()
  await page.keyboard.press(process.platform === "darwin" ? "Meta+A" : "Control+A")
  await page.keyboard.type('print("Hello from Playwright")')

  await page.getByRole("button", { name: "Obfuscate" }).click()
  await expect(page.getByText("Obfuscation complete")).toBeVisible({ timeout: 30000 })
  await expect(page.getByLabel("Obfuscated output")).toContainText("print")

  await page.getByRole("button", { name: "Copy output" }).click()
  const downloadPromise = page.waitForEvent("download")
  await page.getByRole("button", { name: "Download output" }).click()
  const download = await downloadPromise
  expect(download.suggestedFilename()).toBe("script.obfuscated.lua")
})

test("runs input script and shows logs", async ({ page }) => {
  await page.goto("/")
  await expect(page.getByRole("heading", { name: "ZenX Obfuscator" })).toBeVisible()

  const input = page.getByLabel("Lua input").locator(".cm-content")
  await input.click()
  await page.keyboard.press(process.platform === "darwin" ? "Meta+A" : "Control+A")
  await page.keyboard.type('print("Run works")')

  await page.getByLabel("Lua input").getByRole("button", { name: "Run" }).click()
  await expect(page.getByText("Script execution complete")).toBeVisible({ timeout: 30000 })
  await expect(page.getByText("Run works", { exact: true })).toBeVisible()
})

test("shows a strictness warning for the Strong preset", async ({ page }) => {
  await page.goto("/")
  await expect(page.getByRole("heading", { name: "ZenX Obfuscator" })).toBeVisible()

  const warning = page.getByText("Strong is the slowest preset.", { exact: false })
  await expect(warning).toBeHidden()

  await page.getByRole("combobox").first().click()
  await page.getByRole("option", { name: "Strong" }).click()
  await expect(warning).toBeVisible()

  await page.getByRole("combobox").first().click()
  await page.getByRole("option", { name: "Medium" }).click()
  await expect(warning).toBeHidden()
})

test("share link roundtrip keeps the same obfuscated output", async ({ browser, page, context }) => {
  await context.grantPermissions(["clipboard-read", "clipboard-write"])
  await page.goto("/")
  await expect(page.getByRole("heading", { name: "ZenX Obfuscator" })).toBeVisible()

  const input = page.getByLabel("Lua input").locator(".cm-content")
  await input.click()
  await page.keyboard.press(process.platform === "darwin" ? "Meta+A" : "Control+A")
  await page.keyboard.type('local value = 7\nprint(value * 6)')

  await page.getByRole("button", { name: "Obfuscate" }).click()
  await expect(page.getByText("Obfuscation complete")).toBeVisible({ timeout: 30000 })

  const outputEditor = page.getByLabel("Obfuscated output").locator(".cm-content")
  const originalOutput = await outputEditor.innerText()
  expect(originalOutput.trim().length).toBeGreaterThan(0)

  await page.getByRole("button", { name: "Share link" }).click()
  // The link holds the original script, so the page asks first.
  const warning = page.getByRole("dialog", { name: "This link contains your original script" })
  await expect(warning).toBeVisible()
  await warning.getByRole("button", { name: "Copy link anyway" }).click()
  await expect(page.getByText("Share link copied")).toBeVisible()
  // The address bar keeps the plain page.
  expect(page.url()).not.toContain("share=")
  const sharedUrl = await page.evaluate(() => navigator.clipboard.readText())
  expect(sharedUrl).toContain("share=")

  const sharedPage = await browser.newPage()
  await sharedPage.goto(sharedUrl)
  await expect(sharedPage.getByText("Shared link loaded")).toBeVisible({ timeout: 30000 })
  const sharedOutput = await sharedPage.getByLabel("Obfuscated output").locator(".cm-content").innerText()
  expect(sharedOutput).toBe(originalOutput)
})

test("share link can be created after obfuscation fails", async ({ browser, page, context }) => {
  await context.grantPermissions(["clipboard-read", "clipboard-write"])
  await page.goto("/")
  await expect(page.getByRole("heading", { name: "ZenX Obfuscator" })).toBeVisible()

  const input = page.getByLabel("Lua input").locator(".cm-content")
  await input.click()
  await page.keyboard.press(process.platform === "darwin" ? "Meta+A" : "Control+A")
  await page.keyboard.type("local =")

  await page.getByRole("button", { name: "Obfuscate" }).click()
  // The script has a syntax error, so the check asks first.
  await page.getByRole("dialog").getByRole("button", { name: "Obfuscate anyway" }).click()
  await expect(page.getByText("Obfuscation failed")).toBeVisible({ timeout: 30000 })

  await page.getByRole("button", { name: "Share link" }).click()
  // The link holds the original script, so the page asks first.
  const warning = page.getByRole("dialog", { name: "This link contains your original script" })
  await expect(warning).toBeVisible()
  await warning.getByRole("button", { name: "Copy link anyway" }).click()
  await expect(page.getByText("Share link copied")).toBeVisible()
  // The address bar keeps the plain page.
  expect(page.url()).not.toContain("share=")
  const sharedUrl = await page.evaluate(() => navigator.clipboard.readText())
  expect(sharedUrl).toContain("share=")

  const sharedPage = await browser.newPage()
  await sharedPage.goto(sharedUrl)
  await expect(sharedPage.getByText("Obfuscation failed")).toBeVisible({ timeout: 30000 })
  await expect(sharedPage.getByLabel("Lua input")).toContainText("local =")
})

test("copy buttons on both panels copy their text", async ({ page, context }) => {
  await context.grantPermissions(["clipboard-read", "clipboard-write"])
  await page.goto("/")
  await expect(page.getByRole("heading", { name: "ZenX Obfuscator" })).toBeVisible()

  const copyResult = page.getByRole("button", { name: "Copy result" })
  await expect(copyResult).toBeDisabled()

  const input = page.getByLabel("Lua input").locator(".cm-content")
  await input.click()
  await page.keyboard.press(process.platform === "darwin" ? "Meta+A" : "Control+A")
  await page.keyboard.type('print("copy me")')

  await page.getByRole("button", { name: "Copy source" }).click()
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe('print("copy me")')

  await page.getByRole("button", { name: "Obfuscate" }).click()
  await expect(page.getByText("Obfuscation complete")).toBeVisible({ timeout: 30000 })
  await copyResult.click()
  await expect(copyResult).toContainText("Copied")
  const copied = await page.evaluate(() => navigator.clipboard.readText())
  const shown = await page.getByLabel("Obfuscated output").locator(".cm-content").innerText()
  expect(copied.length).toBeGreaterThan(0)
  expect(copied.replace(/\s+/g, "")).toBe(shown.replace(/\s+/g, ""))
})

test("loadstring button saves a gist and shows the loadstring line", async ({ page, context }) => {
  await context.grantPermissions(["clipboard-read", "clipboard-write"])
  const rawUrl = "https://gist.githubusercontent.com/tester/abc123/raw/def456/my-hub.lua"
  const requests: { auth: string | null; body: { public: boolean; files: Record<string, { content: string }> } }[] = []
  await page.route("https://api.github.com/gists", async (route) => {
    const request = route.request()
    if (request.method() === "OPTIONS") {
      await route.fulfill({
        status: 204,
        headers: {
          "access-control-allow-origin": "*",
          "access-control-allow-headers": "Authorization, Content-Type, Accept, X-GitHub-Api-Version",
          "access-control-allow-methods": "POST",
        },
      })
      return
    }
    requests.push({ auth: request.headers()["authorization"] ?? null, body: request.postDataJSON() })
    await route.fulfill({
      status: 201,
      headers: { "access-control-allow-origin": "*" },
      contentType: "application/json",
      body: JSON.stringify({
        id: "abc123",
        html_url: "https://gist.github.com/tester/abc123",
        files: { "my-hub.lua": { raw_url: rawUrl } },
      }),
    })
  })

  await page.goto("/")
  const loadstringButton = page.getByRole("button", { name: "Get loadstring" })
  await expect(loadstringButton).toBeDisabled()

  const input = page.getByLabel("Lua input").locator(".cm-content")
  await input.click()
  await page.keyboard.press(process.platform === "darwin" ? "Meta+A" : "Control+A")
  await page.keyboard.type('print("gist me")')
  await page.getByRole("button", { name: "Obfuscate" }).click()
  await expect(page.getByText("Obfuscation complete")).toBeVisible({ timeout: 30000 })
  const output = await page.getByLabel("Obfuscated output").locator(".cm-content").innerText()

  await loadstringButton.click()
  const dialog = page.getByRole("dialog", { name: "Get a loadstring" })
  await expect(dialog).toBeVisible()
  await expect(dialog.getByRole("link", { name: "Make a token on GitHub" })).toHaveAttribute("href", /gists=write/)

  await dialog.getByRole("button", { name: "Upload and get loadstring" }).click()
  await expect(dialog.getByRole("alert")).toContainText("Paste your GitHub token first.")
  expect(requests).toHaveLength(0)

  await dialog.getByLabel("GitHub token").fill("fake-test-token")
  await dialog.getByLabel("File name").fill("my hub")
  await dialog.getByRole("button", { name: "Upload and get loadstring" }).click()

  const line = `loadstring(game:HttpGet("${rawUrl}"))()`
  await expect(dialog.getByLabel("Your loadstring")).toHaveValue(line)
  expect(requests).toHaveLength(1)
  expect(requests[0].auth).toBe("Bearer fake-test-token")
  expect(requests[0].body.public).toBe(false)
  expect(Object.keys(requests[0].body.files)).toEqual(["my-hub.lua"])
  expect(requests[0].body.files["my-hub.lua"].content.trim()).toBe(output.trim())
  await expect(dialog.getByRole("link", { name: "Open gist" })).toHaveAttribute("href", "https://gist.github.com/tester/abc123")

  await dialog.getByRole("button", { name: "Copy loadstring" }).click()
  expect(await page.evaluate(() => navigator.clipboard.readText())).toBe(line)

  // Not remembered: nothing is written to the browser's storage.
  expect(await page.evaluate(() => window.localStorage.getItem("zenx-obfuscator:gist-token"))).toBeNull()

  // Reopening for the same output shows the same line instead of uploading again.
  await dialog.getByRole("button", { name: "Done" }).click()
  await loadstringButton.click()
  await expect(page.getByRole("dialog").getByLabel("Your loadstring")).toHaveValue(line)
  expect(requests).toHaveLength(1)
})

test("loadstring dialog remembers and forgets the token, and shows GitHub errors", async ({ page }) => {
  let status = 401
  await page.route("https://api.github.com/gists", async (route) => {
    if (route.request().method() === "OPTIONS") {
      await route.fulfill({
        status: 204,
        headers: {
          "access-control-allow-origin": "*",
          "access-control-allow-headers": "Authorization, Content-Type, Accept, X-GitHub-Api-Version",
          "access-control-allow-methods": "POST",
        },
      })
      return
    }
    if (status !== 201) {
      await route.fulfill({
        status,
        headers: { "access-control-allow-origin": "*" },
        contentType: "application/json",
        body: JSON.stringify({ message: "Bad credentials" }),
      })
      return
    }
    await route.fulfill({
      status: 201,
      headers: { "access-control-allow-origin": "*" },
      contentType: "application/json",
      body: JSON.stringify({
        id: "x1",
        html_url: "https://gist.github.com/tester/x1",
        files: { "script.lua": { raw_url: "https://gist.githubusercontent.com/tester/x1/raw/s1/script.lua" } },
      }),
    })
  })

  await page.goto("/")
  await page.getByRole("button", { name: "Obfuscate" }).click()
  await expect(page.getByText("Obfuscation complete")).toBeVisible({ timeout: 30000 })

  await page.getByRole("button", { name: "Get loadstring" }).click()
  const dialog = page.getByRole("dialog", { name: "Get a loadstring" })
  await dialog.getByLabel("GitHub token").fill("fake-test-token")
  await dialog.getByLabel("Remember until I close this tab").click()
  await dialog.getByRole("button", { name: "Upload and get loadstring" }).click()
  await expect(dialog.getByRole("alert")).toContainText("wrong or has expired")
  // A failed upload does not save the token.
  expect(await page.evaluate(() => window.sessionStorage.getItem("zenx-obfuscator:gist-token"))).toBeNull()

  status = 201
  await dialog.getByRole("button", { name: "Upload and get loadstring" }).click()
  await expect(dialog.getByLabel("Your loadstring")).toHaveValue(/gist\.githubusercontent\.com\/tester\/x1/)
  // Kept for this tab only, never in localStorage (every page of the origin can read that).
  expect(await page.evaluate(() => window.sessionStorage.getItem("zenx-obfuscator:gist-token"))).toBe("fake-test-token")
  expect(await page.evaluate(() => window.localStorage.getItem("zenx-obfuscator:gist-token"))).toBeNull()

  // After a reload in the same tab the token is used without pasting it again.
  await page.reload()
  await page.getByRole("button", { name: "Obfuscate" }).click()
  await expect(page.getByText("Obfuscation complete")).toBeVisible({ timeout: 30000 })
  await page.getByRole("button", { name: "Get loadstring" }).click()
  const again = page.getByRole("dialog", { name: "Get a loadstring" })
  await expect(again.getByText("Your token is kept until you close this tab.")).toBeVisible()
  await expect(again.getByLabel("GitHub token")).toHaveCount(0)

  await again.getByRole("button", { name: "Forget token" }).click()
  await expect(again.getByLabel("GitHub token")).toBeVisible()
  expect(await page.evaluate(() => window.sessionStorage.getItem("zenx-obfuscator:gist-token"))).toBeNull()
})
