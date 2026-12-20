export type CifraVersion = "cifra" | "simplified" | "bass" | "drums" | "other";

export interface Artist {
  id: number;
  name: string;
  imageURL: string | null;
  slug: string | null;
  catalogCount?: number;
  genre?: string | null;
}

export interface SongRef {
  id: string;
  title: string;
  artistId: number;
  artist: string;
  key: string;
  capo: number;
  tuning: string;
  accessedAt: number;
  file: string;
  featuredRank?: number;
  version?: CifraVersion;
}

export interface CatalogEntry {
  artistId: number;
  title: string;
  version: CifraVersion;
  featuredRank?: number;
  songId?: string;
}

export interface Playlist {
  id: number;
  name: string;
  songIds: string[];
}

export interface SongPrefs {
  transpose: number;
  columnCount: number;
  fontSize: number;
  instrument: number;
  hideTablature: boolean;
}

export interface LibraryIndex {
  revision: string;
  artists: Artist[];
  songs: SongRef[];
  favorites: string[];
  playlists: Playlist[];
  prefs: Record<string, SongPrefs>;
  notes: Record<string, string>;
  catalog?: CatalogEntry[];
}

export interface ChordShape {
  instrumentType: number;
  tuning: string;
  frets: string[];
}

export interface Chord {
  displayName: string;
  shapeName: string;
  shapes: ChordShape[];
}

export interface Token {
  type: "text" | "chord" | "lineBreak" | "tablatureText" | "tablatureChord";
  value?: string;
}

export interface SongDocument {
  id: string;
  title: string;
  artist: string;
  key: string;
  capo: number;
  tuning: string;
  sourceURL: string;
  tokens: Token[];
  chords: Chord[];
}

export const instruments: { id: number; name: string }[] = [
  { id: 1, name: "Violão / Guitarra" },
  { id: 12, name: "Cavaco" },
  { id: 10, name: "Ukulele" },
  { id: 9, name: "Teclado" },
];
