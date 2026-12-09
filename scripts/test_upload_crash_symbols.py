#!/usr/bin/env python3
"""Unit tests for scripts/upload_crash_symbols.py."""

from __future__ import annotations

from http.server import BaseHTTPRequestHandler, HTTPServer
import json
import os
from pathlib import Path
import sys
import tempfile
import threading
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parent))
import upload_crash_symbols as uploader  # noqa: E402


class _CaptureHandler(BaseHTTPRequestHandler):
    requests: list[dict[str, object]] = []

    def do_POST(self) -> None:  # noqa: N802
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        self.__class__.requests.append(
            {
                "path": self.path,
                "token": self.headers.get("X-Symbol-Upload-Token", ""),
                "content_type": self.headers.get("Content-Type", ""),
                "body": body,
            }
        )
        resp = json.dumps({"code": 0, "resymbolicated": 2}).encode("utf-8")
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(resp)))
        self.end_headers()
        self.wfile.write(resp)

    def log_message(self, format: str, *args: object) -> None:  # noqa: A003
        return


class UploadCrashSymbolsTest(unittest.TestCase):
    def test_infer_arch_and_discovery(self) -> None:
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            (root / "app.android-arm64.symbols").write_bytes(b"sym64")
            (root / "app.android-arm.symbols").write_bytes(b"sym32")
            (root / "obfuscation.map.json").write_text('["A","b"]', encoding="utf-8")
            (root / "ignore.txt").write_text("nope", encoding="utf-8")

            found = uploader.discover_symbol_files(root)
            self.assertEqual(
                [p.name for p in found],
                ["app.android-arm.symbols", "app.android-arm64.symbols", "obfuscation.map.json"],
            )
            self.assertEqual(uploader.infer_arch(root / "app.android-arm64.symbols"), "arm64")
            self.assertEqual(uploader.infer_arch(root / "app.android-arm.symbols"), "armeabi-v7a")
            self.assertEqual(uploader.infer_arch(root / "app.windows-x64.symbols"), "x64")

    def test_skips_when_env_unset(self) -> None:
        old_url = os.environ.pop("CRASH_SYMBOL_UPLOAD_URL", None)
        old_tok = os.environ.pop("CRASH_SYMBOL_UPLOAD_TOKEN", None)
        try:
            with tempfile.TemporaryDirectory() as td:
                code = uploader.main(["--dir", td, "--release", "dsplay@1.0+abc1234"])
                self.assertEqual(code, 0)
        finally:
            if old_url is not None:
                os.environ["CRASH_SYMBOL_UPLOAD_URL"] = old_url
            if old_tok is not None:
                os.environ["CRASH_SYMBOL_UPLOAD_TOKEN"] = old_tok

    def test_uploads_multipart_payload(self) -> None:
        _CaptureHandler.requests = []
        server = HTTPServer(("127.0.0.1", 0), _CaptureHandler)
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            with tempfile.TemporaryDirectory() as td:
                root = Path(td)
                (root / "app.windows-x64.symbols").write_bytes(b"ELF_BYTES")
                os.environ["CRASH_SYMBOL_UPLOAD_URL"] = f"http://127.0.0.1:{server.server_port}/api/v1/crash-symbols/upload"
                os.environ["CRASH_SYMBOL_UPLOAD_TOKEN"] = "tok-secret-123"
                code = uploader.main(
                    [
                        "--dir",
                        str(root),
                        "--release",
                        "dsplay@2.26.45+92b2f6a",
                        "--dist",
                        "github-windows-x64",
                        "--platform",
                        "windows",
                        "--strict",
                    ]
                )
                self.assertEqual(code, 0)
                self.assertEqual(len(_CaptureHandler.requests), 1)
                req = _CaptureHandler.requests[0]
                self.assertEqual(req["token"], "tok-secret-123")
                body = req["body"]
                assert isinstance(body, bytes)
                self.assertIn(b"dsplay@2.26.45+92b2f6a", body)
                self.assertIn(b"github-windows-x64", body)
                self.assertIn(b"ELF_BYTES", body)
        finally:
            os.environ.pop("CRASH_SYMBOL_UPLOAD_URL", None)
            os.environ.pop("CRASH_SYMBOL_UPLOAD_TOKEN", None)
            server.shutdown()
            server.server_close()


if __name__ == "__main__":
    unittest.main()
