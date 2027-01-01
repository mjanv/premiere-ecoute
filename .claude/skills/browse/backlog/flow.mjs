// The backlog and the planning in a real browser: each step is checked, and filmed. Nothing reaches Spotify, and no session is created.
// node backlog/flow.mjs [folder of the screenshots and videos]
//   PW_BASE and PW_NODE as for login.mjs, with `node backlog/fake-spotify.mjs` running.
import assert from 'assert/strict';
import { execFile } from 'child_process';
import fs from 'fs';
import path from 'path';
import { promisify } from 'util';
import { BASE, OUT, launch, statePath } from '../browser.mjs';
import { glideClick, installCursor } from '../cursor.mjs';

const here = path.dirname(new URL(import.meta.url).pathname);
const repo = path.join(here, '../../../..');
const dir = path.resolve(process.argv[2] ?? `${OUT}backlog`);
const run = promisify(execFile);
fs.mkdirSync(dir, { recursive: true });

// One user a film, so that they play at the same time
const films = [];
const film = (name, scenario, options, play) => films.push({ name, scenario, options, play, user: `backlog_e2e_${films.length + 1}` });
const seed = ({ scenario, user }) => run('elixir', ['--sname', `seed${process.pid}`, '--hidden', path.join(here, 'setup.exs'), scenario, user], { cwd: repo });
const login = ({ user }) => run('node', [path.join(here, '../login.mjs'), user]);

const day = ahead => new Date(Date.now() + ahead * 86400000).toISOString().slice(0, 10);
const cell = (page, date) => page.locator(`#planning-month [data-day="${date}"]`);
const failures = [];

async function shoot(browser, { name, options, play, user }) {
  const size = options.viewport;
  const ctx = await browser.newContext({ storageState: statePath(user), ...options, recordVideo: { dir, size } });
  if (!options.isMobile) await installCursor(ctx);
  const page = await ctx.newPage();
  const errors = [];
  page.on('pageerror', e => errors.push(e.message));
  page.on('dialog', d => d.accept());
  let shots = 0;
  page.shot = async label => { await page.waitForTimeout(700); await page.screenshot({ path: path.join(dir, `${name}-${++shots}-${label}.png`) }); };
  page.open = async url => { await page.goto(BASE + url); await page.waitForSelector('.phx-connected'); await page.waitForTimeout(1200); };

  try {
    await play(page);
    assert.deepEqual(errors, [], 'no error in the page');
    console.log(`ok    ${name}`);
  } catch (e) {
    failures.push(name);
    await page.screenshot({ path: path.join(dir, `${name}-FAILED.png`) });
    console.log(`FAIL  ${name}\n${e.message}`);
  }
  await ctx.close();
  await page.video().saveAs(path.join(dir, `${name}.webm`));
  await page.video().delete();
}

// Drags as a hand does, so that the browser sends its own events
async function drag(page, from, to, across = 0.5) {
  await from.scrollIntoViewIfNeeded();
  const a = await from.boundingBox();
  await page.mouse.move(a.x + 24, a.y + 24, { steps: 20 });
  await page.waitForTimeout(250);
  await page.mouse.down();
  await page.mouse.move(a.x + 40, a.y + 40, { steps: 5 });
  const b = await to.boundingBox();
  await page.mouse.move(b.x + b.width * across, b.y + b.height / 2, { steps: 35 });
  await page.waitForTimeout(450);
}

const desktop = { viewport: { width: 1440, height: 1000 } };
const phone = { viewport: { width: 390, height: 844 }, isMobile: true, hasTouch: true };

