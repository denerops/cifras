#!/usr/bin/env python3
"""Fetch Cifra Club per-note samples into MacCifras/ChordSamples (run from repo root)."""
from __future__ import annotations

import base64
import concurrent.futures
import pathlib
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "MacCifras" / "ChordSamples"
UA = (
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) AppleWebKit/605.1.15 "
    "(KHTML, like Gecko) Version/17.0 Safari/605.1.15"
)

BANKS = {
    0: lambda midi: f"https://akamai.sscdn.co/gcs/cifraclub/sndfnt/0/{midi}.js",
    1: lambda midi: f"https://akamai.sscdn.co/gcs/cifraclub/sndfnt/1/{midi}.js",
    3: lambda midi: f"https://www.cifraclub.com.br/next/static/sndfnt/3/{midi}.js",
}


def looks_like_mp3(data: bytes) -> bool:
    return len(data) > 128 and (
        data.startswith(b"ID3")
        or data.startswith(b"\xff\xfb")
        or data.startswith(b"\xff\xfa")
        or data.startswith(b"\xff\xf3")
        or data.startswith(b"\xff\xf2")
    )


def decode_payload(raw: bytes) -> bytes | None:
    if looks_like_mp3(raw):
        return raw
    try:
        decoded = base64.b64decode(raw, validate=False)
    except Exception:
        return None
    return decoded if looks_like_mp3(decoded) else None


def fetch(bank: int, midi: int) -> pathlib.Path | None:
    url = BANKS[bank](midi)
    raw_path = OUT / f"{bank}-{midi}.js"
    mp3_path = OUT / f"{bank}-{midi}.mp3"
    result = subprocess.run(
        [
            "curl",
            "-fsSL",
            "-A",
            UA,
            "--max-time",
            "25",
            "-o",
            str(raw_path),
            url,
        ],
        capture_output=True,
    )
    if result.returncode != 0 or not raw_path.exists():
        raw_path.unlink(missing_ok=True)
        return None
    raw = raw_path.read_bytes()
    raw_path.unlink(missing_ok=True)
    data = decode_payload(raw)
    if data is None:
        return None
    mp3_path.write_bytes(data)
    return mp3_path


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = [(bank, midi) for bank in BANKS for midi in range(21, 109)]
    saved = 0
    missing = 0
    with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
        futures = {pool.submit(fetch, bank, midi): (bank, midi) for bank, midi in jobs}
        for future in concurrent.futures.as_completed(futures):
            bank, midi = futures[future]
            try:
                path = future.result()
            except Exception as error:
                print(f"error {bank}-{midi}: {error}", file=sys.stderr)
                missing += 1
                continue
            if path is None:
                missing += 1
            else:
                saved += 1
    print(f"saved {saved} notes, skipped {missing} missing/invalid")
    return 0 if saved else 1


if __name__ == "__main__":
    raise SystemExit(main())
