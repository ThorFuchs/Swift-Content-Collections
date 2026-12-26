#!/usr/bin/env node
// Tries a built documentation site in Chromium, served below its real path prefix.
//
//   node Scripts/Docs/browser-check.js SITE SCREENSHOTS
//
// Needs `playwright` or `playwright-core` on NODE_PATH; BROWSER_CHANNEL=chrome uses an installed Chrome.
// Covers the catalog's three states, copying, keyboard use and overflow at 375 px and on a desktop in light
// and dark, the page without JavaScript, and every module: reload of a detail page, search and source link.
const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');
let playwright;
try { playwright = require('playwright-core'); } catch { playwright = require('playwright'); }

const [site, shots] = process.argv.slice(2);
const info = JSON.parse(fs.readFileSync(path.join(site, 'build-info.json'), 'utf8'));
const states = JSON.parse(fs.readFileSync(path.join(site, 'results/catalog-states.json'), 'utf8'));
const port = 8000 + (process.pid % 1000);
const base = `http://127.0.0.1:${port}${info.pathPrefix}`;
const details = {
  ContentCollections: 'contentstore', ContentCollectionsMarkdown: 'markdowncontentformat',
  ContentCollectionsYAML: 'yamlcontentformat', ContentCollectionsTOML: 'tomlcontentformat',
  ContentCollectionsCSV: 'csvcontentformat', ContentCollectionsLiquid: 'contentliquid',
};
const passed = message => console.log(`ok  ${message}`);

async function open(browser, options, url) {
  const context = await browser.newContext({ deviceScaleFactor: 2, permissions: ['clipboard-read', 'clipboard-write'], ...options });
  const page = await context.newPage();
  page.problems = [];
  page.on('pageerror', error => page.problems.push(String(error)));
  page.on('response', response => { if (response.status() >= 400) page.problems.push(`${response.status()} ${response.url()}`); });
  await page.goto(url, { waitUntil: 'networkidle' });
  return page;
}

async function expectState(page, index) {
  for (const [other, state] of states.entries()) {
    assert.equal(await page.locator(`#revision-${other + 1}`).isVisible(), other === index, `panel ${other + 1}`);
    assert.equal(await page.locator(`#tab-revision-${other + 1}`).getAttribute('aria-selected'), String(other === index));
    if (other !== index) continue;
    const panel = page.locator(`#revision-${index + 1}`);
    const readers = panel.locator('.shelf').first();
    assert.match(await readers.innerText(), new RegExp(state.current.generation.slice(0, 12)));
    assert.equal(await readers.locator('li').count(), state.current.books.length);
    assert.equal(await panel.locator('.shelf.held').count(), state.currentIsHeld ? 0 : 1);
    assert.equal(await panel.locator('.diagnostic').count(), state.diagnostics.length);
    for (const diagnostic of state.diagnostics) {
      const text = await panel.locator('.diagnostic').innerText();
      for (const part of [diagnostic.code, diagnostic.message, diagnostic.file, diagnostic.pointer]) assert.ok(text.includes(part), part);
      assert.match(await panel.locator('.records mark.wrong').innerText(), /"author":"cy"/);
    }
  }
}

