import { expect, type Page, test } from "@playwright/test"

async function clearInput(page: Page) {
  await page.goto("/")
  await expect(page.getByRole("heading", { name: "ZenX Obfuscator" })).toBeVisible()
  const input = page.getByLabel("Lua input").locator(".cm-content")
  await input.click()
  await page.keyboard.press(process.platform === "darwin" ? "Meta+A" : "Control+A")
  await page.keyboard.press("Backspace")
  return input
}

test("loadstring + Enter types the whole line with the cursor on URL", async ({ page }) => {
  const input = await clearInput(page)
  await page.keyboard.type("loadstring")
  await expect(page.locator(".cm-tooltip-autocomplete")).toBeVisible()
  await page.keyboard.press("Enter")
  await page.keyboard.type("https://example.com/x.lua")
  await expect(input).toHaveText('loadstring(game:HttpGet("https://example.com/x.lua"))()')
})

test("Enter after then adds the end", async ({ page }) => {
  const input = await clearInput(page)
  await page.keyboard.type("if ready then")
  await page.keyboard.press("Escape")
  await page.keyboard.press("Enter")
  await page.keyboard.type("print(1)")
  await expect(input).toContainText("if ready then")
  const lines = await input.locator(".cm-line").allInnerTexts()
  expect(lines.map((line) => line.trim())).toEqual(["if ready then", "print(1)", "end"])
})

test("GetService suggests services", async ({ page }) => {
  await clearInput(page)
  await page.keyboard.type('game:GetService("Twe')
  const list = page.locator(".cm-tooltip-autocomplete")
  await expect(list).toContainText("TweenService")
})

test("a broken script gets an underline, a card with a Fix, and the Obfuscate guard", async ({ page }) => {
  const input = await clearInput(page)
  await page.keyboard.insertText("if a != b then\n\tprint(1)\nend\n")

  const underline = page.locator(".cm-lintRange-error").first()
  await expect(underline).toBeVisible({ timeout: 15000 })
  await expect(page.getByTestId("problem-count")).toContainText("1")

  await page.getByRole("button", { name: "Obfuscate" }).click()
  const guard = page.getByRole("dialog")
  await expect(guard).toContainText("Use ~= for not-equal")
  await guard.getByRole("button", { name: "Fix it" }).click()
  await expect(guard).toBeHidden()

  await underline.hover()
  const card = page.locator(".cm-tooltip-lint")
  await expect(card).toContainText("Lua writes not-equal as ~=")
  await card.getByRole("button", { name: "Use ~=" }).click()
  await expect(input).toContainText("if a ~= b then")
  await expect(page.locator(".cm-lintRange-error")).toHaveCount(0, { timeout: 15000 })
})

test("a missing end from the parser blocks Obfuscate until fixed", async ({ page }) => {
  await clearInput(page)
  await page.keyboard.insertText("local function f()\n\tprint(1)\n")
  await expect(page.locator(".cm-lintRange-error").first()).toBeVisible({ timeout: 15000 })

  await page.getByRole("button", { name: "Obfuscate" }).click()
  const guard = page.getByRole("dialog")
  await expect(guard).toContainText("Missing end")
  await guard.getByRole("button", { name: "Obfuscate anyway" }).click()
  await expect(page.getByText("Obfuscation failed")).toBeVisible({ timeout: 30000 })
  await expect(page.getByText(/Line \d+: Missing end/)).toBeVisible()
})

test("the executor setting flags the other executor's names", async ({ page }) => {
  await clearInput(page)
  await page.keyboard.insertText("print(isrbxactive())\n")
  await page.getByRole("combobox", { name: "Executor" }).click()
  await page.getByRole("option", { name: "Volt" }).click()
  const warning = page.locator(".cm-lintRange-warning").first()
  await expect(warning).toBeVisible({ timeout: 15000 })
  await warning.hover()
  await page.locator(".cm-tooltip-lint").getByRole("button", { name: "Use iswindowactive" }).click()
  await expect(page.getByLabel("Lua input").locator(".cm-content")).toContainText("print(iswindowactive())")
})
