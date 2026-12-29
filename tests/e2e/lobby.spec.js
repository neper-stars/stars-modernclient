import { execFileSync } from "node:child_process";
import { readFile } from "node:fs/promises";

import { expect, test } from "@playwright/test";

const user = { id: "merryID", nickname: "merry", email: "merry@shire.test", state: "active", is_manager: true };
const session = (more) => ({ id: "ring", name: "Ring", state: "started", managers: ["merryID"], members: [], rules_is_set: true, players: [], ...more });
const base64 = (text) => Buffer.from(text).toString("base64");

/** neper: what it answers to "METHOD /path", a value or a function of the request. 404 for the rest. */
async function neper(page, more = {}) {
  const asked = [];
  const listeners = [];
  await page.routeWebSocket("**/api/v1/notifications", (socket) => {
    listeners.push(socket);
  });
  let tokens = 0;
  const answers = {
    "POST /auth/authenticate": ({ body }) => (body.apikey === "right" ? `token${(tokens += 1)}` : { status: 401, message: "wrong key" }),
    "GET /auth/userinfo": { user, serial_key: "SECRET" },
    "GET /user_profiles/merryID": user,
    "GET /user_profiles": [user, { ...user, id: "pippinID", nickname: "pippin", is_manager: false }],
    "GET /pending_registrations": [],
    "GET /user_profiles/merryID/races": [{ id: "hobbits", user_id: "merryID", name_singular: "Hobbit", name_plural: "Hobbits" }],
    "GET /sessions": [session()],
    "GET /sessions/ring": session(),
    "GET /invitations": null,
    "GET /invitations/sent": null,
    ...more,
  };
  await page.route("**/api/v1/**", (route) => {
    const request = route.request();
    const { pathname, search } = new URL(request.url());
    const path = pathname.replace("/api/v1", "") + search;
    const call = { name: `${request.method()} ${path}`, token: request.headers().authorization, body: request.postDataJSON() };
    asked.push(call);
    let answer = answers[call.name];
    answer = typeof answer === "function" ? answer(call) : answer;
    return answer === undefined
      ? route.fulfill({ status: 404, json: { code: 404, message: "not found" } })
      : route.fulfill({ status: answer?.status || 200, json: answer });
  });
  return { answers, asked, listeners, named: (name) => asked.filter((call) => call.name === name) };
}

async function signIn(page, apikey = "right") {
  await page.goto("/lobby/");
  await page.getByPlaceholder("Your nickname").fill("merry");
  await page.getByPlaceholder("Your API key").fill(apikey);
  await page.keyboard.press("Enter");
}

async function openSession(page) {
  await signIn(page);
  await page.locator(".session-card", { hasText: "Ring" }).click();
  await expect(page.locator(".session-detail")).toBeVisible();
}

test("signs in and lists the sessions, without problems in the page", async ({ page }) => {
  const problems = [];
  page.on("pageerror", (error) => problems.push(error.message));
  page.on("response", (response) => response.status() >= 400 && !response.url().includes("/api/v1/") && problems.push(response.url()));
  const { asked } = await neper(page);
  await signIn(page);
  await expect(page.locator(".session-card", { hasText: "Ring" })).toBeVisible();
  await expect(page.locator(".header")).toContainText("merry");
  await expect(page.locator("body")).not.toContainText("SECRET");
  expect(asked[0]).toEqual({ name: "POST /auth/authenticate", token: undefined, body: { nickname: "merry", apikey: "right" } });
  expect(asked.at(-1).token).toBe("Bearer token1");
  // Nothing secret stays in the browser
  expect(await page.evaluate(() => JSON.stringify([{ ...localStorage }, { ...sessionStorage }, document.cookie]))).not.toMatch(/token|right/);
  expect(problems).toEqual([]);
});

test("the lobby answers all the ports that the interface of astrum has", async ({ page }) => {
  const problems = [];
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  await neper(page);
  await page.goto("/lobby/");
  await expect(page.getByPlaceholder("Your nickname")).toBeVisible();
  expect(problems).toEqual([]);
});

test("tells that the key is wrong", async ({ page }) => {
  await neper(page);
  await signIn(page, "wrong");
  await expect(page.locator(".dialog")).toContainText("connection failed: API error 401: wrong key");
});