async function landing(browser, width, colorScheme) {
  const name = `${width}-${colorScheme}`;
  const page = await open(browser, { viewport: { width, height: width < 600 ? 812 : 900 }, colorScheme }, base);
  const overflow = () => page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth);
  assert.equal(await overflow(), 0, `${name}: the page scrolls sideways`);
  if (width < 600) {
    // The narrowest phones, and a reader whose fonts run wide.
    await page.setViewportSize({ width: 320, height: 812 });
    assert.equal(await overflow(), 0, 'the page scrolls sideways at 320 px');
    await page.evaluate(() => document.documentElement.style.setProperty('--font', 'Verdana, "DejaVu Sans"'));
    assert.equal(await overflow(), 0, 'the page scrolls sideways at 320 px in a wide font');
    await page.evaluate(() => document.documentElement.style.removeProperty('--font'));
    await page.setViewportSize({ width, height: 812 });
  }
  await page.screenshot({ path: path.join(shots, `landing-${name}.png`) });

  await expectState(page, 0);
  for (const index of [1, 2, 0]) {
    await page.locator(`#tab-revision-${index + 1}`).click();
    await expectState(page, index);
    assert.equal(await overflow(), 0, `${name}: revision ${index + 1} scrolls sideways`);
    await page.locator('#catalog .tabs').scrollIntoViewIfNeeded();
    await page.locator(`#revision-${index + 1}`).screenshot({ path: path.join(shots, `revision-${index + 1}-${name}.png`) });
  }
  await page.keyboard.press('ArrowRight');
  await expectState(page, 1);
  assert.equal(await page.evaluate(() => document.activeElement.id), 'tab-revision-2');
  assert.equal(new URL(page.url()).hash, '#revision-2');
  await page.keyboard.press('End');
  await expectState(page, 2);
  await page.keyboard.press('ArrowRight');
  await expectState(page, 0);

  const buttons = page.locator('button.copy');
  let copied = 0;
  for (let i = 0; i < await buttons.count(); i++) {
    const button = buttons.nth(i);
    if (!await button.isVisible()) continue;
    await button.focus();
    await page.keyboard.press('Enter');
    const text = await page.locator(`#${await button.getAttribute('data-copy')}`).evaluate(node => node.textContent);
    await page.waitForFunction(expected => navigator.clipboard.readText().then(now => now === expected), text);
    copied += 1;
  }
  assert.ok(copied >= 10, `only ${copied} copy buttons`);

  await page.locator('#tab-web').click();
  assert.ok(await page.locator('#start-web').isVisible() && !await page.locator('#start-app').isVisible());
  const toggle = page.locator('.nav-toggle');
  if (await toggle.isVisible()) {
    await toggle.focus();
    await page.keyboard.press('Enter');
    assert.equal(await toggle.getAttribute('aria-expanded'), 'true');
    assert.equal(await page.evaluate(() => document.activeElement.textContent), 'Get started');
    await page.keyboard.press('Escape');
    assert.equal(await toggle.getAttribute('aria-expanded'), 'false');
  }
  await page.locator('#tab-app').click();
  await page.locator('#examples iframe').scrollIntoViewIfNeeded();
  await page.frameLocator('#examples iframe').locator('h2').first().waitFor();
  await page.waitForTimeout(300);
  await page.evaluate(() => scrollTo(0, 0));
  // A window as tall as the page, because Chromium leaves a frame outside the window empty.
  await page.setViewportSize({ width, height: await page.evaluate(() => document.documentElement.scrollHeight) });
  await page.waitForTimeout(300);
  await page.screenshot({ path: path.join(shots, `page-${name}.png`) });
  assert.deepEqual(page.problems, []);
  await page.context().close();
  passed(`landing page ${name}: three states, ${copied} copy buttons, keyboard, no sideways scrolling`);
}

// The title and the line above it, against the banner or, on pages without one, against the page.
async function readableTitle(page, name) {
  const contrasts = await page.evaluate(() => {
    const numbers = color => color.match(/[\d.]+/g).map(Number);
    const luminance = color => numbers(color).slice(0, 3)
      .map(c => c / 255).map(c => c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4)
      .reduce((sum, c, i) => sum + c * [0.2126, 0.7152, 0.0722][i], 0);
    const hero = document.querySelector('.documentation-hero');
    const banner = !hero.classList.contains('documentation-hero--disabled');
    // Of the banner's gradient, the color that is closest to the light text.
    const behind = banner
      ? Math.max(...getComputedStyle(hero, '::before').backgroundImage.match(/rgba?\([^)]*\)/g).map(luminance))
      : luminance(getComputedStyle(document.body).backgroundColor);
    return [...hero.querySelectorAll('h1, .eyebrow')].map(node => {
      const text = luminance(getComputedStyle(node).color);
      return [node.className || node.tagName, (Math.max(text, behind) + 0.05) / (Math.min(text, behind) + 0.05)];
    });
  });
  assert.ok(contrasts.length > 0, `${name}: no title`);
  for (const [part, contrast] of contrasts) assert.ok(contrast >= 4.5, `${name}: ${part} has a contrast of ${contrast.toFixed(2)}`);
}

