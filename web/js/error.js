/**
 * An error the interface can tell from others by its code.
 */
export class BridgeError extends Error {
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}
