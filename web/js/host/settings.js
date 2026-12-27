// Keeps the settings of the interface in this browser, for every game. Without them the client still
// works, so a storage that is full, refused or damaged is not an error for the player.
const key = "stars-modernclient.settings";

export function loadSettings() {
  try {
    return JSON.parse(localStorage.getItem(key));
  } catch (error) {
    console.warn("The settings cannot be read:", error);
    return null;
  }
}

export function saveSettings(settings) {
  try {
    localStorage.setItem(key, JSON.stringify(settings));
  } catch (error) {
    console.warn("The settings cannot be saved:", error);
  }
}
