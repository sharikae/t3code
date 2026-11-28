#!/usr/bin/env node
// mc の runner で dev サーバーを headless の Chromium で開き、スクリーンショットとコンソールのエラーを取る。
// 使い方: web-check.mjs <ペアリングの URL> [--out <png>] [--wait <ms>] [--size WxH] [--mobile] [--eval <式>]
// ページのエラー（uncaught）か読み込みの失敗があれば終了コード 1。手順は ../SKILL.md。
import * as NodeModule from "node:module";
import * as NodeUtil from "node:util";

const require = NodeModule.createRequire(
  new URL("../../../../apps/web/package.json", import.meta.url),
);
const { chromium, devices } = require("playwright");

const { positionals, values } = NodeUtil.parseArgs({
  allowPositionals: true,
  options: {
    out: { type: "string", default: "/tmp/t3-web-check.png" },
    wait: { type: "string", default: "4000" },
    size: { type: "string", default: "1440x900" },
    mobile: { type: "boolean", default: false },
    eval: { type: "string" },
    "keep-open": { type: "string", default: "0" },
  },
});
const url = positionals[0];
if (!url) {
  console.error(
    "usage: web-check.mjs <url> [--out <png>] [--wait <ms>] [--size WxH] [--mobile] [--eval <式>]",
  );
  process.exit(2);
}

const [width, height] = values.size.split("x").map(Number);
const browser = await chromium.launch();
const context = await browser.newContext(
  values.mobile ? { ...devices["Pixel 7"] } : { viewport: { width, height }, deviceScaleFactor: 1 },
);
const page = await context.newPage();
const problems = [];
page.on("console", (message) => {
  if (message.type() === "error" || message.type() === "warning") {
    problems.push({ kind: `console.${message.type()}`, text: message.text().slice(0, 500) });
  }
});
page.on("pageerror", (error) =>
  problems.push({ kind: "pageerror", text: String(error).slice(0, 500) }),
);
page.on("requestfailed", (request) =>
  problems.push({
    kind: "requestfailed",
    text: `${request.url()} ${request.failure()?.errorText ?? ""}`,
  }),
);

let loadError = null;
try {
  await page.goto(url, { waitUntil: "load", timeout: 60_000 });
  await page.waitForTimeout(Number(values.wait));
} catch (error) {
  loadError = String(error);
}

let evaluated;
if (values.eval && !loadError) {
  evaluated = await page.evaluate(values.eval).catch((error) => `eval failed: ${error}`);
  await page.waitForTimeout(Number(values.wait));
}
await page.screenshot({ path: values.out });
if (Number(values["keep-open"]) > 0) await page.waitForTimeout(Number(values["keep-open"]));

const result = {
  url: page.url().replace(/([?&#](token|code|pairing[^=]*)=)[^&#]+/gi, "$1<redacted>"),
  title: await page.title(),
  screenshot: values.out,
  loadError,
  evaluated,
  problems,
};
console.log(JSON.stringify(result, null, 2));
await browser.close();
process.exit(loadError || problems.some((p) => p.kind === "pageerror") ? 1 : 0);
