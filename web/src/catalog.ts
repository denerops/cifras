import type { Artist, CatalogEntry, LibraryIndex, SongRef } from "./types";
import { fold, initialLetter } from "./transpose";
import type { UserState } from "./prefs";

export interface Catalog {
  index: LibraryIndex;
  songsById: Map<string, SongRef>;
  artistsById: Map<number, Artist>;
}

export function catalog(index: LibraryIndex): Catalog {
  return {
    index,
    songsById: new Map(index.songs.map((song) => [song.id, song])),
    artistsById: new Map(index.artists.map((artist) => [artist.id, artist])),
  };
}

export function songList(data: Catalog, ids: string[]): SongRef[] {
  return ids.flatMap((id) => {
    const song = data.songsById.get(id);
    return song ? [song] : [];
  });
}

export function recentSongs(data: Catalog, user: UserState): SongRef[] {
  return [...data.index.songs].sort(
    (a, b) => (user.accessedAt[b.id] ?? b.accessedAt) - (user.accessedAt[a.id] ?? a.accessedAt),
  );
}

export function artistCatalog(data: Catalog, artistId: number): CatalogEntry[] {
  const rows = (data.index.catalog ?? []).filter((entry) => entry.artistId === artistId);
  const listed = new Set(rows.flatMap((entry) => (entry.songId ? [entry.songId] : [])));
  const extras = artistSongs(data, artistId)
    .filter((song) => !listed.has(song.id))
    .map((song) => {
      const entry: CatalogEntry = {
        artistId,
        title: song.title,
        version: song.version ?? "cifra",
        songId: song.id,
      };
      if (song.featuredRank != null) entry.featuredRank = song.featuredRank;
      return entry;
    });
  return [...rows, ...extras];
}

export function artistSongs(data: Catalog, artistId: number): SongRef[] {
  return data.index.songs
    .filter((song) => song.artistId === artistId)
    .sort((a, b) => a.title.localeCompare(b.title, "pt"));
}

export function recentArtists(data: Catalog, user: UserState): Artist[] {
  const latest = new Map<number, number>();
  for (const song of data.index.songs) {
    const when = user.accessedAt[song.id] ?? song.accessedAt;
    latest.set(song.artistId, Math.max(latest.get(song.artistId) ?? 0, when));
  }
  return [...data.index.artists].sort((a, b) => (latest.get(b.id) ?? 0) - (latest.get(a.id) ?? 0));
}

export function searchSongs(data: Catalog, query: string): SongRef[] {
  const folded = fold(query);
  if (!folded) return [];
  const hits: SongRef[] = [];
  for (const song of data.index.songs) {
    if (fold(song.title).includes(folded) || fold(song.artist).includes(folded)) {
      hits.push(song);
      if (hits.length === 40) break;
    }
  }
  return hits;
}

export function matchingTitles<T extends { title: string }>(items: T[], query: string): T[] {
  const folded = fold(query);
  if (!folded) return items;
  return items.filter((item) => fold(item.title).includes(folded));
}

export function letters(names: string[]): string[] {
  const set = new Set<string>();
  for (const name of names) {
    const letter = initialLetter(name);
    if (letter) set.add(letter);
  }
  return [...set].sort();
}

export function recentSections(songs: SongRef[], user: UserState): { title: string; songs: SongRef[] }[] {
  const now = new Date();
  const startOfToday = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime() / 1000;
  const locale = new Intl.Locale(navigator.language) as Intl.Locale & { weekInfo?: { firstDay: number } };
  const firstDay = locale.weekInfo?.firstDay ?? 7;
  const weekStart = firstDay === 7 ? 0 : firstDay;
  const weekDay = (now.getDay() - weekStart + 7) % 7;
  const startOfWeek = startOfToday - weekDay * 86400;
  const today: SongRef[] = [];
  const week: SongRef[] = [];
  const earlier: SongRef[] = [];
  for (const song of songs) {
    const when = user.accessedAt[song.id] ?? song.accessedAt;
    if (when >= startOfToday) today.push(song);
    else if (when >= startOfWeek) week.push(song);
    else earlier.push(song);
  }
  return [
    { title: "Hoje", songs: today },
    { title: "Esta semana", songs: week },
    { title: "Antes", songs: earlier },
  ].filter((section) => section.songs.length > 0);
}

export function countText(count: number): string {
  if (count === 0) return "Nenhuma música";
  if (count === 1) return "1 música";
  return `${count} músicas`;
}
