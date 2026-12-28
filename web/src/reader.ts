import type { Chord, ChordShape, SongDocument, Token } from "./types";
import { simplified, transposeChord } from "./transpose";
import { diagram, keyboardNoteLine } from "./fretboard";
import { songPrefs, type UserState } from "./prefs";
import { midiNotes, playChord, stopChord } from "./chord-sound";
import { appIcon, setGlyphFilled } from "./icons";
import { isMobileViewport } from "./viewport";

export interface ReaderOptions {
  user: UserState;
  shapeIndex: Record<string, number>;
  page: number;
  onShape: (name: string, delta: number) => void;
  header?: HTMLElement;
}

export function renderSong(root: HTMLElement, song: SongDocument, options: ReaderOptions): number {
  dismissChordPopover();
  const prefs = songPrefs(options.user, song.id);
  const transpose = prefs.transpose;
  const hideTab = prefs.hideTablature || options.user.hideTablature;
  const mode = readingMode(options.user);
  const lines = linesOf(song.tokens, hideTab, mode);
  const columns = options.user.scrollMode === "pages" ? options.user.columnCount : 1;
  const viewport = document.getElementById("outlet")?.clientHeight || window.innerHeight - 52;
  const available = Math.max(viewport - 12 - 86 - 8, 48);
  const linesPerColumn = Math.max(1, Math.floor((available + 6) / (options.user.fontSize * 1.25 + 6)));
  const pageSize = linesPerColumn * columns;
  const pageCount = options.user.scrollMode === "pages" ? Math.max(1, Math.ceil(lines.length / pageSize)) : 1;
  const page = Math.min(options.page, pageCount - 1);
  const visible = options.user.scrollMode === "pages" ? lines.slice(page * pageSize, (page + 1) * pageSize) : lines;

  root.replaceChildren();
  const scroll = document.createElement("div");
  scroll.className = "sheet-scroll";
  const sheet = document.createElement("div");
  sheet.className = options.user.scrollMode === "pages" ? "sheet centered" : "sheet";
  sheet.style.fontSize = `${options.user.fontSize}px`;
  const perColumn = options.user.scrollMode === "pages" ? linesPerColumn : Math.max(visible.length, 1);
  for (let index = 0; index < columns; index += 1) {
    const slice = visible.slice(index * perColumn, (index + 1) * perColumn);
    if (!slice.length) continue;
    const column = document.createElement("div");
    column.className = "sheet-col";
    if (index === 0 && options.header) column.append(options.header);
    const wrapColumns = wrapColumnCount(options);
    let cursor = 0;
    while (cursor < slice.length) {
      const group = wrapColumns > 0 ? collectChordGroup(slice, cursor) : null;
      if (group) {
        emitWrappedGroup(column, song, group.chordLines, group.lyricLine, transpose, options, wrapColumns);
        cursor += group.chordLines.length + (group.lyricLine ? 1 : 0);
      } else {
        column.append(lineRow(song, slice[cursor], transpose, options));
        cursor += 1;
      }
    }
    sheet.append(column);
  }
  scroll.append(sheet);
  root.append(scroll);

  if (!options.user.hideDiagrams && mode !== "lyrics") {
    const rail = document.createElement("aside");
    rail.className = "rail";
    const seen = new Set<string>();
    const repeatChords = isMobileViewport();
    for (const token of song.tokens) {
      if (token.type !== "chord" || !token.value) continue;
      if (!repeatChords) {
        if (seen.has(token.value)) continue;
        seen.add(token.value);
      }
      const chord = findChord(song, token.value);
      const shapes = shapesFor(chord, options.user.instrument);
      if (!shapes.length) continue;
      const card = document.createElement("div");
      card.className = "diagram";
      card.dataset.chord = token.value;
      card.append(diagramStack(song, token.value, transpose, options));
      rail.append(card);
    }
    if (rail.childElementCount) {
      const size = measureRailCards(rail);
      const metrics = railMetrics(rail.childElementCount, size.width, size.height);
      rail.style.width = `${metrics.railWidth}px`;
      rail.style.flex = "none";
      rail.style.gridTemplateColumns = `repeat(${metrics.columns}, ${metrics.width}px)`;
      rail.style.gridAutoRows = `${metrics.height}px`;
      for (const card of rail.querySelectorAll<HTMLElement>(".diagram")) {
        card.style.width = `${metrics.width}px`;
        card.style.height = `${metrics.height}px`;
        card.style.overflow = "hidden";
        const stack = card.firstElementChild;
        if (stack instanceof HTMLElement && metrics.scale < 0.995) {
          stack.style.width = `${size.width}px`;
          stack.style.transform = `scale(${metrics.scale})`;
          stack.style.transformOrigin = "top left";
        }
      }
      root.prepend(rail);
    }
  }
  return pageCount;
}

