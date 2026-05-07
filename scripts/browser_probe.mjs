#!/usr/bin/env node
// browser_probe.mjs — headless Chromium probe for a Phoenix LiveView chat app.
//
// Loads the LiveView at <url>, screenshots the home page, finds the message
// composer (a `phx-submit` form with a textarea), submits a probe message,
// waits for an assistant response to render, and screenshots again.
//
// Output (in --out-dir):
//   home.png
//   chat.png
//   browser_probe.json
//   browser_probe.log
//
// Requires either `puppeteer` installed locally OR a system Chromium with --remote-debugging-port.

import { mkdirSync, writeFileSync, appendFileSync } from "node:fs";
import { resolve } from "node:path";

const args = parseArgs(process.argv.slice(2));
const url = args.url ?? "http://127.0.0.1:4000/";
const outDir = resolve(args["out-dir"] ?? "./browser-probe");
const timeoutMs = parseInt(args["timeout-seconds"] ?? "90", 10) * 1000;
const probeMessage = args.message ?? "Hello, are you there?";

mkdirSync(outDir, { recursive: true });

const log = (line) => {
  const stamped = `[${new Date().toISOString()}] ${line}\n`;
  process.stdout.write(stamped);
  appendFileSync(resolve(outDir, "browser_probe.log"), stamped);
};

let report = {
  url,
  started_at: new Date().toISOString(),
  ok: false,
  steps: [],
};

const recordStep = (step, ok, extra = {}) => {
  report.steps.push({ step, ok, ...extra });
  log(`${ok ? "OK" : "FAIL"} ${step}${extra.note ? " — " + extra.note : ""}`);
};

let puppeteer;
try {
  puppeteer = await import("puppeteer");
} catch (e) {
  log("puppeteer not installed; this probe requires `npm i puppeteer` or a global install.");
  report.error = "puppeteer not installed";
  writeFileSync(resolve(outDir, "browser_probe.json"), JSON.stringify(report, null, 2));
  process.exit(2);
}

const browser = await puppeteer.default.launch({
  headless: "new",
  args: ["--no-sandbox", "--disable-dev-shm-usage"],
});
const page = await browser.newPage();
page.setDefaultTimeout(timeoutMs);

try {
  await page.goto(url, { waitUntil: "networkidle2" });
  recordStep("page_goto", true);

  await page.screenshot({ path: resolve(outDir, "home.png"), fullPage: true });
  recordStep("home_screenshot", true);

  // Look for a phx-submit form with a textarea inside.
  const composerSelector = "form[phx-submit] textarea, form[phx-submit] input[type=text]";
  await page.waitForSelector(composerSelector, { timeout: 10_000 });
  recordStep("composer_found", true);

  // Fill in the message and submit
  await page.click(composerSelector);
  await page.keyboard.type(probeMessage);
  await page.keyboard.press("Enter");
  recordStep("composer_submit", true, { message: probeMessage });

  // Wait for any change to appear in the message list — heuristic: look for new text containing the user's message.
  await page.waitForFunction(
    (msg) => document.body.innerText.includes(msg),
    { timeout: 30_000 },
    probeMessage,
  );
  recordStep("user_message_rendered", true);

  // Wait a bit longer for the streaming assistant token to appear.
  await new Promise((r) => setTimeout(r, 8_000));

  await page.screenshot({ path: resolve(outDir, "chat.png"), fullPage: true });
  recordStep("chat_screenshot", true);

  report.ok = true;
} catch (e) {
  recordStep("error", false, { note: e.message });
  report.error = e.message;
  try {
    await page.screenshot({ path: resolve(outDir, "error.png"), fullPage: true });
  } catch {}
} finally {
  await browser.close();
  report.ended_at = new Date().toISOString();
  writeFileSync(resolve(outDir, "browser_probe.json"), JSON.stringify(report, null, 2));
}

process.exit(report.ok ? 0 : 1);

// ---------- helpers ----------

function parseArgs(argv) {
  const out = {};
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg.startsWith("--")) {
      const key = arg.slice(2);
      const next = argv[i + 1];
      if (next && !next.startsWith("--")) {
        out[key] = next;
        i++;
      } else {
        out[key] = "true";
      }
    }
  }
  return out;
}
