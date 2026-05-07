#!/usr/bin/env python3
"""analyze_results_runtime.py — boot each generated Phoenix project and confirm it actually runs.

Pipeline per slug:
    1. mix deps.get
    2. mix compile
    3. start `mix phx.server` in background, poll http://localhost:<port>/ for HTTP 200
    4. docker build -t llm-coding-arena-<slug> .
    5. docker compose up --build -d, poll, then docker compose down
    6. invoke scripts/browser_probe.mjs to load the LiveView and submit a message

Each step writes a per-step JSON result. Aggregated as results/<slug>/runtime_validation.json.
"""

from __future__ import annotations

import argparse
import json
import os
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT / "scripts"))

from benchmark.util import save_json, utc_now_iso  # noqa: E402


def find_free_port(start: int = 4000, end: int = 4099) -> int:
    for port in range(start, end + 1):
        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
            try:
                s.bind(("127.0.0.1", port))
                return port
            except OSError:
                continue
    raise RuntimeError(f"no free port in range {start}-{end}")


def http_poll(url: str, timeout_seconds: int) -> dict:
    """Poll url every 2s for up to timeout_seconds. Return {ok, status, elapsed}."""
    deadline = time.monotonic() + timeout_seconds
    last_err = ""
    while time.monotonic() < deadline:
        try:
            req = urllib.request.Request(url, headers={"User-Agent": "llm-coding-arena-validator"})
            with urllib.request.urlopen(req, timeout=5) as resp:
                return {"ok": True, "status": resp.status, "url": url, "elapsed": "ok"}
        except urllib.error.HTTPError as e:
            last_err = f"HTTP {e.code}"
            if e.code in {200, 302}:
                return {"ok": True, "status": e.code, "url": url}
        except Exception as e:  # noqa: BLE001
            last_err = str(e)
        time.sleep(2)
    return {"ok": False, "url": url, "last_err": last_err}


def run_step(name: str, cmd: list[str], cwd: Path, timeout: int, log_dir: Path) -> dict:
    log_dir.mkdir(parents=True, exist_ok=True)
    stdout_path = log_dir / f"{name}.stdout.log"
    stderr_path = log_dir / f"{name}.stderr.log"
    started = time.monotonic()
    try:
        with stdout_path.open("wb") as out, stderr_path.open("wb") as err:
            proc = subprocess.Popen(cmd, cwd=str(cwd), stdout=out, stderr=err)
            exit_code = proc.wait(timeout=timeout)
        elapsed = time.monotonic() - started
        return {
            "step": name,
            "ok": exit_code == 0,
            "exit_code": exit_code,
            "elapsed_seconds": round(elapsed, 2),
            "stdout": str(stdout_path),
            "stderr": str(stderr_path),
        }
    except subprocess.TimeoutExpired:
        proc.kill()
        return {
            "step": name,
            "ok": False,
            "exit_code": None,
            "elapsed_seconds": timeout,
            "stdout": str(stdout_path),
            "stderr": str(stderr_path),
            "note": "timeout",
        }
    except FileNotFoundError as e:
        return {"step": name, "ok": False, "note": f"command not found: {e}"}


def validate_one(slug: str, results_dir: Path) -> dict:
    project_dir = results_dir / slug / "project"
    log_dir = results_dir / slug / "runtime"
    if not project_dir.exists():
        return {"slug": slug, "ok": False, "error": f"project dir not found at {project_dir}"}

    report = {
        "slug": slug,
        "started_at": utc_now_iso(),
        "project_dir": str(project_dir),
        "steps": [],
    }

    # Step 1: deps.get
    report["steps"].append(run_step("mix_deps_get", ["mix", "deps.get"], project_dir, 300, log_dir))
    # Step 2: compile
    report["steps"].append(run_step("mix_compile", ["mix", "compile"], project_dir, 300, log_dir))

    # Step 3: phx.server background + poll
    port = find_free_port()
    env = os.environ.copy()
    env["PORT"] = str(port)
    env.setdefault("OPENROUTER_API_KEY", "dummy-for-boot")
    server_log = log_dir / "phx_server.log"
    log_dir.mkdir(parents=True, exist_ok=True)
    with server_log.open("wb") as logf:
        server_proc = subprocess.Popen(
            ["mix", "phx.server"],
            cwd=str(project_dir),
            env=env,
            stdout=logf,
            stderr=subprocess.STDOUT,
        )
    poll = http_poll(f"http://127.0.0.1:{port}/", 60)
    report["steps"].append({"step": "phx_server_boot", **poll, "port": port, "log": str(server_log)})
    server_proc.terminate()
    try:
        server_proc.wait(timeout=10)
    except subprocess.TimeoutExpired:
        server_proc.kill()

    # Step 4: docker build
    report["steps"].append(run_step(
        "docker_build",
        ["docker", "build", "-t", f"llm-coding-arena-{slug}", "."],
        project_dir,
        900,
        log_dir,
    ))

    # Step 5: docker compose up
    report["steps"].append(run_step(
        "docker_compose_up",
        ["docker", "compose", "up", "--build", "-d"],
        project_dir,
        600,
        log_dir,
    ))
    # Wait for compose to be healthy
    poll2 = http_poll(f"http://127.0.0.1:4000/", 120)
    report["steps"].append({"step": "docker_compose_health", **poll2})
    run_step("docker_compose_down", ["docker", "compose", "down"], project_dir, 60, log_dir)

    # Step 6: browser probe (only if compose came up — otherwise skip)
    if poll2.get("ok"):
        report["steps"].append(run_step(
            "browser_probe",
            ["node", str(REPO_ROOT / "scripts" / "browser_probe.mjs"), "--url", "http://127.0.0.1:4000/", "--out-dir", str(log_dir)],
            project_dir,
            120,
            log_dir,
        ))
    else:
        report["steps"].append({"step": "browser_probe", "ok": False, "note": "skipped — compose not healthy"})

    report["ended_at"] = utc_now_iso()
    report["all_ok"] = all(s.get("ok") for s in report["steps"])
    save_json(results_dir / slug / "runtime_validation.json", report)
    return report


def parse_args(argv: list[str]) -> argparse.Namespace:
    p = argparse.ArgumentParser(description="Boot each generated project and verify runtime")
    p.add_argument("--model", action="append", default=[], help="slug (repeatable)")
    p.add_argument("--all", action="store_true")
    p.add_argument("--results-dir", default="results")
    return p.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    results_dir = REPO_ROOT / args.results_dir
    if args.all:
        slugs = sorted(p.name for p in results_dir.iterdir() if (p / "project").exists())
    else:
        slugs = args.model
    if not slugs:
        print("no slugs (use --model or --all)", file=sys.stderr)
        return 2
    for slug in slugs:
        print(f"[validate] {slug}")
        report = validate_one(slug, results_dir)
        print(f"  all_ok={report.get('all_ok')} steps={len(report.get('steps', []))}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