export function dismissChordPopover(): void {
  document.removeEventListener("pointerdown", dismissPopoverOnOutside, true);
  popover?.remove();
  popover = null;
  window.clearTimeout(hideTimer);
  stopChord();
}

export function songText(song: SongDocument, transpose: number, simplifyChords: boolean): string {
  return linesOf(song.tokens, false, "full")
    .map((line) =>
      line
        .map((token) => {
          if (token.type === "chord" || token.type === "tablatureChord") {
            return shownName(token.value ?? "", transpose, simplifyChords);
          }
          return token.value ?? "";
        })
        .join(""),
    )
    .join("\n");
}

function wrapColumnCount(options: ReaderOptions): number {
  if (!isMobileViewport()) return 0;
  const ctx = document.createElement("canvas").getContext("2d");
  if (!ctx) return 0;
  ctx.font = `${options.user.fontSize}px ui-monospace, "SF Mono", Menlo, monospace`;
  const charWidth = ctx.measureText("0000000000").width / 10;
  if (!(charWidth > 0)) return 0;
  const avail = (document.getElementById("outlet")?.clientWidth || window.innerWidth) - 32;
  return Math.max(8, Math.floor(avail / charWidth));
}

function isPureLyric(line: Token[]): boolean {
  return line.length > 0 && line.every((token) => token.type === "text") && line.some((token) => (token.value ?? "").trim());
}

function collectChordGroup(lines: Token[][], start: number): { chordLines: Token[][]; lyricLine: Token[] | null } | null {
  const first = lines[start];
  if (!first || !isChordOnly(first) || isTabDecoration(first) || isStringStaff(first)) return null;
  const chordLines = [first];
  let next = start + 1;
  while (
    next < lines.length
    && isChordOnly(lines[next])
    && !isTabDecoration(lines[next])
    && !isStringStaff(lines[next])
  ) {
    chordLines.push(lines[next]);
    next += 1;
  }
  const lyricLine = next < lines.length && isPureLyric(lines[next]) ? lines[next] : null;
  return { chordLines, lyricLine };
}

interface ChordPos {
  name: string;
  col: number;
  len: number;
}

function chordPositions(line: Token[], transpose: number, options: ReaderOptions): ChordPos[] {
  const result: ChordPos[] = [];
  let col = 0;
  for (const token of line) {
    if (token.type === "chord" || token.type === "tablatureChord") {
      const name = token.value ?? "";
      const len = shownName(name, transpose, options.user.simplifyChords).length;
      result.push({ name, col, len });
      col += len;
    } else {
      col += (token.value ?? "").length;
    }
  }
  return result;
}