async function module(browser, name, width, colorScheme) {
  const route = `${base}${info.modules[name]}`;
  const page = await open(browser, { viewport: { width, height: 900 }, colorScheme }, route);
  await page.locator('h1', { hasText: name }).waitFor();
  assert.ok((await page.locator('.scc-bar').first().innerText()).includes(`Documentation for ${info.version}`));
  assert.equal(await page.evaluate(() => document.documentElement.scrollWidth - document.documentElement.clientWidth), 0, `${name} scrolls sideways`);

  await readableTitle(page, `${name} in ${colorScheme}`);

  await page.goto(`${route}${details[name]}/`, { waitUntil: 'networkidle' });
  await page.reload({ waitUntil: 'networkidle' });
  const heading = page.locator('h1');
  await heading.waitFor();
  assert.equal((await heading.innerText()).replace(/\s|\u200b/g, '').toLowerCase(), details[name]);
  await readableTitle(page, `${details[name]} in ${colorScheme}`);
  const source = await page.locator(`a[href*="/blob/${info.commit}/Sources/${name}/"]`).count();
  assert.ok(source > 0, `${name}: no link to the source`);
  if (width > 1000) {
    const filter = page.locator('.navigator input').first();
    await filter.fill(details[name]);
    await page.locator('.navigator .leaf-link', { hasText: new RegExp(details[name], 'i') }).first().waitFor();
  }
  await page.screenshot({ path: path.join(shots, `docc-${name}-${width}-${colorScheme}.png`) });
  assert.deepEqual(page.problems, []);
  await page.context().close();
  passed(`${name} at ${width} px in ${colorScheme}: detail page reloaded, readable titles, source link${width > 1000 ? ', search' : ''}`);
}

async function withoutScript(browser) {
  const page = await open(browser, { viewport: { width: 375, height: 812 }, javaScriptEnabled: false }, base);
  for (const id of ['revision-1', 'revision-2', 'revision-3', 'start-app', 'start-web']) assert.ok(await page.locator(`#${id}`).isVisible(), id);
  assert.equal(await page.locator('button.copy:visible').count(), 0);
  await page.context().close();
  const linked = await open(browser, { viewport: { width: 1280, height: 900 } }, `${base}#revision-2`);
  await expectState(linked, 1);
  const missing = await linked.request.get(`${base}no/such/page`);
  assert.equal(missing.status(), 404);
  assert.match(await missing.text(), /Page not found/);
  await linked.context().close();
  passed('without JavaScript every panel is visible; #revision-2 opens the rejected import; 404 page');
}

(async () => {
  fs.mkdirSync(shots, { recursive: true });
  const server = spawn('python3', [path.join(__dirname, 'serve.py'), site, '--port', String(port)], { stdio: ['ignore', 'ignore', 'inherit'] });
  let browser;
  try {
    for (let i = 0; ; i++) {
      try { await fetch(base); break; } catch (error) { if (i > 50) throw error; await new Promise(r => setTimeout(r, 100)); }
    }
    browser = await playwright.chromium.launch(process.env.BROWSER_CHANNEL ? { channel: process.env.BROWSER_CHANNEL } : {});
    for (const width of [375, 1280]) for (const scheme of ['light', 'dark']) await landing(browser, width, scheme);
    await withoutScript(browser);
    const names = Object.keys(info.modules);
    assert.deepEqual([...names].sort(), Object.keys(details).sort());
    for (const [i, name] of names.entries()) await module(browser, name, i % 2 ? 375 : 1280, i % 3 ? 'light' : 'dark');
    for (const [i, name] of names.entries()) if (i % 2) await module(browser, name, 1280, 'dark');
  } finally {
    await browser?.close();
    server.kill();
  }
})().catch(error => { console.error(error); process.exitCode = 1; });
