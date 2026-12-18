import type { ChordShape } from "./types";

export function diagram(shape: ChordShape, title: string): SVGSVGElement {
  if (shape.instrumentType === 9) return keyboard(shape, title);
  return fretboard(shape, title);
}

function fretboard(shape: ChordShape, title: string): SVGSVGElement {
  const stringCount = shape.instrumentType === 10 || shape.instrumentType === 12 ? 4 : Math.max(shape.frets.length, 6);
  const values = shape.frets.slice(0, stringCount).map(parseFret);
  while (values.length < stringCount) values.push(null);
  const played = values.filter((value): value is number => value !== null && value > 0);
  const minFret = played.length ? Math.min(...played) : 1;
  const maxFret = played.length ? Math.max(...played) : 0;
  const start = minFret > 1 && maxFret > 4 ? minFret : 1;
  const relativeMax = Math.max(0, maxFret - start + 1);
  const frets = relativeMax <= 4 ? 4 : Math.min(relativeMax, 6);
  const stringPitch = 20;
  const fretPitch = 26;
  const top = 10;
  const side = start === 1 ? 16 : 24;
  const width = side * 2 + stringPitch * (stringCount - 1);
  const height = top + fretPitch * frets + 30;
  const right = width - side;
  const gridBottom = top + fretPitch * frets;
  const markerY = gridBottom + 12;
  const svg = svgEl(width, height);
  svg.setAttribute("role", "img");
  svg.setAttribute("aria-label", `Diagrama de ${title}`);

  if (start === 1) {
    line(svg, side, top, right, top, 3, "#f4f4f5");
  } else {
    text(svg, side - 12, top + fretPitch / 2, `${start}fr`, "rgba(255,255,255,0.55)", 8);
  }

  for (let fret = start === 1 ? 1 : 0; fret <= frets; fret += 1) {
    const y = top + fret * fretPitch;
    line(svg, side, y, right, y, 1, "rgba(255,255,255,0.45)");
  }
  for (let string = 0; string < stringCount; string += 1) {
    const x = side + string * stringPitch;
    line(svg, x, top, x, gridBottom, 1, "rgba(255,255,255,0.85)");
    const value = values[string];
    if (value === null) {
      text(svg, x, markerY, "×", "#f4f4f5", 12);
      continue;
    }
    circle(svg, x, markerY, 4.5, false);
    if (value <= 0) continue;
    const relative = value - start + 1;
    if (relative < 1 || relative > frets) continue;
    const y = top + (relative - 0.5) * fretPitch;
    circle(svg, x, y, 7.5, true);
    text(svg, x, y, String(Math.max(1, Math.min(relative, 4))), "#111", 9);
  }
  return svg;
}

