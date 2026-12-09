#!/usr/bin/env python3
"""Upload Flutter split-debug-info symbols and obfuscation maps to media_library."""

from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import sys
import time
import urllib.error
import urllib.request
import uuid


def infer_arch(path: Path, default_arch: str = "") -> str:
    name = path.name.lower()
    if "arm64" in name or "aarch64" in name:
        return "arm64"
    if "armeabi-v7a" in name or "android-arm." in name or "armv7" in name or "-arm." in name:
        return "armeabi-v7a"
    if "x86_64" in name or "x64" in name:
        return "x64"
    if "x86" in name:
        return "x86"
    if "darwin" in name:
        return "universal"
    return default_arch


def discover_symbol_files(root: Path) -> list[Path]:
    if not root.exists():
        return []
    found: list[Path] = []
    for p in sorted(root.rglob("*")):
        if not p.is_file():
            continue
        lower = p.name.lower()
        posix = p.as_posix().lower()
        if lower.endswith(".symbols") or lower == "obfuscation.map.json" or "/contents/resources/dwarf/" in posix:
            found.append(p)
    return found


def encode_multipart_form(
    fields: dict[str, str],
    file_field: str,
    filename: str,
    file_bytes: bytes,
) -> tuple[bytes, str]:
    boundary = f"----dsplaySymbol{uuid.uuid4().hex}"
    chunks: list[bytes] = []
    for key, val in fields.items():
        if not val:
            continue
        chunks.append(
            (
                f"--{boundary}\r\n"
                f'Content-Disposition: form-data; name="{key}"\r\n\r\n'
                f"{val}\r\n"
            ).encode("utf-8")
        )
    safe_name = filename.replace('"', "_")
    chunks.append(
        (
            f"--{boundary}\r\n"
            f'Content-Disposition: form-data; name="{file_field}"; filename="{safe_name}"\r\n'
            f"Content-Type: application/octet-stream\r\n\r\n"
        ).encode("utf-8")
    )
    chunks.append(file_bytes)
    chunks.append(f"\r\n--{boundary}--\r\n".encode("utf-8"))
    body = b"".join(chunks)
    return body, f"multipart/form-data; boundary={boundary}"


def upload_one_file(
    url: str,
    token: str,
    file_path: Path,
    *,
    release: str,
    dist: str,
    platform: str,
    arch: str,
    timeout_sec: int = 60,
    attempts: int = 3,
) -> dict[str, object]:
    data = file_path.read_bytes()
    fields = {
        "release": release,
        "dist": dist,
        "platform": platform,
        "arch": arch,
    }
    body, content_type = encode_multipart_form(fields, "file", file_path.name, data)

    last_err: Exception | None = None
    for attempt in range(1, attempts + 1):
        req = urllib.request.Request(
            url,
            data=body,
            method="POST",
            headers={
                "Content-Type": content_type,
                "X-Symbol-Upload-Token": token,
                "User-Agent": "dsplay-ci-symbol-uploader/1.0",
            },
        )
        try:
            with urllib.request.urlopen(req, timeout=timeout_sec) as resp:
                raw = resp.read().decode("utf-8", errors="replace")
                return json.loads(raw) if raw.strip() else {}
        except urllib.error.HTTPError as exc:
            err_body = exc.read().decode("utf-8", errors="replace")
            if 400 <= exc.code < 500 and exc.code != 429:
                raise RuntimeError(f"HTTP {exc.code} uploading {file_path.name}: {err_body}") from exc
            last_err = RuntimeError(f"HTTP {exc.code} uploading {file_path.name}: {err_body}")
        except Exception as exc:  # noqa: BLE001
            last_err = exc
        if attempt < attempts:
            time.sleep(attempt * 2)
    assert last_err is not None
    raise last_err


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Upload Flutter crash debug symbols to media_library")
    parser.add_argument("--dir", required=True, help="Directory containing *.symbols / obfuscation.map.json")
    parser.add_argument("--release", required=True, help="Sentry release identifier (e.g. dsplay@2.26.45+92b2f6a)")
    parser.add_argument("--dist", default="", help="Sentry dist identifier")
    parser.add_argument("--platform", default="", help="Target platform (android/ios/macos/windows/linux)")
    parser.add_argument("--arch", default="", help="Fallback architecture")
    parser.add_argument("--strict", action="store_true", help="Exit non-zero if upload fails")
    args = parser.parse_args(argv)

    url = os.environ.get("CRASH_SYMBOL_UPLOAD_URL", "").strip()
    token = os.environ.get("CRASH_SYMBOL_UPLOAD_TOKEN", "").strip()
    if not url or not token:
        print("Skipping crash symbol upload (CRASH_SYMBOL_UPLOAD_URL / CRASH_SYMBOL_UPLOAD_TOKEN not configured).")
        return 0

    files = discover_symbol_files(Path(args.dir))
    if not files:
        print(f"No symbol files found under {args.dir}; skipping.")
        return 0

    failed = 0
    for file_path in files:
        arch = infer_arch(file_path, args.arch)
        try:
            res = upload_one_file(
                url,
                token,
                file_path,
                release=args.release,
                dist=args.dist,
                platform=args.platform,
                arch=arch,
            )
            resym = res.get("resymbolicated", 0) if isinstance(res, dict) else 0
            print(f"Uploaded {file_path.name} (release={args.release}, dist={args.dist}, arch={arch}, resymbolicated={resym})")
        except Exception as exc:  # noqa: BLE001
            failed += 1
            print(f"WARNING: Failed to upload {file_path.name}: {exc}", file=sys.stderr)

    if failed > 0 and args.strict:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
