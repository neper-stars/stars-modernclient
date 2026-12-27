// Keeps the orders that the player did not send yet in this browser: one draft for each player of a game.
const prefix = "stars-modernclient.draft";

const key = ({ id, player }) => `${prefix}.${id}.${player}`;

/** Null when there is none for this year. The orders of another year have no meaning any more. */
export function loadDraft(turn) {
  try {
    const saved = JSON.parse(localStorage.getItem(key(turn)));
    return saved?.year === turn.year ? saved.draft : null;
  } catch (error) {
    console.warn("The orders of this browser cannot be read:", error);
    return null;
  }
}

/** Throws when the browser refuses: the player must know that their orders are only on this page. */
export function saveDraft(turn, draft) {
  localStorage.setItem(key(turn), JSON.stringify({ year: turn.year, draft }));
}