// CifraClub-style paired wrap: slice the chord line(s) and the lyric line at
// the same columns and interleave the chunks, so a wrapped pair stays
// chord-chunk / lyric-chunk aligned instead of mixing into one flow.
function emitWrappedGroup(
  column: HTMLElement,
  song: SongDocument,
  chordLines: Token[][],
  lyricLine: Token[] | null,
  transpose: number,
  options: ReaderOptions,
  cols: number,
) {
  const lyric = lyricLine ? lyricLine.map((token) => token.value ?? "").join("") : "";
  const chordSets = chordLines.map((line) => chordPositions(line, transpose, options));
  const pointers = chordSets.map(() => 0);
  let offset = 0;
  let first = true;
  for (;;) {
    if (!first) {
      while (offset < lyric.length && lyric[offset] === " ") offset += 1;
    }
    first = false;
    const hasLyric = offset < lyric.length;
    const hasChords = chordSets.some((set, index) => pointers[index] < set.length);
    if (!hasLyric && !hasChords) break;
    const limit = offset + cols;
    let lyricEnd = offset;
    if (hasLyric) {
      if (lyric.length <= limit) {
        lyricEnd = lyric.length;
      } else {
        const space = lyric.lastIndexOf(" ", limit - 1);
        lyricEnd = space > offset ? space : limit;
      }
      // A chord crossing the width limit moves whole to the next chunk;
      // pull the lyric break back to the last space before it when there
      // is one, so the word under the chord stays with the chord.
      for (const set of chordSets) {
        const crossing = set.find(
          (chord) => chord.col > offset && chord.col < limit && chord.col + chord.len > limit,
        );
        if (crossing) {
          const space = lyric.lastIndexOf(" ", crossing.col - 1);
          lyricEnd = Math.min(lyricEnd, space > offset ? space : crossing.col);
          break;
        }
      }
      if (lyricEnd <= offset) lyricEnd = offset + cols;
    }
    const isFinalLyric = !hasLyric || lyricEnd >= lyric.length;
    let consumedAny = false;
    for (let index = 0; index < chordLines.length; index += 1) {
      const set = chordSets[index];
      const row = document.createElement("div");
      row.className = "line paired";
      let cursor = offset;
      let consumedHere = false;
      while (pointers[index] < set.length) {
        const chord = set[pointers[index]];
        const consume = hasLyric && !isFinalLyric
          ? chord.col < lyricEnd
          : chord.col < limit && (chord.col + chord.len <= limit || !consumedHere);
        if (!consume) break;
        if (chord.col > cursor) row.append(document.createTextNode(" ".repeat(chord.col - cursor)));
        row.append(chordBadge(song, chord.name, transpose, options));
        cursor = Math.max(cursor, chord.col + chord.len);
        pointers[index] += 1;
        consumedHere = true;
        consumedAny = true;
      }
      if (consumedHere) column.append(row);
    }
    if (hasLyric && lyricEnd > offset) {
      const row = document.createElement("div");
      row.className = "line paired";
      row.append(document.createTextNode(lyric.slice(offset, Math.min(lyricEnd, lyric.length))));
      column.append(row);
    }
    const advanced = hasLyric ? lyricEnd : limit;
    if (advanced <= offset && !consumedAny) break;
    offset = advanced;
  }
}

function lineRow(song: SongDocument, line: Token[], transpose: number, options: ReaderOptions): HTMLElement {
  const row = document.createElement("div");
  row.className = "line";
  if (isTabDecoration(line)) {
    row.classList.add("tab-decoration");
    row.textContent = lineText(line);
    return row;
  }
  if (isStringStaff(line)) {
    row.classList.add("tab-staff");
    const parsed = parseStaff(lineText(line));
    if (parsed.label) {
      const label = document.createElement("span");
      label.className = "tab-label";
      label.textContent = parsed.label;
      const bar = document.createElement("span");
      bar.className = "tab-bar";
      bar.textContent = "|";
      row.append(label, bar);
    }
    for (const cell of parsed.cells) {
      const span = document.createElement("span");
      if (cell.kind === "gap") {
        span.className = "tab-gap";
        span.textContent = "-";
      } else if (cell.kind === "bar") {
        span.className = "tab-bar";
        span.textContent = "|";
      } else {
        span.className = cell.kind === "fret" ? "tab-fret" : "tab-tech";
        span.textContent = cell.text;
      }
      row.append(span);
    }
    return row;
  }
  if (line.length === 0) row.append(document.createTextNode(" "));
  const flow = isMobileViewport() && line.some((token) => token.type === "chord" || token.type === "tablatureChord");
  if (flow) row.classList.add("flow");
  for (const token of line) {
    if (token.type === "text" || token.type === "tablatureText") {
      if (flow) appendFlowText(row, token.value ?? "");
      else row.append(document.createTextNode(token.value ?? ""));
    } else if (token.type === "chord" || token.type === "tablatureChord") {
      row.append(chordBadge(song, token.value ?? "", transpose, options));
    }
  }
  return row;
}