test("an old token is replaced, once for all the calls", async ({ page }) => {
  await page.clock.install();
  const { answers, asked, named } = await neper(page, { "POST /auth/refresh_token": "fresh" });
  await openSession(page);
  await expect.poll(() => named("GET /sessions/ring/turn/latest").length).toBeGreaterThan(0);
  await page.getByRole("button", { name: "< Back" }).click();
  await page.waitForLoadState("networkidle");
  answers["GET /sessions"] = [session({ name: "Ring of power" })];
  asked.length = 0;
  await page.clock.fastForward("04:40");
  await page.getByRole("button", { name: "Refresh" }).click();
  await expect(page.locator(".session-card", { hasText: "Ring of power" })).toBeVisible();
  const renewal = "POST /auth/refresh_token";
  expect(named(renewal).map(({ token }) => token)).toEqual(["Bearer token1"]);
  const after = asked.slice(asked.findIndex(({ name }) => name === renewal) + 1);
  expect(after.map(({ name }) => name)).toContain("GET /sessions");
  expect(after.filter(({ token }) => token !== "Bearer fresh")).toEqual([]);
});

test("a token that is too old is replaced with the key, until the key changes", async ({ page }) => {
  await page.clock.install();
  const { answers, named } = await neper(page, { "POST /auth/refresh_token": { status: 401, message: "expired" } });
  // Without notifications, the page asks for the sessions regularly
  await page.routeWebSocket("**/api/v1/notifications", (socket) => socket.close());
  await signIn(page);
  await expect(page.locator(".session-card")).toBeVisible();
  await page.clock.fastForward("01:00:00");
  await expect.poll(() => named("GET /sessions").at(-1).token).toBe("Bearer token2");
  answers["POST /auth/authenticate"] = { status: 401, message: "wrong key" };
  await page.clock.fastForward("01:00:00");
  await expect(page.getByRole("heading", { name: "Not Connected" })).toBeVisible();
});

test("a new player sees their key, and is connected", async ({ page, context, browserName }) => {
  if (browserName === "chromium") {
    await context.grantPermissions(["clipboard-read", "clipboard-write"]);
  }
  const { named } = await neper(page, {
    "POST /auth/register": { user_id: "merryID", nickname: "merry", apikey: "right", pending: true },
  });
  await page.goto("/lobby/");
  await page.getByRole("button", { name: "Register" }).click();
  const form = page.locator(".dialog");
  await expect(form).toContainText("Register Account");
  await form.locator("input").nth(0).fill("merry");
  await form.locator("input").nth(1).fill("merry@shire.test");
  await form.getByRole("button", { name: "Register" }).last().click();
  await expect(form).toContainText("right");
  await form.getByRole("button", { name: "Copy API Key" }).click();
  if (browserName === "chromium") {
    expect(await page.evaluate(() => navigator.clipboard.readText())).toBe("right");
  }
  expect(named("POST /auth/register")[0].body).toEqual({ nickname: "merry", email: "merry@shire.test" });
  await form.getByRole("button", { name: "x", exact: true }).click();
  await expect(page.locator(".header")).toContainText("merry");
});

test("a player whose registration is approved stays connected, with their new rights", async ({ page }) => {
  const { answers, listeners, named } = await neper(page, { "GET /sessions": [] });
  await signIn(page);
  await expect(page.getByText("No sessions found")).toBeVisible();
  await expect.poll(() => listeners.length).toBe(1);
  const approved = (id) => JSON.stringify({ type: "pending_registration", id, action: "approved", timestamp: 1, metadata: { user_profile_id: id, nickname: "x" } });

  // Not theirs
  listeners[0].send(approved("pippinID"));
  await page.waitForTimeout(200);
  expect(named("POST /auth/authenticate")).toHaveLength(1);

  answers["GET /sessions"] = [session()];
  listeners[0].send(approved("merryID"));
  await expect(page.locator(".session-card", { hasText: "Ring" })).toBeVisible();
  expect(named("POST /auth/authenticate")).toHaveLength(2);
  expect(named("GET /sessions").at(-1).token).toBe("Bearer token2");
  await expect.poll(() => listeners.length).toBe(2);
  await expect(page.locator(".dialog")).toHaveCount(0);

  // But the key is gone when they leave
  await page.locator(".header__user-btn").click();
  await page.locator(".user-menu").getByText("Disconnect").click();
  await expect(page.getByRole("heading", { name: "Not Connected" })).toBeVisible();
  if (!(await page.locator(".dialog").count())) await page.getByRole("button", { name: "Connect", exact: true }).click();
  await expect(page.getByPlaceholder("Your API key")).toHaveValue("");
  expect(named("POST /auth/authenticate")).toHaveLength(2);
});