const WHITE_PITCHES = [1, 3, 5, 6, 8, 10, 12];
const BLACK_SLOTS: { pitch: number; after: number }[] = [
  { pitch: 2, after: 0 },
  { pitch: 4, after: 1 },
  { pitch: 7, after: 3 },
  { pitch: 9, after: 4 },
  { pitch: 11, after: 5 },
];
const NOTE_NAMES = ["", "C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];
const WHITE_KEY_WIDTH = 26;
const WHITE_KEY_HEIGHT = 96;
const BLACK_KEY_WIDTH = 16;
const BLACK_KEY_HEIGHT = 58;
const KEYBOARD_WIDTH = WHITE_KEY_WIDTH * 7;

let keyboardSeq = 0;

/** Pitch names under the keyboard, same order and separator as KeyboardKeysView. */
export function keyboardNoteLine(shape: ChordShape): string {
  return [...new Set(pitches(shape))]
    .sort((a, b) => a - b)
    .map((pitch) => NOTE_NAMES[pitch])
    .join("  ·  ");
}

function keyboard(shape: ChordShape, title: string): SVGSVGElement {
  const on = new Set(pitches(shape));
  const id = `kb${keyboardSeq += 1}`;
  const svg = svgEl(KEYBOARD_WIDTH, WHITE_KEY_HEIGHT);
  svg.setAttribute("role", "img");
  svg.setAttribute("aria-label", `Teclado de ${title}`);

  const defs = document.createElementNS("http://www.w3.org/2000/svg", "defs");
  const clip = document.createElementNS("http://www.w3.org/2000/svg", "clipPath");
  clip.id = id;
  const clipRect = document.createElementNS("http://www.w3.org/2000/svg", "rect");
  clipRect.setAttribute("width", String(KEYBOARD_WIDTH));
  clipRect.setAttribute("height", String(WHITE_KEY_HEIGHT));
  clipRect.setAttribute("rx", "6");
  clip.append(clipRect);
  const shadow = document.createElementNS("http://www.w3.org/2000/svg", "filter");
  shadow.id = `${id}-shadow`;
  shadow.setAttribute("x", "-20%");
  shadow.setAttribute("y", "-20%");
  shadow.setAttribute("width", "140%");
  shadow.setAttribute("height", "150%");
  const drop = document.createElementNS("http://www.w3.org/2000/svg", "feDropShadow");
  drop.setAttribute("dx", "0");
  drop.setAttribute("dy", "1");
  drop.setAttribute("stdDeviation", "0.6");
  drop.setAttribute("flood-color", "#000");
  drop.setAttribute("flood-opacity", "0.35");
  shadow.append(drop);
  defs.append(clip, shadow);
  svg.append(defs);

  const keys = document.createElementNS("http://www.w3.org/2000/svg", "g");
  keys.setAttribute("clip-path", `url(#${id})`);
  WHITE_PITCHES.forEach((pitch, index) => {
    const x = index * WHITE_KEY_WIDTH;
    const active = on.has(pitch);
    keys.append(...keyShape(x, 0, WHITE_KEY_WIDTH, WHITE_KEY_HEIGHT, 3, active ? "#6beb9e" : "#ffffff", active ? 0.88 : 0.92, "rgba(0,0,0,0.22)", 0.8));
    if (active) keys.append(dot(x + WHITE_KEY_WIDTH / 2, WHITE_KEY_HEIGHT - 8 - 3.5, 3.5, "rgba(0,0,0,0.55)"));
    keys.append(keyLabel(NOTE_NAMES[pitch], x + WHITE_KEY_WIDTH / 2, active ? 74 : 86, active));
  });
  for (const slot of BLACK_SLOTS) {
    const x = (slot.after + 1) * WHITE_KEY_WIDTH - BLACK_KEY_WIDTH / 2;
    const active = on.has(slot.pitch);
    const [fill, stroke] = keyShape(x, 0, BLACK_KEY_WIDTH, BLACK_KEY_HEIGHT, 2, active ? "#6beb9e" : "#171717", 1, "rgba(0,0,0,0.45)", 0.6);
    fill.setAttribute("filter", `url(#${id}-shadow)`);
    keys.append(fill, stroke);
    if (active) keys.append(dot(x + BLACK_KEY_WIDTH / 2, BLACK_KEY_HEIGHT - 6 - 2.5, 2.5, "rgba(0,0,0,0.65)"));
  }
  svg.append(keys);

  const rim = document.createElementNS("http://www.w3.org/2000/svg", "rect");
  rim.setAttribute("x", "0.5");
  rim.setAttribute("y", "0.5");
  rim.setAttribute("width", String(KEYBOARD_WIDTH - 1));
  rim.setAttribute("height", String(WHITE_KEY_HEIGHT - 1));
  rim.setAttribute("rx", "5.5");
  rim.setAttribute("fill", "none");
  rim.setAttribute("stroke", "rgba(244,244,245,0.18)");
  rim.setAttribute("stroke-width", "1");
  svg.append(rim);
  return svg;
}

function pitches(shape: ChordShape): number[] {
  return shape.frets.map((fret) => Number(fret)).filter((pitch) => pitch >= 1 && pitch <= 12);
}

/** Fill to the key edge, stroke drawn inside, matching SwiftUI strokeBorder. */
function keyShape(
  x: number,
  y: number,
  width: number,
  height: number,
  radius: number,
  fill: string,
  opacity: number,
  stroke: string,
  strokeWidth: number,
): [SVGRectElement, SVGRectElement] {
  const body = document.createElementNS("http://www.w3.org/2000/svg", "rect");
  body.setAttribute("x", String(x));
  body.setAttribute("y", String(y));
  body.setAttribute("width", String(width));
  body.setAttribute("height", String(height));
  body.setAttribute("rx", String(radius));
  body.setAttribute("fill", fill);
  body.setAttribute("fill-opacity", String(opacity));

  const inset = strokeWidth / 2;
  const edge = document.createElementNS("http://www.w3.org/2000/svg", "rect");
  edge.setAttribute("x", String(x + inset));
  edge.setAttribute("y", String(y + inset));
  edge.setAttribute("width", String(width - strokeWidth));
  edge.setAttribute("height", String(height - strokeWidth));
  edge.setAttribute("rx", String(Math.max(0, radius - inset)));
  edge.setAttribute("fill", "none");
  edge.setAttribute("stroke", stroke);
  edge.setAttribute("stroke-width", String(strokeWidth));
  return [body, edge];
}

function dot(cx: number, cy: number, radius: number, fill: string): SVGCircleElement {
  const node = document.createElementNS("http://www.w3.org/2000/svg", "circle");
  node.setAttribute("cx", String(cx));
  node.setAttribute("cy", String(cy));
  node.setAttribute("r", String(radius));
  node.setAttribute("fill", fill);
  return node;
}

function keyLabel(value: string, x: number, y: number, active: boolean): SVGTextElement {
  const node = document.createElementNS("http://www.w3.org/2000/svg", "text");
  node.setAttribute("x", String(x));
  node.setAttribute("y", String(y));
  node.setAttribute("fill", active ? "rgba(0,0,0,0.75)" : "rgba(0,0,0,0.35)");
  node.setAttribute("font-size", "8");
  node.setAttribute("font-weight", active ? "700" : "500");
  node.setAttribute("font-family", "ui-rounded, \"SF Pro Rounded\", \"SF Pro Text\", sans-serif");
  node.setAttribute("text-anchor", "middle");
  node.setAttribute("dominant-baseline", "central");
  node.textContent = value;
  return node;
}

function parseFret(token: string): number | null {
  if (token.toUpperCase() === "X") return null;
  const value = Number(token);
  return Number.isFinite(value) ? value : null;
}

function svgEl(width: number, height: number): SVGSVGElement {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("viewBox", `0 0 ${width} ${height}`);
  svg.setAttribute("width", String(width));
  svg.setAttribute("height", String(height));
  return svg;
}

function line(svg: SVGSVGElement, x1: number, y1: number, x2: number, y2: number, width: number, stroke: string) {
  const node = document.createElementNS("http://www.w3.org/2000/svg", "line");
  node.setAttribute("x1", String(x1));
  node.setAttribute("y1", String(y1));
  node.setAttribute("x2", String(x2));
  node.setAttribute("y2", String(y2));
  node.setAttribute("stroke", stroke);
  node.setAttribute("stroke-width", String(width));
  node.setAttribute("stroke-linecap", "round");
  svg.append(node);
}

function circle(svg: SVGSVGElement, cx: number, cy: number, r: number, filled: boolean) {
  const node = document.createElementNS("http://www.w3.org/2000/svg", "circle");
  node.setAttribute("cx", String(cx));
  node.setAttribute("cy", String(cy));
  node.setAttribute("r", String(r));
  node.setAttribute("fill", filled ? "#f4f4f5" : "none");
  node.setAttribute("stroke", "#f4f4f5");
  node.setAttribute("stroke-width", "1.2");
  svg.append(node);
}

function text(svg: SVGSVGElement, x: number, y: number, value: string, fill: string, size = 11) {
  const node = document.createElementNS("http://www.w3.org/2000/svg", "text");
  node.setAttribute("x", String(x));
  node.setAttribute("y", String(y));
  node.setAttribute("fill", fill);
  node.setAttribute("font-size", String(size));
  node.setAttribute("font-weight", "700");
  node.setAttribute("text-anchor", "middle");
  node.setAttribute("dominant-baseline", "central");
  node.textContent = value;
  svg.append(node);
}