function appendFlowText(row: HTMLElement, text: string) {
  let word = "";
  const flush = () => {
    if (!word) return;
    for (let index = 0; index < word.length; index += 24) {
      const piece = document.createElement("span");
      piece.className = "flow-piece";
      piece.textContent = word.slice(index, index + 24);
      row.append(piece);
    }
    word = "";
  };
  for (const character of text) {
    if (/\s/.test(character)) {
      flush();
      const last = row.lastElementChild;
      if (last?.classList.contains("flow-space")) last.textContent = `${last.textContent ?? ""}${character}`;
      else {
        const space = document.createElement("span");
        space.className = "flow-space";
        space.textContent = character;
        row.append(space);
      }
    } else word += character;
  }
  flush();
}

function lineText(line: Token[]): string {
  return line.map((token) => (token.type === "text" || token.type === "tablatureText" ? token.value ?? "" : "")).join("");
}

function isTabDecoration(line: Token[]): boolean {
  const text = lineText(line).trim();
  return text.length > 0 && [...text].every((char) => char === "↓" || char === "↑" || /\s/.test(char));
}

function isStringStaff(line: Token[]): boolean {
  const text = lineText(line).trim();
  if (/^[EADGBCe]\|/.test(text)) return true;
  const tablature = line.some((token) => token.type === "tablatureText" || token.type === "tablatureChord");
  return tablature && text.includes("|") && (text.includes("-") || /\d/.test(text));
}

function parseStaff(raw: string): { label: string; cells: { kind: "gap" | "bar" | "fret" | "technique"; text: string }[] } {
  const trimmed = raw.trim();
  let label = "";
  let body = trimmed;
  const pipe = trimmed.indexOf("|");
  if (pipe >= 0) {
    const prefix = trimmed.slice(0, pipe).trim();
    if (prefix.length === 1 && "EADGBCe".includes(prefix)) {
      label = prefix;
      body = trimmed.slice(pipe);
    }
  }
  const cells: { kind: "gap" | "bar" | "fret" | "technique"; text: string }[] = [];
  let index = 0;
  while (index < body.length) {
    const character = body[index];
    if (character === "|") {
      cells.push({ kind: "bar", text: "|" });
      index += 1;
      continue;
    }
    if (character === "-" || /\s/.test(character)) {
      cells.push({ kind: "gap", text: "-" });
      index += 1;
      continue;
    }
    let mark = character;
    index += 1;
    while (index < body.length) {
      const next = body[index];
      if (next === "-" || next === "|" || /\s/.test(next)) break;
      mark += next;
      index += 1;
    }
    cells.push({ kind: /\d/.test(mark) ? "fret" : "technique", text: mark });
  }
  return { label, cells };
}

function chordBadge(song: SongDocument, name: string, transpose: number, options: ReaderOptions): HTMLElement {
  const badge = document.createElement("span");
  badge.className = "chord";
  badge.textContent = shownName(name, transpose, options.user.simplifyChords);
  badge.addEventListener("mouseenter", () => showPopover(badge, song, name, transpose, options));
  badge.addEventListener("mouseleave", () => scheduleHide());
  badge.addEventListener("click", (event) => {
    event.stopPropagation();
    showPopover(badge, song, name, transpose, options);
  });
  return badge;
}

let popover: HTMLElement | null = null;
let hideTimer = 0;