test("a new turn is told, on the desktop too", async ({ page }) => {
  await page.clock.install();
  const { answers, listeners, named } = await neper(page, { "GET /sessions/ring/turn/latest": { year: 2400, turn: {} } });
  await page.addInitScript(() => {
    globalThis.shown = [];
    globalThis.Notification = class {
      static permission = "granted";
      constructor(title, { body }) {
        globalThis.shown.push([title, body]);
      }
    };
    // What the page asks for: the test only has the address
    const { WebSocket } = globalThis;
    globalThis.protocols = [];
    globalThis.WebSocket = class extends WebSocket {
      constructor(url, protocols) {
        super(url, protocols);
        globalThis.protocols.push(protocols);
      }
    };
  });
  await signIn(page);
  await expect(page.locator(".session-card")).toContainText("Year 2400");
  await expect.poll(() => listeners.length).toBe(1);
  expect(await page.evaluate(() => globalThis.protocols)).toEqual([["neper", "neper.bearer.token1"]]);

  answers["GET /sessions/ring/turn/latest"] = { year: 2401, turn: {} };
  answers["GET /sessions/ring/turn/2401"] = { year: 2401, turn: {} };
  const change = { type: "session_turn", id: "ring", action: "ready", timestamp: 1, metadata: { year: 2401 } };
  listeners[0].send(JSON.stringify(change));
  await expect(page.locator(".session-card")).toContainText("Year 2401");
  await expect.poll(() => page.evaluate(() => globalThis.shown)).toEqual([["Turn Ready", "Year 2401 is ready in Ring"]]);

  // Lost: the page tries again after 5 seconds, then reads the sessions, that may have changed meanwhile
  await listeners[0].close();
  await page.waitForTimeout(200);
  const before = named("GET /sessions").length;
  expect(listeners).toHaveLength(1);
  await page.clock.fastForward(5100);
  await expect.poll(() => listeners.length).toBe(2);
  await expect.poll(() => named("GET /sessions").length).toBeGreaterThan(before);

  // Not connected any more: silence
  await page.locator(".header__user-btn").click();
  await page.locator(".user-menu").getByText("Disconnect").click();
  await expect(page.getByRole("heading", { name: "Not Connected" })).toBeVisible();
  await page.clock.fastForward("05:00");
  await page.waitForTimeout(200);
  expect(listeners).toHaveLength(2);
});

test("without notifications, asks for the sessions regularly", async ({ page }) => {
  await page.clock.install();
  const { named } = await neper(page);
  await page.routeWebSocket("**/api/v1/notifications", (socket) => socket.close());
  await signIn(page);
  await expect(page.locator(".session-card")).toBeVisible();
  const before = named("GET /sessions").length;
  await page.clock.fastForward(31000);
  await expect.poll(() => named("GET /sessions").length).toBeGreaterThan(before);
});

test("creates a session", async ({ page }) => {
  const { answers, named } = await neper(page);
  await signIn(page);
  await page.getByRole("button", { name: "Create Session" }).click();
  const created = session({ id: "tower", name: "Tower", private: true });
  answers["POST /sessions"] = created;
  answers["GET /sessions"] = [session(), created];
  await page.locator(".dialog input").first().fill("Tower");
  await page.locator(".dialog").getByRole("button", { name: "Create Session" }).click();
  await expect(page.getByText("Tower").first()).toBeVisible();
  expect(named("POST /sessions")[0].body).toEqual({ name: "Tower", private: expect.any(Boolean) });
});

