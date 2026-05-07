"""BenchmarkConfig — model registry loader and selection helpers."""

from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any


@dataclass
class ModelEntry:
    slug: str
    label: str
    id: str
    provider: str
    runner_type: str = "opencode"
    skip_by_default: bool = False
    enable_followup: bool = True
    benchmark_context_override: int | None = None
    codex_reasoning_effort: str | None = None
    env_overrides: dict[str, str] = field(default_factory=dict)
    selection_reason: str = ""
    raw: dict[str, Any] = field(default_factory=dict)

    @classmethod
    def from_dict(cls, data: dict[str, Any]) -> "ModelEntry":
        return cls(
            slug=data["slug"],
            label=data.get("label", data["slug"]),
            id=data["id"],
            provider=data.get("provider", "openrouter"),
            runner_type=data.get("runner_type", "opencode"),
            skip_by_default=bool(data.get("skip_by_default", False)),
            enable_followup=bool(data.get("enable_followup", data.get("provider") != "ollama")),
            benchmark_context_override=data.get("benchmark_context_override"),
            codex_reasoning_effort=data.get("codex_reasoning_effort"),
            env_overrides=dict(data.get("env_overrides", {})),
            selection_reason=data.get("selection_reason", ""),
            raw=data,
        )


@dataclass
class BenchmarkConfig:
    runner_command_default: list[str]
    runner_notes: list[str]
    models: list[ModelEntry]
    raw: dict[str, Any]

    @classmethod
    def load(cls, path: Path) -> "BenchmarkConfig":
        data = json.loads(path.read_text(encoding="utf-8"))
        runner = data.get("runner", {})
        cmd = [runner.get("command", "opencode"), *runner.get("args", [])]
        return cls(
            runner_command_default=cmd,
            runner_notes=list(runner.get("notes", [])),
            models=[ModelEntry.from_dict(m) for m in data.get("models", [])],
            raw=data,
        )

    def select(self, slugs: list[str] | None = None, include_skipped: bool = False) -> list[ModelEntry]:
        if slugs:
            wanted = set(slugs)
            return [m for m in self.models if m.slug in wanted]
        return [m for m in self.models if include_skipped or not m.skip_by_default]
