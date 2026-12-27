// Measures the client itself, once a turn is shown. Evaluated in the page by client-browsers.js and
// client-webkitgtk.py, that wait for the title "done" and read window.report.
(async () => {
  const frame = () => new Promise((resolve) => requestAnimationFrame(resolve));
  const pause = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));
  const lines = [];

  // The drawings: how many frames draw, and the longest time from the first shape to the last one.
  // It leaves out what the browser does after the script, that the time between frames shows.
  let drawings = [];
  let started = null;
  for (const name of ["fill", "stroke", "fillText"]) {
    const original = CanvasRenderingContext2D.prototype[name];
    CanvasRenderingContext2D.prototype[name] = function (...args) {
      const now = performance.now();
      if (started === null) {
        started = now;
        queueMicrotask(() => {
          drawings.push(performance.now() - started);
          started = null;
        });
      }
      return original.apply(this, args);
    };
  }

  // Runs `step` at each frame, then waits for the last drawing. Reports the time between frames.
  async function measure(name, frames, step) {
    await pause(250);
    drawings = [];
    const before = place();
    let moved = 0;
    const deltas = [];
    let last = await frame();
    const next = async () => {
      const now = await frame();
      deltas.push(now - last);
      last = now;
    };
    for (let i = 0; i < frames; i++) {
      step(i);
      await next();
      if (place() !== before) moved++;
    }
    const moving = [...deltas].sort((a, b) => a - b);
    deltas.length = 0;
    const end = performance.now() + 300;
    while (performance.now() < end) await next();
    const at = (part) => moving[Math.min(moving.length - 1, Math.floor(part * moving.length))].toFixed(0).padStart(4);
    const fps = (1000 * moving.length) / moving.reduce((a, b) => a + b, 0);
    lines.push(
      `${name.padEnd(28)} ${fps.toFixed(0).padStart(3)} fps, frames: median ${at(0.5)} ms, 95% ${at(0.95)} ms, longest ${at(1)} ms; after: longest ${Math.max(...deltas).toFixed(0).padStart(4)} ms; moved in ${String(moved).padStart(3)} frames, ${String(drawings.length).padStart(3)} drawings, longest ${Math.max(0, ...drawings).toFixed(0).padStart(3)} ms`,
    );
  }

  const map = () => document.getElementById("map");
  const place = () => `${map().dataset.x} ${map().dataset.y} ${map().dataset.scale}`;
  const send = (type, x, y) =>
    map().dispatchEvent(new PointerEvent(type, { clientX: x, clientY: y, pointerId: 1, pointerType: "mouse", button: type === "pointermove" ? -1 : 0, bubbles: true }));
  const button = (name) => [...document.querySelectorAll("button")].find((b) => b.textContent === name || b.title === name);
  const center = () => {
    const box = map().getBoundingClientRect();
    return [Math.round(box.left + box.width / 2), Math.round(box.top + box.height / 2)];
  };
  const wheel = (delta) => {
    const [clientX, clientY] = center();
    map().dispatchEvent(new WheelEvent("wheel", { deltaY: delta, clientX, clientY, bubbles: true, cancelable: true }));
  };

  // 10 pixels a frame, to the left and back: the border of the image is reached several times
  async function drag(name) {
    const [x, y] = center();
    send("pointerdown", x, y);
    await measure(name, 120, (i) => send("pointermove", x - 10 * (i < 60 ? i : 120 - i), y));
    send("pointerup", x, y);
  }

  await measure("nothing", 60, () => {});
  await drag("drag, whole map");
  await measure("zoom in and out", 120, (i) => wheel(i < 60 ? -30 : 30));
  // Just close enough for the names: the slowest drawing
  for (let i = 0; i < 4; i++) button("Zoom in (+)").click();
  await drag("drag, with names");
  button("Ships").click();
  await drag("drag, with names and ships");
  button("Show the whole map").click();
  for (const view of ["Minerals", "Value", "Population", "Normal"]) await measure(`view ${view}`, 1, () => button(view).click());
  await measure("select", 1, () => {
    const [x, y] = center();
    send("pointerdown", x, y);
    send("pointerup", x, y);
  });
  window.report = `${document.querySelector("canvas").width} x ${document.querySelector("canvas").height} pixels\n${lines.join("\n")}`;
  document.title = "done";
})().catch((error) => {
  window.report = `error: ${error.stack}`;
  document.title = "done";
});