test("adds a race from its file", async ({ page }) => {
  const { named } = await neper(page, { "POST /user_profiles/merryID/races": { id: "ents", user_id: "merryID", name_singular: "Ent", name_plural: "Ents" } });
  await signIn(page);
  await page.locator(".header__user-btn").click();
  await page.getByText("My Races").click();
  const chooser = page.waitForEvent("filechooser");
  await page.locator(".dialog").getByRole("button", { name: /upload/i }).click();
  await (await chooser).setFiles({ name: "ents.r1", mimeType: "application/octet-stream", buffer: Buffer.from([0, 255, 128, 10]) });
  await expect.poll(() => named("POST /user_profiles/merryID/races").map(({ body }) => body)).toEqual([{ data: "AP+ACg==" }]);
});

test("the backup of a session is an archive that other programs can read", async ({ page }, testInfo) => {
  await neper(page, {
    "GET /sessions/ring/turn/latest": { year: 2417, turn: {} },
    "GET /sessions/ring/files": {
      year: 2417,
      universe: base64("universe"),
      host_file: base64("host"),
      turns: [{ b64_data: base64("first") }],
      orders: [{ b64_data: "" }],
    },
  });
  await openSession(page);
  const download = page.waitForEvent("download");
  await page.getByRole("button", { name: /backup/i }).first().click();
  await page.locator(".dialog").getByRole("button", { name: /download/i }).click();
  const file = await download;
  expect(file.suggestedFilename()).toBe("2417-backup.zip");
  const folder = testInfo.outputPath("backup");
  await file.saveAs(testInfo.outputPath("backup.zip"));
  execFileSync("python3", ["-I", "-m", "zipfile", "-e", testInfo.outputPath("backup.zip"), folder]);
  expect(await readFile(`${folder}/backup/2417/game.xy`, "utf8")).toBe("universe");
  expect(await readFile(`${folder}/backup/2417/game.m1`, "utf8")).toBe("first");
});

test("the page that plays a turn gets a token, and Escape does not close it", async ({ page }) => {
  await neper(page, {
    "GET /sessions": [session({ players: [{ id: "a", user_profile_id: "merryID", ready: true }] })],
    "GET /sessions/ring": session({ players: [{ id: "a", user_profile_id: "merryID", ready: true }] }),
    "GET /sessions/ring/turn/latest": { year: 2417, turn: {} },
    "GET /sessions/ring/player_race": { id: "hobbits", user_id: "merryID", name_singular: "Hobbit", name_plural: "Hobbits" },
  });
  await page.route("**/play/?session=ring", (route) =>
    route.fulfill({
      contentType: "text/html",
      body: `<p>waiting</p><script>
        addEventListener("message", ({ data }) => (document.querySelector("p").textContent = data.id + " " + data.token));
        parent.postMessage({ type: "stars-modernclient:token", id: 5 }, location.origin);
      </script>`,
    }),
  );
  await openSession(page);
  await page.getByRole("button", { name: "Play", exact: true }).click();
  await expect(page.frameLocator("#stars-browser-iframe").locator("p")).toHaveText("5 token1");
  await page.locator(".dialog").click({ position: { x: 5, y: 5 } });
  await page.keyboard.press("Escape");
  await expect(page.locator("#stars-browser-iframe")).toBeVisible();
});

test("keeps the zoom", async ({ page }) => {
  await neper(page);
  await page.addInitScript(() => localStorage.setItem("stars-modernclient.lobby-zoom", "120"));
  await page.goto("/lobby/");
  await expect.poll(() => page.evaluate(() => document.documentElement.style.getPropertyValue("--zoom-level"))).toBe("120");
});

