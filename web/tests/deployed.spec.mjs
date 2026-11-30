import { expect, test } from "@playwright/test";
import { legalFiles, webFiles, verifyDistribution } from "../../tools/check-web-distribution.mjs";

test("deployed playground executes Wren without browser errors", async ({ page }) => {
  const errors = [];
  page.on("console", (message) => {
    if (message.type() === "error") errors.push(message.text());
  });
  page.on("pageerror", (error) => errors.push(error.message));

  // Resolve relative to baseURL so repository Pages deployments retain their
  // /<repository>/ path instead of navigating to the account-site root.
  await page.goto("./");
  await expect(page).toHaveTitle("MoonWren Playground");
  await page.locator("#source").fill("System.print(40 + 2)");
  await page.locator("#run").click();
  await expect(page.locator("#output")).toHaveText("42\n=> 42");
  expect(errors).toEqual([]);
});

test("deployed files and page retain complete upstream licenses", async ({ page, request, baseURL }) => {
  const files = new Map();
  for (const file of webFiles) {
    const response = await request.get(new URL(file, baseURL).href);
    expect(response.status(), file).toBe(200);
    files.set(file, await response.text());
  }
  verifyDistribution(files);
  await page.goto("./");
  await page.getByText("Open-source licenses and third-party notices", { exact: true }).click();
  await expect(page.locator("#wren-license")).toBeVisible();
  await expect(page.locator("#wren-license")).toHaveText(files.get("THIRD_PARTY_LICENSES/Wren-LICENSE.txt").trim());
  for (const file of legalFiles) await expect(page.locator(`a[href="${file}"]`)).toBeVisible();
});