function showPopover(
  badge: HTMLElement,
  song: SongDocument,
  name: string,
  transpose: number,
  options: ReaderOptions,
): void {
  window.clearTimeout(hideTimer);
  const chord = findChord(song, name);
  const shapes = shapesFor(chord, options.user.instrument);
  const label = shownName(name, transpose, options.user.simplifyChords);
  if (!popover) {
    popover = document.createElement("div");
    popover.className = "chord-popover";
    popover.addEventListener("mouseenter", () => window.clearTimeout(hideTimer));
    popover.addEventListener("mouseleave", () => scheduleHide());
    document.body.append(popover);
  }
  popover.replaceChildren();
  if (!shapes.length) {
    const title = document.createElement("strong");
    title.textContent = label;
    const note = document.createElement("p");
    note.textContent = "Sem diagrama para este instrumento.";
    popover.append(title, note);
  } else {
    popover.append(diagramStack(song, name, transpose, options, () => {
      showPopover(badge, song, name, transpose, options);
    }));
  }
  popover.style.visibility = "hidden";
  const rect = badge.getBoundingClientRect();
  const width = popover.offsetWidth || 160;
  const height = popover.offsetHeight || 140;
  const left = Math.min(Math.max(8, rect.left + rect.width / 2 - width / 2), window.innerWidth - width - 8);
  const above = rect.top - height - 4;
  const top = above >= 58 ? above : rect.bottom + 4;
  popover.style.left = `${left}px`;
  popover.style.top = `${Math.min(top, window.innerHeight - height - 8)}px`;
  popover.style.visibility = "visible";
  window.setTimeout(() => document.addEventListener("pointerdown", dismissPopoverOnOutside, true), 0);
}

function dismissPopoverOnOutside(event: PointerEvent) {
  const target = event.target as HTMLElement | null;
  if (target?.closest(".chord-popover, .chord")) return;
  dismissChordPopover();
}

function applyShape(song: SongDocument, name: string, delta: number, transpose: number, options: ReaderOptions): void {
  options.onShape(name, delta);
  const shapes = shapesFor(findChord(song, name), options.user.instrument);
  const shape = shapes[shapeSlot(options.shapeIndex[name] ?? 0, shapes.length)];
  const card = document.querySelector<HTMLElement>(`.rail [data-chord="${CSS.escape(name)}"]`);
  if (!card || !shape) return;
  const index = shapeSlot(options.shapeIndex[name] ?? 0, shapes.length);
  const label = shownName(name, transpose, options.user.simplifyChords);
  card.querySelector(".chord-figure svg")?.replaceWith(diagram(shape, label));
  syncKeyboardNotes(card, shape);
  const count = card.querySelector(".shape-count");
  if (count) {
    count.textContent = `${index + 1} / ${shapes.length}`;
    count.setAttribute("aria-label", `Posição ${index + 1} de ${shapes.length}`);
  }
}

function diagramStack(
  song: SongDocument,
  name: string,
  transpose: number,
  options: ReaderOptions,
  refresh?: () => void,
): HTMLElement {
  const shapes = shapesFor(findChord(song, name), options.user.instrument);
  const index = shapeSlot(options.shapeIndex[name] ?? 0, shapes.length);
  const shape = shapes[index];
  const label = shownName(name, transpose, options.user.simplifyChords);
  const stack = document.createElement("div");
  stack.className = "diagram-stack";
  const row = document.createElement("div");
  row.className = "diagram-row";
  const cycle = (delta: number) => {
    applyShape(song, name, delta, transpose, options);
    refresh?.();
  };
  if (shapes.length > 1) {
    row.append(cycleButton("left", "Posição anterior", () => cycle(-1)));
  }
  row.append(chordFigure(shape, label, options.user.instrument));
  if (shapes.length > 1) {
    row.append(cycleButton("right", "Próxima posição", () => cycle(1)));
  }
  stack.append(row);
  if (midiNotes(shape, options.user.instrument, transpose, song.capo).length) {
    const speaker = document.createElement("button");
    speaker.type = "button";
    speaker.className = "speaker";
    speaker.setAttribute("aria-label", "Tocar acorde");
    speaker.append(speakerIcon());
    speaker.addEventListener("click", (event) => {
      event.stopPropagation();
      const current = shapes[shapeSlot(options.shapeIndex[name] ?? 0, shapes.length)];
      speaker.classList.add("playing");
      setGlyphFilled(speaker, "speaker", true);
      speaker.disabled = true;
      void playChord(current, options.user.instrument, transpose, song.capo).finally(() => {
        speaker.classList.remove("playing");
        setGlyphFilled(speaker, "speaker", false);
        speaker.disabled = false;
      });
    });
    stack.append(speaker);
  }
  if (shapes.length > 1) {
    const count = document.createElement("p");
    count.className = "shape-count";
    count.textContent = `${index + 1} / ${shapes.length}`;
    count.setAttribute("aria-label", `Posição ${index + 1} de ${shapes.length}`);
    stack.append(count);
  }
  return stack;
}