test("every dialog opens", async ({ page }, testInfo) => {
  const problems = [];
  page.on("pageerror", (error) => problems.push(error.message));
  const race = { id: "hobbits", user_id: "merryID", name_singular: "Hobbit", name_plural: "Hobbits" };
  const human = { id: "a", user_profile_id: "merryID", ready: true };
  const bot = { id: "b", player_order: 1, is_bot: true, bot_race_name: "Robotoids", ready: true };
  const prepared = session({ id: "tower", name: "Tower", state: "creating", rules_is_set: false });
  const { named } = await neper(page, {
    "GET /sessions": [session({ players: [human, bot] }), prepared],
    "GET /sessions/ring": session({ players: [human, bot] }),
    "GET /sessions/tower": prepared,
    "GET /invitations": [
      { id: "one", session_id: "tower", session_name: "Tower", user_profile_id: "merryID", inviter_id: "pippinID", inviter_nickname: "pippin", invitee_nickname: "merry" },
    ],
    "GET /pending_registrations": [{ id: "samID", nickname: "sam", email: "sam@shire.test", state: "pending", registration_message: "Hello" }],
    "GET /sessions/ring/player_race": race,
    "GET /sessions/ring/rules": { universe_size: 1, density: 1 },
    "GET /sessions/ring/turn/latest": { year: 2401, turn: { universe: base64("universe"), turn: base64("turn") } },
    "GET /sessions/ring/turn/2401": { year: 2401, turn: { universe: base64("universe"), turn: base64("turn") } },
    "GET /sessions/ring/orders/2401": [
      { player_order: 0, nickname: "merry", submitted: true },
      { player_order: 1, nickname: "Robotoids", is_bot: true, submitted: true },
    ],
    "GET /sessions/ring/player_control": {
      players: [
        { player_order: 0, user_profile_id: "merryID", nickname: "merry", control_status: "human" },
        { player_order: 1, nickname: "Robotoids", is_bot: true, control_status: "ai" },
      ],
    },
    "GET /sessions/ring/file_accesses": [{ nickname: "pippin", year: 2400, created_at: "2026-12-28T10:00:00Z" }],
    "GET /sessions/ring/turn/2401/failure": {
      year: 2401,
      summary: "The orders of merry block the turn",
      attempts: [
        { orders: "all_orders", result: "blocking", engine_message: "Unable to open the file" },
        { orders: "one_player", player_order: 0, nickname: "merry", result: "blocking" },
      ],
    },
  });
  const dialog = page.locator(".dialog-overlay");
  const opens = async (name, title, ...buttons) => {
    for (const button of buttons) {
      await button.click();
    }
    await expect(dialog).toContainText(title);
    await page.screenshot({ path: testInfo.outputPath(`${name}.png`) });
    await page.keyboard.press("Escape");
    await expect(dialog).toHaveCount(0);
  };
  const button = (name) => page.getByRole("button", { name });
  const menu = page.locator(".header__user-btn");

  await signIn(page);
  await expect(page.locator(".session-card", { hasText: "Tower" })).toBeVisible();
  await page.screenshot({ path: testInfo.outputPath("sessions.png") });
  await opens("settings", "Settings", button("⚙"));
  await opens("create-session", "Create Session", button("Create Session"));
  await opens("races", "Hobbits", menu, page.getByText("My Races"));
  await opens("invitations", "pippin", menu, page.locator(".user-menu").getByText("Invitations"));
  await opens("api-key", "Change API Key", menu, page.getByText("Change API Key"));
  await opens("users", "pippin", button("👤"));
  await opens("create-user", "Create User", button("👤"), button("Create User"));

  await page.locator(".session-card", { hasText: "Tower" }).click();
  await page.screenshot({ path: testInfo.outputPath("session-prepared.png") });
  await opens("invite", "Invite User", button("Invite User"));
  await opens("rules", "Universe", button("Configure Rules"));
  await opens("add-bot", "Add Bot Player", button("+ Add Bot"));
  await opens("setup-race", "Setup My Race", button(/Setup My Race/));

  await button("< Back").click();
  await page.locator(".session-card", { hasText: "Ring" }).click();
  await expect(page.getByText("pippin", { exact: false }).first()).toBeVisible();
  await page.screenshot({ path: testInfo.outputPath("session-started.png") });
  await opens("view-rules", "Universe", button("View Rules"));
  await opens("backup", "Download Backup?", button(/Backup/).first());
  await opens("deadline", "Time for each turn", button("Set Deadline"));
  await opens("unblock", "Year 2401 is blocked", button("Unblock..."));
  await opens("turn", "2401", button(/^Year 2401/));
  await page.getByText(/Players \(2\)/).click();
  await opens("switch-to-ai", "Switch to AI Control", button("Switch to AI").first());
  expect(named("GET /sessions/ring/rules").length).toBeGreaterThan(0);
  expect(problems).toEqual([]);
});

