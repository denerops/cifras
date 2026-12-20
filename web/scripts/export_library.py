#!/usr/bin/env python3
"""Read the Mac library and write the static dump the site consumes.

Does not modify the Mac app or its database.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import json
import sqlite3
from pathlib import Path
from urllib.parse import urlparse

DEFAULT_DB = Path.home() / "Library/Application Support/MacCifras/library.sqlite"


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    parser.add_argument(
        "--out",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "public" / "data",
    )
    parser.add_argument(
        "--index-only",
        action="store_true",
        help="Rewrite index.json and skip song files that are already on disk",
    )
    args = parser.parse_args()
    if not args.db.exists():
        raise SystemExit(f"Biblioteca não encontrada: {args.db}")

    out: Path = args.out
    songs_dir = out / "songs"
    songs_dir.mkdir(parents=True, exist_ok=True)

    conn = sqlite3.connect(f"file:{args.db}?mode=ro", uri=True)
    conn.row_factory = sqlite3.Row

    artist_columns = {row[1] for row in conn.execute("PRAGMA table_info(artists)")}
    genre_sql = "genre" if "genre" in artist_columns else "NULL"
    artists = [
        {
            "id": row["id"],
            "name": row["name"],
            "imageURL": row["image_url"],
            "slug": row["slug"],
            "genre": row["genre"],
        }
        for row in conn.execute(
            f"SELECT id, name, image_url, slug, {genre_sql} AS genre FROM artists ORDER BY name COLLATE NOCASE"
        )
    ]

    song_extra = {
        row["id"]: row
        for row in conn.execute(
            """
            SELECT s.id, s.source_url, c.featured_rank
            FROM songs s
            LEFT JOIN artist_catalog c ON c.source_url = s.source_url
            """
        )
    }

    used_files: set[str] = set()
    songs = []
    sqlite_to_public: dict[int, str] = {}
    seen_ids: set[str] = set()
    raw_bytes = 0
    for row in conn.execute(
        """
        SELECT s.id, s.payload_json, s.accessed_at, s.artist_id, a.name AS artist_name
        FROM songs s
        JOIN artists a ON a.id = s.artist_id
        ORDER BY s.accessed_at DESC
        """
    ):
        payload = row["payload_json"]
        raw_bytes += len(payload)
        digest = hashlib.sha256(payload.encode()).hexdigest()[:16]
        file_name = f"{digest}.json.gz"
        if file_name not in used_files:
            target = songs_dir / file_name
            if not (args.index_only and target.exists()):
                with gzip.open(target, "wb", compresslevel=9) as handle:
                    handle.write(payload.encode())
            used_files.add(file_name)

        meta = json.loads(payload)
        song_id = str(meta.get("id") or row["id"])
        if song_id in seen_ids:
            song_id = f"{song_id}-{row['id']}"
        seen_ids.add(song_id)
        sqlite_to_public[row["id"]] = song_id
        extra = song_extra.get(row["id"])
        entry = {
            "id": song_id,
            "title": meta.get("title") or "",
            "artistId": row["artist_id"],
            "artist": meta.get("artist") or row["artist_name"],
            "key": meta.get("key") or "",
            "capo": int(meta.get("capo") or 0),
            "tuning": meta.get("tuning") or "",
            "accessedAt": row["accessed_at"],
            "file": f"songs/{file_name}",
        }
        if extra is not None and extra["featured_rank"] is not None:
            entry["featuredRank"] = extra["featured_rank"]
        version = version_kind(extra["source_url"]) if extra is not None else "cifra"
        if version != "cifra":
            entry["version"] = version
        songs.append(entry)

    catalog = []
    for row in conn.execute(
        """
        SELECT c.artist_id, c.title, c.source_url, c.featured_rank, s.id AS sqlite_id
        FROM artist_catalog c
        LEFT JOIN songs s ON s.source_url = c.source_url
        ORDER BY c.artist_id, c.sort_index
        """
    ):
        item = {
            "artistId": row["artist_id"],
            "title": row["title"] or "",
            "version": version_kind(row["source_url"] or ""),
        }
        if row["featured_rank"] is not None:
            item["featuredRank"] = row["featured_rank"]
        if row["sqlite_id"] is not None and row["sqlite_id"] in sqlite_to_public:
            item["songId"] = sqlite_to_public[row["sqlite_id"]]
        catalog.append(item)

    counts: dict[int, int] = {}
    for item in catalog:
        counts[item["artistId"]] = counts.get(item["artistId"], 0) + 1
    for artist in artists:
        artist["catalogCount"] = counts.get(artist["id"], 0)

    favorites = [
        sqlite_to_public[row["song_id"]]
        for row in conn.execute("SELECT song_id FROM song_favorites ORDER BY added_at DESC")
        if row["song_id"] in sqlite_to_public
    ]

    playlists = []
    for playlist in conn.execute("SELECT id, name FROM playlists ORDER BY updated_at DESC"):
        members = [
            sqlite_to_public[member["song_id"]]
            for member in conn.execute(
                """
                SELECT song_id FROM playlist_songs
                WHERE playlist_id = ?
                ORDER BY sort_index, added_at
                """,
                (playlist["id"],),
            )
            if member["song_id"] in sqlite_to_public
        ]
        playlists.append({"id": playlist["id"], "name": playlist["name"], "songIds": members})

    prefs = {}
    for row in conn.execute(
        """
        SELECT song_id, transpose, column_count, font_size, instrument, hide_tablature
        FROM song_prefs
        """
    ):
        song_id = sqlite_to_public.get(row["song_id"])
        if not song_id:
            continue
        prefs[song_id] = {
            "transpose": row["transpose"],
            "columnCount": row["column_count"],
            "fontSize": row["font_size"],
            "instrument": row["instrument"],
            "hideTablature": bool(row["hide_tablature"]),
        }

    notes = {}
    for row in conn.execute("SELECT song_id, text FROM song_notes"):
        song_id = sqlite_to_public.get(row["song_id"])
        if song_id and row["text"]:
            notes[song_id] = row["text"]

    body = {
        "artists": artists,
        "songs": songs,
        "favorites": favorites,
        "playlists": playlists,
        "prefs": prefs,
        "notes": notes,
        "catalog": catalog,
    }
    revision = hashlib.sha256(
        json.dumps(body, ensure_ascii=False, separators=(",", ":")).encode()
    ).hexdigest()[:16]
    body["revision"] = revision
    (out / "index.json").write_text(
        json.dumps(body, ensure_ascii=False, separators=(",", ":")),
        encoding="utf-8",
    )

    for stale in songs_dir.glob("*.json.gz"):
        if stale.name not in used_files:
            stale.unlink()

    gz = sum(path.stat().st_size for path in songs_dir.glob("*.json.gz"))
    index_kb = (out / "index.json").stat().st_size / 1024
    print(
        f"{len(songs)} músicas, {len(artists)} artistas, "
        f"índice {index_kb:.0f} KB, "
        f"cifras {gz / 1024 / 1024:.1f} MB compactadas (texto {raw_bytes / 1024 / 1024:.0f} MB)"
    )


def version_kind(url: str) -> str:
    parts = [part for part in urlparse(url).path.split("/") if part]
    if len(parts) < 3:
        return "cifra"
    token = parts[-1].lower().removesuffix(".html")
    if token == "simplificada":
        return "simplified"
    if token in {"baixo", "tabs-baixo", "bass"}:
        return "bass"
    if token in {"bateria", "tabs-bateria", "drums"}:
        return "drums"
    return "other"


if __name__ == "__main__":
    main()