film('1-fill', 'empty', desktop, async page => {
  await page.open('/sessions/backlog');
  await page.shot('empty');

  await glideClick(page, page.locator('header').getByRole('link', { name: 'Add an album' }));
  await page.locator('#pick-search input').pressSequentially('kaytranada', { delay: 70 });
  await page.locator('#pick-form .board-drop-item').first().waitFor();
  await page.shot('search');
  await glideClick(page, page.locator('#pick-form .board-drop-item', { hasText: '99.9%' }));
  await page.locator('#group-ready', { hasText: '99.9%' }).waitFor();

  // An album with a vague release, of an artist found on Spotify
  await glideClick(page, page.locator('header').getByRole('link', { name: 'Add an album' }));
  await glideClick(page, page.getByRole('button', { name: /Not released yet/ }));
  await page.locator('#pick-entry [name="pick[artist]"]').pressSequentially('raye', { delay: 90 });
  await glideClick(page, page.locator('#pick-artists button').first());
  await page.locator('[name="pick[precision]"]').selectOption('quarter');
  await page.locator('[name="pick[quarter]"]').selectOption('2');
  await page.shot('not-released');
  await glideClick(page, page.locator('#pick-entry').getByRole('button', { name: 'Add' }));
  await page.locator('section', { hasText: /^\s*Q2/ }).filter({ hasText: 'Album to come' }).waitFor();
  await page.shot('filled');
  assert.equal(await page.locator('.board-row').count(), 2);
});

film('2-plan', 'usual', desktop, async page => {
  await page.open('/sessions/backlog/planning');
  await page.shot('month');

  const target = cell(page, day(6));
  await drag(page, page.locator('#planning-ready .board-row', { hasText: 'Fine Line' }), target);
  await page.shot('dragging');
  await page.mouse.up();
  await target.locator('[title*="Fine Line"]').waitFor();
  await page.waitForTimeout(600);

  // A second one shares the day, after the first
  await drag(page, page.locator('#planning-ready .board-row', { hasText: 'COME CLOSER' }), target, 0.75);
  await page.mouse.up();
  await target.locator('[title*="COME CLOSER"]').waitFor();
  const order = () => target.locator('[data-pick]').evaluateAll(picks => picks.map(p => p.title.split(' · ')[0]));
  assert.deepEqual(await order(), ['Fine Line', 'COME CLOSER']);

  // Dropped on the left of the first, it goes before
  await page.waitForTimeout(500);
  await drag(page, target.locator('[title*="COME CLOSER"]'), target.locator('[title*="Fine Line"]'), 0.25);
  await page.mouse.up();
  await page.waitForTimeout(800);
  assert.deepEqual(await order(), ['COME CLOSER', 'Fine Line']);

  // Before its release: the days turn amber, and still take it
  const early = cell(page, day(8));
  await drag(page, page.locator('#planning-coming .board-row', { hasText: 'Quatre' }), early);
  await page.shot('before-its-release');
  assert.ok(await early.evaluate(el => el.classList.contains('is-early')));
  await page.mouse.up();
  await early.locator('.month-item-warning').waitFor();

  // Moved to another day, then back to the backlog
  await drag(page, target.locator('[title*="Fine Line"]'), cell(page, day(9)));
  await page.mouse.up();
  await cell(page, day(9)).locator('[title*="Fine Line"]').waitFor();
  await page.waitForTimeout(500);
  await drag(page, cell(page, day(9)).locator('[title*="Fine Line"]'), page.locator('.planning-side'));
  await page.mouse.up();
  await page.locator('#planning-ready', { hasText: 'Fine Line' }).waitFor();
  assert.equal(await cell(page, day(9)).locator('[data-pick]').count(), 0);
  await page.shot('planned');

  // The past does not take anything
  assert.equal(await page.locator('.is-dragging, .is-over, .is-early').count(), 0);
});

film('3-day-and-album', 'usual', desktop, async page => {
  await page.open('/sessions/backlog/planning');
  await glideClick(page, cell(page, day(7)));
  await page.locator('#day-picker').waitFor();
  await page.shot('choose-for-a-day');
  await glideClick(page, page.locator('#day-picker button', { hasText: 'Trying Times' }));
  await cell(page, day(7)).locator('[title*="Trying Times"]').waitFor();

  await page.waitForTimeout(500);
  await glideClick(page, cell(page, day(7)).locator('[data-pick]'));
  await page.locator('#pick-details').waitFor();
  await page.shot('album');
  await page.locator('#pick-plan-date').fill(day(10));
  await glideClick(page, page.locator('#pick-plan').getByRole('button', { name: 'Move' }));
  await cell(page, day(10)).locator('[title*="Trying Times"]').waitFor();

  // Off the planning
  await page.waitForTimeout(500);
  await glideClick(page, cell(page, day(10)).locator('[data-pick]'));
  await glideClick(page, page.locator('#pick-plan').getByRole('button', { name: 'Cancel' }));
  await page.locator('#planning-ready', { hasText: 'Trying Times' }).waitFor();

  await page.waitForTimeout(500);
  await glideClick(page, page.locator('#planning-missed').getByRole('link', { name: 'Plan again' }));
  await page.locator('#pick-plan-date').fill(day(3));
  await glideClick(page, page.locator('#pick-plan').getByRole('button', { name: 'Move' }));
  await page.locator('#planning-missed').waitFor({ state: 'detached' });
  await page.shot('planned-again');
});

