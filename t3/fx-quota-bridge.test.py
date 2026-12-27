#!/usr/bin/env python3
"""Unit tests for bin/fx-quota-bridge."""

from __future__ import annotations

from importlib.machinery import SourceFileLoader
from importlib.util import module_from_spec, spec_from_loader
import json
from pathlib import Path
import sys
import threading
import unittest
from urllib.error import HTTPError
from urllib.request import urlopen

sys.dont_write_bytecode = True


REPO_ROOT = Path(__file__).resolve().parent.parent
BRIDGE_PATH = REPO_ROOT / "bin" / "fx-quota-bridge"

loader = SourceFileLoader("fx_quota_bridge", str(BRIDGE_PATH))
spec = spec_from_loader("fx_quota_bridge", loader)
assert spec is not None
bridge = module_from_spec(spec)
loader.exec_module(bridge)


class BuildQuotaResponseTests(unittest.TestCase):
    def test_maps_token_pass_and_credits_from_live_shape(self) -> None:
        credits = {
            "kind": "credits",
            "balance": "4.38040382",
            "used": "0.7238502356",
            "plan": None,
            "token_pass": {
                "remaining": "4.9865329444",
                "resets_at": "2027-01-25T08:00:00.000Z",
            },
        }
        usage = {
            "kind": "usage",
            "schema_version": 2,
            "source": "ai_gateway",
            "period": "month",
            "status": "failed",
            "reason": "not_available",
            "budget": None,
            "token_pass": {
                "granted": "5",
                "remaining": "4.9865329444",
                "resets_at": "2027-01-25T08:00:00.000Z",
                "window": {
                    "limit": "1",
                    "used": "0",
                    "used_percent": 0,
                    "started_at": None,
                    "resets_at": None,
                },
            },
        }

        result = bridge.build_quota_response(credits, usage)
        self.assertEqual(result["version"], 1)
        self.assertEqual(len(result["accounts"]), 1)

        account = result["accounts"][0]
        self.assertEqual(account["id"], "vercel-ai-gateway")
        self.assertEqual(account["label"], "Vercel AI Gateway")
        self.assertEqual(account["providerInstanceId"], "fx")

        windows = {w["id"]: w for w in account["windows"]}
        self.assertEqual(
            list(windows.keys()),
            ["token-pass-window", "token-pass", "ai-gateway-credits"],
        )

        self.assertEqual(windows["token-pass-window"]["kind"], "session")
        self.assertEqual(windows["token-pass-window"]["label"], "Session")
        self.assertEqual(windows["token-pass-window"]["usedPercent"], 0.0)
        self.assertNotIn("resetsAt", windows["token-pass-window"])

        self.assertEqual(windows["token-pass"]["kind"], "monthly")
        self.assertEqual(windows["token-pass"]["label"], "Monthly")
        self.assertEqual(windows["token-pass"]["usedPercent"], 0.27)
        self.assertEqual(windows["token-pass"]["resetsAt"], "2027-01-25T08:00:00.000Z")

        self.assertEqual(windows["ai-gateway-credits"]["kind"], "other")
        self.assertEqual(windows["ai-gateway-credits"]["label"], "Credits · $4.38")
        self.assertEqual(windows["ai-gateway-credits"]["usedPercent"], 14.18)

    def test_includes_monthly_budget_and_clamps_percentages(self) -> None:
        usage = {
            "budget": {
                "name": "Team budget",
                "limit": 50,
                "spent": 62.5,
                "used_percent": 125,
                "period": "monthly",
                "resets_at": "2027-01-01T00:00:00Z",
            },
            "token_pass": {
                "window": {
                    "limit": "1",
                    "used": "0.25",
                    "used_percent": 25,
                    "resets_at": "2026-12-26T18:00:00.000Z",
                }
            },
        }
        result = bridge.build_quota_response(
            None, usage, provider_instance_id=""
        )
        account = result["accounts"][0]
        self.assertNotIn("providerInstanceId", account)
        windows = {w["id"]: w for w in account["windows"]}
        self.assertEqual(
            windows["token-pass-window"]["resetsAt"], "2026-12-26T18:00:00.000Z"
        )
        self.assertEqual(windows["monthly-budget"]["usedPercent"], 100.0)
        self.assertEqual(windows["monthly-budget"]["label"], "Team budget")
        self.assertEqual(
            windows["monthly-budget"]["resetsAt"], "2027-01-01T00:00:00.000Z"
        )

    def test_raises_when_neither_command_returns_data(self) -> None:
        with self.assertRaises(RuntimeError):
            bridge.build_quota_response(None, None)


class CacheAndHttpTests(unittest.TestCase):
    def test_cache_serves_fresh_and_falls_back_to_stale_on_error(self) -> None:
        now = [100.0]
        calls = [0]
        should_fail = [False]

        def fetch() -> dict:
            calls[0] += 1
            if should_fail[0]:
                raise RuntimeError("boom")
            return {"version": 1, "accounts": [], "call": calls[0]}

        cache = bridge.QuotaCache(
            fetch, ttl_s=60.0, stale_ttl_s=300.0, clock=lambda: now[0]
        )
        first = cache.get()
        self.assertEqual(first["call"], 1)

        now[0] = 130.0
        self.assertEqual(cache.get()["call"], 1)
        self.assertEqual(calls[0], 1)

        # Expired TTL + failing fetch -> falls back to stale cache within stale_ttl_s
        now[0] = 170.0
        should_fail[0] = True
        self.assertEqual(cache.get()["call"], 1)
        self.assertEqual(calls[0], 2)

        # Past stale_ttl_s -> propagates failure
        now[0] = 500.0
        with self.assertRaises(RuntimeError):
            cache.get()

    def test_http_endpoints(self) -> None:
        sample = {
            "version": 1,
            "accounts": [
                {
                    "id": "vercel-ai-gateway",
                    "label": "Vercel AI Gateway",
                    "providerInstanceId": "fx",
                    "windows": [
                        {
                            "id": "ai-gateway-credits",
                            "kind": "other",
                            "label": "Credits · $4.38",
                            "usedPercent": 14.18,
                        }
                    ],
                }
            ],
        }
        cache = bridge.QuotaCache(lambda: sample, ttl_s=60.0)
        server = bridge.ReusableThreadingHTTPServer(
            ("127.0.0.1", 0), bridge.make_handler(cache, fx_bin="/fake/fx")
        )
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            with urlopen(f"http://127.0.0.1:{port}/healthz") as resp:
                self.assertEqual(resp.status, 200)
                self.assertEqual(json.loads(resp.read()), {"ok": True, "fx": "/fake/fx"})

            with urlopen(f"http://127.0.0.1:{port}/quota") as resp:
                self.assertEqual(resp.status, 200)
                self.assertEqual(json.loads(resp.read()), sample)

            with self.assertRaises(HTTPError) as ctx:
                urlopen(f"http://127.0.0.1:{port}/unknown")
            try:
                self.assertEqual(ctx.exception.code, 404)
            finally:
                ctx.exception.close()
        finally:
            server.shutdown()
            server.server_close()


if __name__ == "__main__":
    unittest.main()
