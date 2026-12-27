import { readFile } from "node:fs/promises";
import { createServer } from "node:http";

import { expect, test } from "@playwright/test";

const answer = "**/api/v1/sessions/my%20game/turn/latest/state";
const example = await readFile(new URL("../../web/tests/Example.elm", import.meta.url), "utf8");
const turn = example.slice(example.indexOf('"""') + 3, example.lastIndexOf('"""')).trim().replaceAll("\\\\", "\\");

// Astrum: another origin, with the page of neper in a frame. A real server, because Chromium does not
// let a page made by page.route show one of this computer.
let outer;
let body = "";
test.beforeAll(async () => {
  outer = createServer((request, response) => response.writeHead(200, { "Content-Type": "text/html" }).end(body));
  await new Promise((resolve) => outer.listen(0, "127.0.0.1", resolve));
});
test.afterAll(() => outer.close());

async function astrum(page, baseURL, reply) {
  body = `<iframe src="${baseURL}/play.html?session=my%20game" style="width: 1200px; height: 650px"></iframe>
    <script>
      let asked = 0;
      addEventListener("message", ({ source, origin, data }) => {
        if (data.type !== "stars-modernclient:token" || origin !== "${baseURL}") return;
        asked += 1;
        source.postMessage({ ...data, id: data.id + 1, token: "answer to another question" }, origin);
        source.postMessage({ ...data, ...(${reply})(asked) }, origin);
      });
    </script>`;
  await page.goto(`http://127.0.0.1:${outer.address().port}/`);
  return page.frameLocator("iframe");
}

test("opens the latest turn of the session, with a token of astrum", async ({ page, baseURL }) => {
  const tokens = [];
  await page.route(answer, (route) => {
    tokens.push(route.request().headers().authorization);
    return route.fulfill({ contentType: "application/json", body: turn });
  });
  const client = await astrum(page, baseURL, `() => ({ token: "short" })`);
  await expect(client.locator("#map[data-scale]")).toBeVisible();
  await expect(client.getByText(`Year: ${JSON.parse(turn).year}`)).toBeVisible();
  await expect(client.getByRole("button", { name: "Open..." })).toHaveCount(0);
  expect(tokens).toEqual(["Bearer short"]);
});

test("explains a problem of the server, and asks another token to try again", async ({ page, baseURL }) => {
  await page.route(answer, (route) =>
    route.request().headers().authorization === "Bearer token2"
      ? route.fulfill({ contentType: "application/json", body: turn })
      : route.fulfill({ status: 404, contentType: "application/json", body: `{"code": 404, "message": "turn not found"}` }),
  );
  const client = await astrum(page, baseURL, `(asked) => ({ token: "token" + asked })`);
  await expect(client.getByRole("alert")).toContainText("turn not found");
  await client.getByRole("button", { name: "Retry" }).click();
  await expect(client.locator("#map[data-scale]")).toBeVisible();
  await expect(client.getByRole("alert")).toHaveCount(0);
});

test("tells that astrum is not connected", async ({ page, baseURL }) => {
  const client = await astrum(page, baseURL, `() => ({ error: "not connected to server" })`);
  await expect(client.getByRole("alert")).toContainText("not connected to server");
});

test("needs astrum", async ({ page }) => {
  await page.goto("/play.html?session=my%20game");
  await expect(page.getByRole("alert")).toContainText("Astrum");
});