film('4-start', 'usual', desktop, async page => {
  await page.open('/home');
  await page.shot('home');
  await glideClick(page, page.locator('#home-ready'));
  await page.locator('#selected-album', { hasText: 'The Mountain' }).waitFor();
  await page.shot('chosen');

  await page.open('/sessions/new');
  await glideClick(page, page.locator('[phx-value-source="album"]'));
  await page.locator('#album-search-form').waitFor();
  await page.shot('new-session');
  await glideClick(page, page.getByRole('button', { name: 'Backlog', exact: true }));
  await page.locator('#backlog-modal #today-plan').waitFor();
  await page.shot('backlog');
  await glideClick(page, page.locator('#backlog-modal').getByRole('button', { name: 'Random' }));
  await page.locator('#random-pick').waitFor();
  await page.shot('random');
  await glideClick(page, page.locator('#from-backlog .pick-cover', { hasText: 'Hyperdrama' }));
  await page.locator('#selected-album', { hasText: 'Hyperdrama' }).waitFor();
  await page.locator('#backlog-modal').waitFor({ state: 'detached' });
});

film('5-find', 'usual', desktop, async page => {
  await page.open('/sessions/backlog');
  await page.locator('#backlog-search input').pressSequentially('raye', { delay: 90 });
  await page.waitForTimeout(700);
  await glideClick(page, page.getByRole('link', { name: 'RAYE' }));
  await glideClick(page, page.getByRole('link', { name: 'Start a session' }));
  await page.locator('#pick-match').waitFor();
  await page.locator('#pick-link-url').fill('https://open.spotify.com/album/3ZN01xzenGMhWHdC5kfAe9');
  await page.shot('which-one');
  await glideClick(page, page.locator('#pick-link').getByRole('button', { name: 'Use' }));
  await page.locator('#selected-album', { hasText: 'THIS MUSIC MAY CONTAIN HOPE.' }).waitFor();
  await page.shot('found');
});