function syncKeyboardNotes(root: ParentNode, shape: ChordShape): void {
  const figure = root.querySelector(".chord-figure.keyboard");
  if (!figure) return;
  const line = keyboardNoteLine(shape);
  let notes = figure.querySelector(".keyboard-notes");
  if (!line) {
    notes?.remove();
    return;
  }
  if (!notes) {
    notes = document.createElement("span");
    notes.className = "keyboard-notes";
    figure.querySelector(".diagram-caption")?.before(notes);
  }
  notes.textContent = line;
}

function chordFigure(shape: ChordShape, label: string, instrument: number): HTMLElement {
  const figure = document.createElement("span");
  figure.className = instrument === 9 ? "chord-figure keyboard" : "chord-figure";
  const title = document.createElement("span");
  title.className = "diagram-title";
  title.textContent = label;
  const caption = document.createElement("span");
  caption.className = "diagram-caption";
  caption.textContent = instrumentCaption(instrument);
  figure.append(title, diagram(shape, label));
  if (instrument === 9) {
    const notes = keyboardNoteLine(shape);
    if (notes) {
      const line = document.createElement("span");
      line.className = "keyboard-notes";
      line.textContent = notes;
      figure.append(line);
    }
  }
  figure.append(caption);
  return figure;
}

function instrumentCaption(id: number): string {
  if (id === 12) return "Cavaco";
  if (id === 10) return "Ukulele";
  if (id === 9) return "Teclado";
  return "Violão / Guitarra";
}

function measureRailCards(rail: HTMLElement): { width: number; height: number } {
  const probe = document.createElement("div");
  probe.style.cssText = "position:absolute;left:-9999px;top:0;visibility:hidden;";
  probe.append(rail);
  document.body.append(probe);
  let width = 0;
  let height = 0;
  for (const card of rail.querySelectorAll<HTMLElement>(".diagram")) {
    width = Math.max(width, card.offsetWidth);
    height = Math.max(height, card.offsetHeight);
  }
  probe.remove();
  return { width: Math.max(width, 1), height: Math.max(height, 1) };
}

function railMetrics(itemCount: number, cardWidth: number, cardHeight: number) {
  const spacing = 8;
  const viewportWidth = window.innerWidth;
  const lyricsFloor = viewportWidth < 700 ? 160 : 340;
  const maxRail = Math.max(0, Math.min(viewportWidth * 0.5, viewportWidth - lyricsFloor));
  const inner = Math.max(0, maxRail - 12);
  const minimumScale = viewportWidth < 700 ? 0.62 : 1;
  const scale = inner > 0 && cardWidth > inner ? Math.max(minimumScale, inner / cardWidth) : 1;
  const width = cardWidth * scale;
  const height = cardHeight * scale;
  const viewportHeight = document.getElementById("outlet")?.clientHeight || window.innerHeight - 52;
  const usable = Math.max(height, viewportHeight - 8 - 12);
  const rows = Math.max(1, Math.floor((usable + spacing) / (height + spacing)));
  const needed = Math.max(1, Math.ceil(itemCount / rows));
  const fitted = inner > 0 ? Math.max(1, Math.floor((inner + spacing) / (width + spacing))) : 1;
  const columns = Math.min(needed, fitted);
  return {
    columns,
    scale,
    width,
    height,
    railWidth: columns * width + Math.max(0, columns - 1) * spacing + 12,
  };
}

function cycleButton(direction: "left" | "right", label: string, action: () => void): HTMLButtonElement {
  const button = document.createElement("button");
  button.type = "button";
  button.className = "popover-step";
  button.append(chevronIcon(direction));
  button.setAttribute("aria-label", label);
  button.addEventListener("click", (event) => {
    event.stopPropagation();
    action();
  });
  return button;
}

