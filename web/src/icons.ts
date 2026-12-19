/** SF Symbol–aligned glyphs from `opensource_images/glyphs` (served under `public/glyphs`). */
const base = import.meta.env.BASE_URL;

export type IconName =
  | "back"
  | "house"
  | "search"
  | "sliders"
  | "chevron"
  | "heart"
  | "list"
  | "up"
  | "down"
  | "plus"
  | "minus"
  | "stop"
  | "check"
  | "copy"
  | "more"
  | "close"
  | "bookmark"
  | "trash"
  | "backward"
  | "forward"
  | "note"
  | "help"
  | "clear"
  | "book"
  | "mic"
  | "sun"
  | "play"
  | "pause"
  | "pencil"
  | "clock"
  | "guitars"
  | "speaker"
  | "chevron-left"
  | "chevron-right"
  | "house-fill"
  | "artists"
  | "tuner"
  | "metronome"
  | "settings"
  | "minus-circle"
  | "plus-circle"
  | "grid"
  | "share";

/** Web icon id → SF Symbol asset name (matches Mac `Image(systemName:)`). */
const SYMBOL: Record<IconName, string> = {
  back: "chevron.left",
  house: "house",
  search: "magnifyingglass",
  sliders: "slider.horizontal.3",
  chevron: "chevron.right",
  heart: "heart",
  list: "music.note.list",
  up: "chevron.up",
  down: "chevron.down",
  plus: "plus",
  minus: "minus",
  stop: "stop.fill",
  check: "checkmark",
  copy: "doc.on.doc",
  more: "ellipsis.circle",
  close: "xmark",
  bookmark: "bookmark",
  trash: "trash",
  backward: "backward.fill",
  forward: "forward.fill",
  note: "music.note",
  help: "questionmark.circle",
  clear: "xmark.circle.fill",
  sun: "sun.max",
  book: "book",
  mic: "mic",
  play: "play.fill",
  pause: "pause.fill",
  pencil: "pencil",
  clock: "clock",
  guitars: "guitars",
  speaker: "speaker.2",
  "chevron-left": "chevron.left",
  "chevron-right": "chevron.right",
  "house-fill": "house.fill",
  artists: "person.2.fill",
  tuner: "tuningfork",
  metronome: "metronome",
  settings: "gear",
  "minus-circle": "minus.circle.fill",
  "plus-circle": "plus.circle.fill",
  grid: "square.grid.2x2",
  share: "square.and.arrow.up",
};

const FILL_VARIANT: Partial<Record<IconName, string>> = {
  heart: "heart.fill",
  bookmark: "bookmark.fill",
  speaker: "speaker.2.fill",
};

/** Absolute URL so mask images resolve from the page, not from `assets/*.css`. */
export function glyphUrl(symbol: string): string {
  const relative = `${base}glyphs/${symbol}.png`;
  return new URL(relative, document.baseURI).href;
}

export function appIcon(name: IconName, filled = false): HTMLSpanElement {
  const symbol = filled && FILL_VARIANT[name] ? FILL_VARIANT[name]! : SYMBOL[name];
  const node = document.createElement("span");
  node.className = "sf-glyph";
  node.dataset.icon = name;
  node.setAttribute("aria-hidden", "true");
  setGlyphMask(node, symbol);
  return node;
}

export function setGlyphFilled(host: HTMLElement, name: IconName, filled: boolean): void {
  const glyph = host.querySelector<HTMLElement>(".sf-glyph");
  if (!glyph) return;
  const symbol = filled && FILL_VARIANT[name] ? FILL_VARIANT[name]! : SYMBOL[name];
  setGlyphMask(glyph, symbol);
}

function setGlyphMask(node: HTMLElement, symbol: string): void {
  node.style.setProperty("--sf-mask", `url("${glyphUrl(symbol)}")`);
}

/** @deprecated Use `appIcon`; kept as alias for incremental migration. */
export function svgIcon(name: IconName, filled = false): HTMLSpanElement {
  return appIcon(name, filled);
}