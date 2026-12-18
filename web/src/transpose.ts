const sharpNotes = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"];
const flatNotes = ["C", "Db", "D", "Eb", "E", "F", "Gb", "G", "Ab", "A", "Bb", "B"];
const enharmonic: Record<string, string> = {
  Db: "C#",
  Eb: "D#",
  Gb: "F#",
  Ab: "G#",
  Bb: "A#",
  Cb: "B",
  Fb: "E",
  "E#": "F",
  "B#": "C",
};

export function transposeChord(symbol: string, semitones: number): string {
  if (semitones === 0) return symbol;
  const steps = ((semitones % 12) + 12) % 12;
  if (steps === 0) return symbol;
  const slash = symbol.indexOf("/");
  if (slash >= 0) {
    return (
      transposeSingle(symbol.slice(0, slash), steps) +
      "/" +
      transposeSingle(symbol.slice(slash + 1), steps)
    );
  }
  return transposeSingle(symbol, steps);
}

export function simplified(symbol: string): string {
  let main = symbol;
  const slash = main.indexOf("/");
  if (slash >= 0) main = main.slice(0, slash);
  main = main.replace(/\([^)]*\)/g, "");
  const split = splitRoot(main);
  if (!split) return main;
  if (split.suffix.startsWith("dim")) return split.root + "dim";
  if (split.suffix.startsWith("m") && !split.suffix.startsWith("maj")) return split.root + "m";
  return split.root;
}

function transposeSingle(symbol: string, steps: number): string {
  const split = splitRoot(symbol);
  if (!split) return symbol;
  const normalized = enharmonic[split.root] ?? split.root;
  const index = sharpNotes.indexOf(normalized);
  if (index < 0) return symbol;
  const newRoot = split.root.includes("b") ? flatNotes[(index + steps) % 12] : sharpNotes[(index + steps) % 12];
  return newRoot + split.suffix;
}

function splitRoot(symbol: string): { root: string; suffix: string } | null {
  if (!symbol || !/[A-Za-z]/.test(symbol[0])) return null;
  let root = symbol[0].toUpperCase();
  let i = 1;
  if (symbol[1] === "#" || symbol[1] === "b") {
    root += symbol[1];
    i = 2;
  }
  return { root, suffix: symbol.slice(i) };
}

const easyMajor = new Set(["C", "G", "D", "A", "E", "F"]);
const easyMinor = new Set(["Am", "Em", "Dm", "Bm"]);

export function capoPlayHint(originalKey: string, songCapo: number, transposeSemitones: number): string | null {
  const trimmed = originalKey.trim();
  if (!trimmed) return null;
  const sounding = transposeChord(trimmed, transposeSemitones);
  const plainSounding = simplified(sounding);
  if (!splitRoot(plainSounding)) return null;
  const minor = plainSounding.endsWith("m") && !plainSounding.endsWith("dim");
  let best: { capo: number; fingering: string; score: number } | null = null;
  for (let capo = 0; capo <= 7; capo += 1) {
    const plain = simplified(transposeChord(sounding, -capo));
    const score = minor
      ? easyMinor.has(plain) ? 0 : plain.endsWith("m") ? 2 : 5
      : easyMajor.has(plain) ? 0 : 3;
    const preference = capo === Math.max(0, songCapo) ? -1 : 0;
    const ranked = score * 10 + capo + preference;
    if (!best || ranked < best.score) best = { capo, fingering: plain, score: ranked };
  }
  if (!best) return null;
  if (best.capo === 0) return `Toque em ${best.fingering}`;
  return `Toque em ${best.fingering} com capo ${best.capo}`;
}

export function fold(value: string): string {
  return value
    .trim()
    .normalize("NFD")
    .replace(/\p{M}/gu, "")
    .toLowerCase();
}

export function initialLetter(value: string): string | null {
  const folded = fold(value);
  const first = folded[0];
  if (!first || !/[a-z]/.test(first)) return null;
  return first.toUpperCase();
}
