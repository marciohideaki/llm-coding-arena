"""Local model server backends — Ollama and llama-swap.

Stub implementations. The full benchmark runner will use these to preflight
local models (unload, preload, health check). For the cloud-only initial
sweep these are not required — `models.json` cloud entries route through
opencode's home config directly.
"""

from __future__ import annotations

import json
import urllib.error
import urllib.request
from abc import ABC, abstractmethod
from dataclasses import dataclass


@dataclass
class LocalModelBackend(ABC):
    api_base: str

    @abstractmethod
    def health_check(self) -> bool: ...

    @abstractmethod
    def preload(self, model: str, context_size: int) -> bool: ...

    @abstractmethod
    def unload(self, model: str) -> None: ...


def _http_get_json(url: str, timeout: int = 10) -> dict | None:
    try:
        with urllib.request.urlopen(url, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8", errors="replace"))
    except (urllib.error.URLError, json.JSONDecodeError, TimeoutError):
        return None


def _http_post_json(url: str, payload: dict, timeout: int = 60) -> dict | None:
    try:
        req = urllib.request.Request(
            url,
            data=json.dumps(payload).encode("utf-8"),
            headers={"Content-Type": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return json.loads(resp.read().decode("utf-8", errors="replace"))
    except (urllib.error.URLError, json.JSONDecodeError, TimeoutError):
        return None


class OllamaBackend(LocalModelBackend):
    def health_check(self) -> bool:
        return _http_get_json(f"{self.api_base}/api/tags") is not None

    def preload(self, model: str, context_size: int) -> bool:
        resp = _http_post_json(
            f"{self.api_base}/api/generate",
            {"model": model, "prompt": "ping", "options": {"num_ctx": context_size}, "stream": False},
            timeout=180,
        )
        return resp is not None

    def unload(self, model: str) -> None:
        _http_post_json(
            f"{self.api_base}/api/generate",
            {"model": model, "keep_alive": 0, "stream": False},
            timeout=10,
        )


class LlamaSwapBackend(LocalModelBackend):
    def health_check(self) -> bool:
        return _http_get_json(f"{self.api_base}/v1/models") is not None

    def preload(self, model: str, context_size: int) -> bool:
        resp = _http_post_json(
            f"{self.api_base}/v1/chat/completions",
            {"model": model, "messages": [{"role": "user", "content": "ping"}], "max_tokens": 1},
            timeout=180,
        )
        return resp is not None

    def unload(self, model: str) -> None:
        # llama-swap manages model lifecycle server-side — no client-side unload
        return None


def create_backend(kind: str, api_base: str) -> LocalModelBackend:
    if kind == "ollama":
        return OllamaBackend(api_base=api_base)
    if kind == "llama-swap":
        return LlamaSwapBackend(api_base=api_base)
    raise ValueError(f"unknown backend kind {kind!r}")