film('6-backlog', 'usual', desktop, async page => {
  await page.open('/sessions');
  await page.shot('sessions');
  await glideClick(page, page.locator('.page-header').getByRole('link', { name: 'Backlog' }));
  await page.locator('#group-ready').waitFor();
  await page.shot('groups');
  const before = await page.locator('#group-ready .board-row').count();
  await glideClick(page, page.locator('#group-ready input[type=checkbox]').nth(1));
  await glideClick(page, page.locator('#group-ready input[type=checkbox]').nth(2));
  await page.locator('#selection', { hasText: '2 albums selected' }).waitFor();
  await page.shot('ticked');
  await glideClick(page, page.locator('#selection').getByRole('button', { name: 'Delete' }));
  await page.locator('#remove-modal').waitFor();
  await page.shot('delete');
  await glideClick(page, page.locator('#remove-modal').getByRole('button', { name: 'Delete' }));
  await page.locator('#selection').waitFor({ state: 'detached' });
  assert.equal(await page.locator('#group-ready .board-row').count(), before - 2);
  await glideClick(page, page.locator('#group-ready input[type=checkbox]').first());
  await glideClick(page, page.locator('#selection').getByRole('button', { name: 'Cancel' }));
  await page.locator('#selection').waitFor({ state: 'detached' });
  assert.equal(await page.locator('.board-row input:checked').count(), 0);
  await glideClick(page, page.locator('#group-done summary'));
  await glideClick(page, page.locator('#group-done input[type=checkbox]').first());
  await page.locator('#selection', { hasText: '1 album selected' }).waitFor();
  assert.ok(await page.locator('#group-done[open]').isVisible());
  await glideClick(page, page.locator('#selection').getByRole('button', { name: 'Cancel' }));
  await glideClick(page, page.getByRole('button', { name: 'Coming', exact: true }));
  await page.locator('#group-ready').waitFor({ state: 'detached' });
  await page.shot('coming');
  await glideClick(page, page.getByRole('button', { name: 'Done', exact: true }));
  await page.locator('#group-done[open]').waitFor();
  await page.shot('done');
  assert.equal(await page.locator('#group-done .board-row').count(), 4);

  await glideClick(page, page.getByRole('button', { name: 'All', exact: true }));
  await glideClick(page, page.getByRole('button', { name: 'Viewers', exact: true }));
  await page.locator('#group-ready .board-row', { hasText: 'zedd_le_chat' }).waitFor();
  assert.equal(await page.locator('.board-row').count(), 1);
  await page.shot('from-viewers');

  await glideClick(page, page.locator('header').getByRole('link', { name: 'Viewer submissions' }));
  await page.locator('#viewer-submit-url').waitFor();
  await page.shot('submissions');
  const link = new URL(await page.locator('#viewer-submit-url').textContent()).pathname;
  await glideClick(page, page.locator('#viewer-submissions').getByRole('switch'));
  await page.locator('#viewer-submit-url').waitFor({ state: 'detached' });
  await page.open(link);
  await page.locator('#submissions-closed').waitFor();
  await page.shot('closed-for-viewers');
});

film('7-phone', 'usual', phone, async page => {
  await page.open('/sessions/backlog/planning');
  await page.shot('days');
  await page.open('/sessions');
  await page.shot('sessions');
  assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth));
  await page.locator('.page-header').getByRole('link', { name: 'Planning' }).tap();
  await page.locator('#planning-days').waitFor();
  await page.locator('#planning-days').getByRole('link', { name: 'Plan', exact: true }).first().tap();
  await page.locator('#day-picker').waitFor();
  await page.shot('choose');
  await page.locator('#day-picker button', { hasText: 'Hyperdrama' }).tap();
  await page.locator('#planning-days', { hasText: 'Hyperdrama' }).waitFor();
  await page.locator('#planning-days').getByRole('link', { name: 'Hyperdrama' }).tap();
  await page.locator('#pick-details').waitFor();
  await page.shot('album');
  await page.open('/sessions/backlog');
  await page.shot('backlog');
  await page.locator('#group-ready input[type=checkbox]').first().tap();
  await page.locator('#selection').waitFor();
  await page.shot('ticked');
  // Nothing wider than the screen
  const fits = () => page.evaluate(() => document.documentElement.scrollWidth <= window.innerWidth);
  assert.ok(await fits());
  await page.open('/sessions/new');
  await page.locator('[phx-value-source="album"]').tap();
  await page.getByRole('button', { name: 'Backlog', exact: true }).tap();
  await page.locator('#today-plan').waitFor();
  await page.shot('choose-from-backlog');
  assert.ok(await fits());
});

film('8-busy-month', 'full', desktop, async page => {
  const start = Date.now();
  await page.open('/sessions/backlog/planning');
  assert.ok((await page.locator('#planning-month [data-pick] canvas').count()) > 30);
  console.log(`      loaded in ${Date.now() - start - 1200} ms`);
  await page.shot('month');
});

const start = Date.now();
// The albums are shared: one user after the other
for (const film of films) await seed(film);
const browser = await launch();
const inFours = async play => {
  const queue = [...films];
  await Promise.all([1, 2, 3, 4].map(async () => { for (let film; (film = queue.shift());) await play(film); }));
};
await inFours(login);
await inFours(film => shoot(browser, film));
console.log(`${Math.round((Date.now() - start) / 1000)} s`);

await browser.close();
console.log(failures.length ? `${failures.length} failed: ${failures.join(', ')}` : `all passed -> ${dir}`);
process.exit(failures.length ? 1 : 0);
