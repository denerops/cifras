import type { ChordShape } from "./types";

const octaveStarts = [0, 12, 24, 36, 48, 60, 72, 84, 96, 108, 120];

function startOctave(instrument: number): number {
  if (instrument === 1) return 3;
  if (instrument === 10) return 4;
  if (instrument === 12) return 5;
  return 4;
}

function openPitches(instrument: number): number[] {
  if (instrument === 1) return [4, 9, 2, 7, 11, 4];
  if (instrument === 12) return [2, 7, 11, 2];
  if (instrument === 10) return [7, 0, 4, 9];
  return [];
}

function midi(octaveIndex: number, pitchClass: number): number {
  const clamped = Math.min(Math.max(octaveIndex, 0), octaveStarts.length - 1);
  return octaveStarts[clamped] + pitchClass;
}

/** Same note map as the Mac player: open strings, then capo and transpose. */
export function midiNotes(shape: ChordShape, instrument: number, transpose: number, capo: number): number[] {
  const kind = shape.instrumentType || instrument;
  const extra = capo + transpose;
  if (kind === 9) return keyboardNotes(shape.frets, extra);
  return stringNotes(shape.frets, kind, extra);
}

function stringNotes(tokens: string[], instrument: number, extra: number): number[] {
  const opens = openPitches(instrument);
  if (!opens.length) return [];
  let octaveIndex = startOctave(instrument);
  let previousOpen = 0;
  const history: number[] = [];
  const sounding: number[] = [];
  tokens.forEach((token, index) => {
    if (index >= opens.length) return;
    let openMidi = midi(octaveIndex, opens[index]);
    if (previousOpen > openMidi) {
      let bumped = false;
      for (let i = history.length - 1; i >= 0; i -= 1) {
        if (openMidi !== 0 && history[i] % openMidi === 0) {
          if (history[history.length - 1] > history[i]) {
            let cursor = openMidi;
            while (cursor < history[history.length - 1]) {
              octaveIndex += 1;
              cursor += 12;
              bumped = true;
            }
          } else {
            octaveIndex += 1;
            bumped = true;
          }
          break;
        }
      }
      if (!bumped) octaveIndex += 1;
      openMidi = midi(octaveIndex, opens[index]);
    }
    previousOpen = openMidi;
    const upper = token.trim().toUpperCase();
    const fret = Number(upper.replace("P", "")) || 0;
    const note = fret + openMidi + extra;
    history.push(note);
    if (upper !== "X" && note >= 0 && note <= 127) sounding.push(note);
  });
  return sounding;
}

function keyboardNotes(tokens: string[], extra: number): number[] {
  let octaveIndex = startOctave(9);
  let previous = 0;
  const notes: number[] = [];
  for (const token of tokens) {
    const pitch = Number(token.trim());
    if (!Number.isInteger(pitch) || pitch < 1 || pitch > 12) continue;
    let note = midi(octaveIndex, pitch - 1);
    if (previous > note) {
      let bumped = false;
      for (let i = notes.length - 1; i >= 0; i -= 1) {
        if (note !== 0 && notes[i] % note === 0) {
          if (notes[notes.length - 1] > notes[i]) {
            let cursor = note;
            while (cursor < notes[notes.length - 1]) {
              octaveIndex += 1;
              cursor += 12;
              bumped = true;
            }
          } else {
            octaveIndex += 1;
            bumped = true;
          }
          break;
        }
      }
      if (!bumped) octaveIndex += 1;
      note = midi(octaveIndex, pitch - 1);
    }
    previous = note;
    const transposed = note + extra;
    if (transposed >= 0 && transposed <= 127) notes.push(transposed);
  }
  return notes;
}

let audio: AudioContext | null = null;
let live: OscillatorNode[] = [];
let generation = 0;

export function stopChord(): void {
  generation += 1;
  for (const node of live) {
    try { node.stop(); } catch { /* already ended */ }
  }
  live = [];
}

/** Strum, then the whole chord. The Mac uses sampled instruments; this is a short tone at the same notes and timing. */
export async function playChord(
  shape: ChordShape,
  instrument: number,
  transpose: number,
  capo: number,
): Promise<void> {
  const notes = midiNotes(shape, instrument, transpose, capo);
  if (!notes.length) return;
  stopChord();
  const token = generation;
  const context = audio ?? new AudioContext();
  audio = context;
  if (context.state === "suspended") await context.resume();
  const start = context.currentTime + 0.08;
  const keyboard = (shape.instrumentType || instrument) === 9;
  notes.forEach((note, index) => tone(context, note, start + 0.2 * index, 0.9));
  const chordStart = start + 0.2 * notes.length + 0.4;
  notes.forEach((note, index) => {
    tone(context, note, chordStart + (keyboard ? 0 : 0.05 * index), 1.4);
  });
  const tail = keyboard ? 0 : 0.05 * notes.length;
  await new Promise((resolve) => window.setTimeout(resolve, (0.2 * notes.length + 0.4 + tail + 1.6) * 1000));
  if (token === generation) stopChord();
}

function tone(context: AudioContext, note: number, time: number, duration: number) {
  const osc = context.createOscillator();
  const gain = context.createGain();
  osc.type = "triangle";
  osc.frequency.value = 440 * 2 ** ((note - 69) / 12);
  gain.gain.setValueAtTime(0.0001, time);
  gain.gain.exponentialRampToValueAtTime(0.07, time + 0.02);
  gain.gain.exponentialRampToValueAtTime(0.0001, time + duration);
  osc.connect(gain);
  gain.connect(context.destination);
  osc.start(time);
  osc.stop(time + duration + 0.05);
  live.push(osc);
  osc.onended = () => {
    live = live.filter((node) => node !== osc);
  };
}
