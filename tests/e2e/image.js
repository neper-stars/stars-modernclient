// The image of the map once it is drawn: the page changes first, and the canvas some frames later.
export function mapImage(page) {
  return page.locator("#map canvas").evaluate(async (canvas) => {
    const frame = () => new Promise((resolve) => requestAnimationFrame(resolve));
    // The canvas starts empty, with the size of any canvas
    const pixel = () => canvas.getContext("2d").getImageData(0, 0, 1, 1).data[3];
    while (pixel() === 0) await frame();
    let last = null;
    for (let same = 0; same < 5; ) {
      await frame();
      const image = canvas.toDataURL();
      same = image === last ? same + 1 : 0;
      last = image;
    }
    // Short, or a failure prints the whole image
    const hash = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(last));
    return `${canvas.width}x${canvas.height} ${[...new Uint8Array(hash)].map((byte) => byte.toString(16).padStart(2, "0")).join("")}`;
  });
}