test("a turn waits after its deadline, until the manager gives more time", async ({ page }) => {
  const players = [{ id: "a", user_profile_id: "merryID", ready: true }, { id: "b", user_profile_id: "pippinID", player_order: 1, ready: true }];
  const late = { minutes: 90, due_at: "2026-12-28T10:00:00Z", missed: true };
  let deadline = late;
  const { named } = await neper(page, {
    "GET /sessions": () => [session({ players, deadline })],
    "GET /sessions/ring": () => session({ players, deadline }),
    "GET /sessions/ring/turn/latest": { year: 2401, turn: { universe: base64("universe"), turn: base64("turn") } },
    "GET /sessions/ring/orders/2401": [
      { player_order: 0, nickname: "merry", submitted: true },
      { player_order: 1, nickname: "pippin" },
    ],
    "PUT /sessions/ring/deadline": ({ body }) => (deadline = { ...body, due_at: "2026-12-31T10:00:00Z" }),
    "DELETE /sessions/ring/deadline": () => {
      deadline = undefined;
      return {};
    },
  });
  await signIn(page);
  const card = page.locator(".session-card", { hasText: "Ring" });
  await expect(card).toContainText("Passed");
  await card.click();
  const detail = page.locator(".session-detail");
  await expect(detail).toContainText("The deadline has passed. Orders are missing from pippin.");
  await expect(detail).toContainText(/2026-12-28 \d\d:\d\d, 90 minutes per turn, then the turn waits for the managers/);

  const dialog = page.locator(".dialog-overlay");
  await page.getByRole("button", { name: "Set Deadline" }).first().click();
  await expect(dialog.getByLabel("Time for each turn")).toHaveValue("90");
  await dialog.getByLabel("Time for each turn").selectOption("3 days");
  await dialog.getByLabel("Replace missing players with AIs").check();
  await dialog.getByRole("button", { name: "Save" }).click();
  await expect(dialog).toHaveCount(0);
  await expect(detail).toContainText(/2026-12-31 \d\d:\d\d, 3 days per turn, then AIs replace missing players/);
  await expect(detail).not.toContainText("The deadline has passed");
  expect(named("PUT /sessions/ring/deadline").map(({ body }) => body)).toEqual([{ minutes: 4320, replace_missing: true }]);

  await page.getByRole("button", { name: "Set Deadline" }).click();
  await dialog.getByLabel("Time for each turn").selectOption("No deadline");
  await expect(dialog.getByRole("checkbox")).toHaveCount(0);
  await dialog.getByRole("button", { name: "Save" }).click();
  await expect(detail.locator(".session-detail__row", { hasText: "Deadline" })).toContainText("None");
  expect(named("DELETE /sessions/ring/deadline")).toHaveLength(1);
});

test("makes a race, and shows it again from its file", async ({ page }) => {
  const problems = [];
  page.on("pageerror", (error) => problems.push(error.message));
  page.on("response", (response) => response.status() >= 400 && !response.url().includes("/api/v1/") && problems.push(response.url()));
  const { answers, named } = await neper(page, {
    "POST /user_profiles/merryID/races": { id: "ents", user_id: "merryID", name_singular: "Ent", name_plural: "Ents" },
  });
  await signIn(page);
  await page.locator(".header__user-btn").click();
  await page.getByText("My Races").click();
  await page.getByRole("button", { name: "Create Race" }).click();
  const builder = page.locator(".dialog");
  await expect(builder).toContainText("Humanoid");
  await builder.getByText("Silicanoid", { exact: true }).click();
  await expect(builder.locator("input[type=text]").first()).toHaveValue("Silicanoid");
  await builder.locator("input[type=text]").nth(0).fill("Ent");
  await builder.locator("input[type=text]").nth(1).fill("Ents");
  await builder.locator(".dialog__footer .btn-primary").click();
  await expect.poll(() => named("POST /user_profiles/merryID/races").length).toBe(1);
  const [{ body }] = named("POST /user_profiles/merryID/races");
  expect(Buffer.from(body.data, "base64").subarray(2, 6).toString()).toBe("J3J3");

  answers["GET /user_profiles/merryID/races"] = [{ id: "ents", user_id: "merryID", name_singular: "Ent", name_plural: "Ents" }];
  answers["GET /user_profiles/merryID/races/ents"] = { id: "ents", ...body };
  await page.reload();
  await signIn(page);
  await page.locator(".header__user-btn").click();
  await page.getByText("My Races").click();
  await page.locator(".dialog").getByRole("button", { name: "View" }).click();
  await expect(page.locator(".dialog input[type=text]").first()).toHaveValue("Ent");
  expect(problems).toEqual([]);
});