function chevronIcon(direction: "left" | "right"): HTMLSpanElement {
  return appIcon(direction === "right" ? "chevron-right" : "chevron-left");
}

function speakerIcon(): HTMLSpanElement {
  return appIcon("speaker");
}

function scheduleHide(): void {
  if (window.matchMedia("(hover: none)").matches) return;
  window.clearTimeout(hideTimer);
  hideTimer = window.setTimeout(() => {
    dismissChordPopover();
  }, 400);
}

function shownName(name: string, transpose: number, simplifyChords: boolean): string {
  const transposed = transposeChord(name, transpose);
  return simplifyChords ? simplified(transposed) : transposed;
}

function findChord(song: SongDocument, name: string): Chord | undefined {
  return song.chords.find((item) => item.displayName === name || item.shapeName === name);
}

function shapesFor(chord: Chord | undefined, instrument: number): ChordShape[] {
  if (!chord) return [];
  const list = chord.shapes.filter((shape) => shape.instrumentType === instrument && shape.frets.length > 0);
  return list.length ? list : chord.shapes.filter((shape) => shape.frets.length > 0);
}

function shapeSlot(index: number, count: number): number {
  if (!count) return 0;
  return ((index % count) + count) % count;
}

function readingMode(user: UserState): "full" | "lyrics" | "chords" {
  if (user.hideChords) return "lyrics";
  return user.contentMode === "chords" ? "chords" : "full";
}

function linesOf(tokens: Token[], hideTab: boolean, mode: "full" | "lyrics" | "chords"): Token[][] {
  const hideTabs = hideTab || mode === "chords";
  let lines: Token[][] = [[]];
  for (const token of tokens) {
    if (token.type === "lineBreak") {
      lines.push([]);
      continue;
    }
    lines[lines.length - 1].push(token);
  }
  if (hideTabs) lines = lines.filter((line) => !isTabLine(line));
  if (mode === "lyrics") {
    lines = lines.flatMap((line) => {
      if (isChordOnly(line)) return [];
      const filtered = line.filter((token) => token.type !== "chord" && token.type !== "tablatureChord");
      return filtered.length ? [filtered] : [];
    });
  } else if (mode === "chords") {
    lines = lines.flatMap((line) => {
      if (isBlank(line)) return [];
      const hasChord = line.some((token) => token.type === "chord" || token.type === "tablatureChord");
      if (!hasChord) return [];
      const filtered = line.map((token) => {
        if (token.type === "chord" || token.type === "tablatureChord") return token;
        const value = token.value ?? "";
        if (!value.trim()) return token;
        return { type: "text" as const, value: " ".repeat(Math.max(value.length, 1)) };
      });
      return [filtered];
    });
  }
  return collapseBlank(lines);
}

function isTabLine(line: Token[]): boolean {
  return line.length > 0 && line.every((token) => token.type === "tablatureText" || token.type === "tablatureChord");
}

function isChordOnly(line: Token[]): boolean {
  if (!line.some((token) => token.type === "chord" || token.type === "tablatureChord")) return false;
  return line.every((token) => token.type === "chord" || token.type === "tablatureChord" || !(token.value ?? "").trim());
}

function isBlank(line: Token[]): boolean {
  return line.every((token) => !(token.value ?? "").trim());
}

function collapseBlank(lines: Token[][]): Token[][] {
  const result: Token[][] = [];
  let previousBlank = false;
  for (const line of lines) {
    const blank = isBlank(line);
    if (blank && (previousBlank || result.length === 0)) continue;
    result.push(line);
    previousBlank = blank;
  }
  while (result.length && isBlank(result[result.length - 1])) result.pop();
  return result.length ? result : [[]];
}

export function instrumentsIn(song: SongDocument): number[] {
  const present = new Set(song.chords.flatMap((chord) => chord.shapes.map((shape) => shape.instrumentType)));
  return [1, 12, 10, 9].filter((id) => present.has(id));
}
