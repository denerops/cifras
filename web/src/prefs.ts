import type { LibraryIndex, Playlist, SongPrefs } from "./types";

const storageKey = "cifras.user";

export interface UserState {
  revision: string;
  favorites: string[];
  playlists: Playlist[];
  prefs: Record<string, SongPrefs>;
  notes: Record<string, string>;
  accessedAt: Record<string, number>;
  hideChords: boolean;
  hideDiagrams: boolean;
  simplifyChords: boolean;
  columnCount: number;
  fontSize: number;
  instrument: number;
  scrollMode: "pages" | "continuous";
  contentMode: "full" | "chords";
  scrollSpeed: number;
  hideTablature: boolean;
  keepAwake: boolean;
  metronomeBPM: number;
  metronomeBeats: number;
}

export function loadUser(index: LibraryIndex): UserState {
  const stored = read();
  if (stored && stored.revision === index.revision) return normalize(stored);
  return seed(index);
}

export function saveUser(state: UserState): void {
  localStorage.setItem(storageKey, JSON.stringify(state));
}

function seed(index: LibraryIndex): UserState {
  const accessedAt: Record<string, number> = {};
  for (const song of index.songs) accessedAt[song.id] = song.accessedAt;
  const state: UserState = {
    revision: index.revision,
    favorites: [...index.favorites],
    playlists: index.playlists.map((playlist) => ({ ...playlist, songIds: [...playlist.songIds] })),
    prefs: structuredClone(index.prefs),
    notes: { ...index.notes },
    accessedAt,
    hideChords: false,
    hideDiagrams: true,
    simplifyChords: false,
    columnCount: 2,
    fontSize: 15,
    instrument: 1,
    scrollMode: "pages",
    contentMode: "full",
    scrollSpeed: 1,
    hideTablature: false,
    keepAwake: false,
    metronomeBPM: 90,
    metronomeBeats: 4,
  };
  saveUser(state);
  return state;
}

function normalize(state: UserState): UserState {
  if (state.hideDiagrams == null) state.hideDiagrams = true;
  if (!state.contentMode) state.contentMode = "full";
  if (state.scrollSpeed == null) state.scrollSpeed = 1;
  if (state.hideTablature == null) state.hideTablature = false;
  if (state.keepAwake == null) state.keepAwake = false;
  if (state.metronomeBPM == null) state.metronomeBPM = 90;
  if (state.metronomeBeats == null) state.metronomeBeats = 4;
  return state;
}

function read(): UserState | null {
  const raw = localStorage.getItem(storageKey);
  if (!raw) return null;
  try {
    return JSON.parse(raw) as UserState;
  } catch {
    return null;
  }
}

export function songPrefs(state: UserState, songId: string): SongPrefs {
  return (
    state.prefs[songId] ?? {
      transpose: 0,
      columnCount: state.columnCount,
      fontSize: state.fontSize,
      instrument: state.instrument,
      hideTablature: false,
    }
  );
}
