// Links the two Elm programs of the page: the interface of astrum (Main) and what answers it (Lobby).
// No decision is taken here: that is for Elm.
const zoomKey = "stars-modernclient.lobby-zoom";
const showZoom = (level) => document.documentElement.style.setProperty("--zoom-level", level);

let zoom = 100;
try {
  zoom = Number(localStorage.getItem(zoomKey)) || zoom;
} catch (error) {
  console.warn("The zoom cannot be read:", error);
}
showZoom(zoom);

const server = new URL("../..", document.baseURI).href.replace(/\/$/, "");
const page = globalThis.Elm.Main.init({ node: document.getElementById("app"), flags: { inBrowser: true } });
const portsWith = (method) => Object.keys(page.ports).filter((port) => page.ports[port][method]);
const ports = { asked: portsWith("subscribe"), received: portsWith("send") };
const lobby = globalThis.Elm.Lobby.init({ flags: { server, zoom, ports } });
const ask = (port, data) => lobby.ports.question.send({ port, data });

let socket;
const listen = ({ url, protocols }) => {
  const mine = new WebSocket(url.replace(/^http/, "ws"), protocols);
  const tell = (event, data) => mine === socket && lobby.ports.heard.send({ event, data });
  mine.onopen = () => tell("open", null);
  mine.onmessage = ({ data }) => tell("message", data);
  mine.onclose = () => tell("close", null);
  stopListening();
  socket = mine;
};
const stopListening = () => {
  const old = socket;
  socket = undefined;
  old?.close();
};

const notify = ({ title, body }) => {
  try {
    const notification = new Notification(title, { body });
    notification.onclick = () => {
      focus();
      notification.close();
    };
  } catch (error) {
    console.warn("Notifications cannot be shown here:", error);
  }
};

// The rules of the races, in Go: only loaded when the player opens the race builder
let engine;
const startEngine = async () => {
  await import("../wasm_exec.js");
  const go = new globalThis.Go();
  const response = await fetch("races.wasm");
  if (!response.ok) {
    throw new Error(`The engine cannot be loaded (${response.status})`);
  }
  const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(), go.importObject);
  go.run(instance);
  return globalThis.starsEngine.races;
};
const compute = async ({ id, name, argument }) => {
  let result;
  try {
    engine ??= startEngine();
    result = (await engine)[name](argument);
  } catch (error) {
    engine = undefined; // the next question tries again
    result = { error: { message: error.message } };
  }
  lobby.ports.computed.send({ id, result });
};

const tasks = {
  compute,
  listen,
  stopListening,
  askToNotify: () => globalThis.Notification?.permission === "default" && Notification.requestPermission(),
  notify: (notification) => globalThis.Notification?.permission === "granted" && notify(notification),
  problem: (text) => console.error(text),
  clearSelection: () => getSelection().removeAllRanges(),
  copy: (text) => navigator.clipboard.writeText(text).catch((error) => console.error("Failed to copy:", error)),
  zoom(level) {
    showZoom(level);
    try {
      localStorage.setItem(zoomKey, level);
    } catch (error) {
      console.warn("The zoom cannot be saved:", error);
    }
  },
};
lobby.ports.browser.subscribe(({ task, value }) => tasks[task](value));

const waiting = new Map(); // questions of the frame that plays the turns
let last = 0;

lobby.ports.answer.subscribe(({ port, data }) => {
  if (port === "tokenReceived") {
    waiting.get(data.id)?.(data);
    waiting.delete(data.id);
  } else {
    page.ports[port]?.send(data);
  }
});

for (const port of ports.asked) {
  page.ports[port].subscribe((data) => ask(port, data ?? null));
}

// The page that plays the turns, and no other, gets tokens (web/js/host/frame.js)
addEventListener("message", ({ data, origin, source }) => {
  const frame = document.getElementById("stars-browser-iframe");
  if (data?.type !== "stars-modernclient:token" || origin !== location.origin || source !== frame?.contentWindow) {
    return;
  }
  last += 1;
  waiting.set(last, ({ ok, error }) => source.postMessage({ type: data.type, id: data.id, token: ok, error }, origin));
  ask("getToken", { id: last });
});
