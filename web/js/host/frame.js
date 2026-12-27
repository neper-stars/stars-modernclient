// The window that shows this page in a frame (astrum) is signed in: it gives the tokens, never the API key.
//
// Question: { type: "stars-modernclient:token", id }
// Answer: the same with token, or with error (a text for the player).
import { BridgeError } from "../error.js";

const type = "stars-modernclient:token";
const patience = 15000; // ms
let last = 0;

export function tokenFromParent() {
  if (window.parent === window) {
    return Promise.reject(new BridgeError("signed-out", "Open this game from Astrum"));
  }
  last += 1;
  const id = last;
  return new Promise((resolve, reject) => {
    const stop = () => {
      clearTimeout(timer);
      window.removeEventListener("message", listen);
    };
    const listen = ({ source, data }) => {
      if (source !== window.parent || data?.type !== type || data.id !== id) {
        return;
      }
      if (typeof data.token === "string" && data.token) {
        stop();
        resolve(data.token);
      } else if (data.error) {
        stop();
        reject(new BridgeError("signed-out", String(data.error)));
      }
    };
    const timer = setTimeout(() => {
      stop();
      reject(new BridgeError("signed-out", "Astrum does not answer"));
    }, patience);
    window.addEventListener("message", listen);
    // The question holds no secret, and the origin of astrum depends on the system
    window.parent.postMessage({ type, id }, "*");
  });
}
