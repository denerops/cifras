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

function keyboard(shape: ChordShape, title: string): SVGSVGElement {
  const on = new Set(shape.frets.map((fret) => Number(fret)).filter((n) => n >= 1 && n <= 12));
  const whites = [1, 3, 5, 6, 8, 10, 12];
  const blacks: { pitch: number; after: number }[] = [
    { pitch: 2, after: 0 },
    { pitch: 4, after: 1 },
    { pitch: 7, after: 3 },
    { pitch: 9, after: 4 },
    { pitch: 11, after: 5 },
  ];
  const width = 7 * 18 + 8;
  const svg = svgEl(width, 78);
  svg.setAttribute("role", "img");
  svg.setAttribute("aria-label", `Teclado de ${title}`);
  whites.forEach((pitch, index) => {
    const rect = document.createElementNS("http://www.w3.org/2000/svg", "rect");
    rect.setAttribute("x", String(4 + index * 18));
    rect.setAttribute("y", "8");
    rect.setAttribute("width", "16");
    rect.setAttribute("height", "62");
    rect.setAttribute("rx", "2");
    rect.setAttribute("fill", on.has(pitch) ? "#6beb9e" : "#f4f4f5");
    svg.append(rect);
  });
  for (const black of blacks) {
    const rect = document.createElementNS("http://www.w3.org/2000/svg", "rect");
    rect.setAttribute("x", String(4 + black.after * 18 + 11));
    rect.setAttribute("y", "8");
    rect.setAttribute("width", "12");
    rect.setAttribute("height", "38");
    rect.setAttribute("rx", "1");
    rect.setAttribute("fill", on.has(black.pitch) ? "#4ade80" : "#18181b");
    svg.append(rect);
  }
  return svg;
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
