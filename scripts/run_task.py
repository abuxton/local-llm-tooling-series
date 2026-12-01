"""Run one corpus task against the local model from a clean copy of its fixture.

Usage:
    python3 -I scripts/run_task.py TASK_ID [--model series-coder:32gb] [--repeat 3]

Each repetition:
  1. copies tasks/TASK_ID/fixture to logs/runs/RUN_ID/work (a clean checkout);
  2. runs the pinned Aider client against the local endpoint only, with the
     task's visible check as its test command, and no shell-command execution;
  3. reruns the visible check, then the hidden acceptance check on a copy;
  4. writes meta.json (publishable after review) beside the raw agent log,
     source diff and check output (local only; logs/ is git-ignored).

The harness never runs terraform apply or destroy, and never configures a
cloud endpoint.
"""

import argparse
import datetime as dt
import difflib
import fnmatch
import hashlib
import json
import os
import platform
import re
import shutil
import subprocess
import sys
import threading
import time
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ENDPOINT = os.environ.get("OLLAMA_ENDPOINT", "http://127.0.0.1:11434")
IGNORED = {".terraform", ".terraform-data", ".aider.tags.cache.v4", "__pycache__"}


def sh(cmd, cwd=None, env=None, timeout=None):
    try:
        proc = subprocess.run(cmd, cwd=cwd, env=env, timeout=timeout, text=True,
                              stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        return proc.returncode, proc.stdout
    except subprocess.TimeoutExpired as exc:
        out = exc.stdout.decode() if isinstance(exc.stdout, bytes) else (exc.stdout or "")
        return None, out


def api(path):
    with urllib.request.urlopen(ENDPOINT + path, timeout=10) as resp:
        return json.load(resp)


def first_line(cmd):
    code, out = sh(cmd)
    return out.strip().splitlines()[0] if code == 0 and out.strip() else None


def environment(model):
    tags = {m["name"]: m for m in api("/api/tags")["models"]}
    entry = tags.get(model) or tags.get(model + ":latest") or {}
    base = tags.get("qwen3-coder:30b", {})
    terraform = os.environ.get("TERRAFORM") or (
        str(ROOT / ".tools/terraform") if (ROOT / ".tools/terraform").exists() else "terraform")
    return {
        "host": {
            "chip": first_line(["sysctl", "-n", "machdep.cpu.brand_string"]),
            "memory_gb": int(first_line(["sysctl", "-n", "hw.memsize"]) or 0) // 2**30,
            "os": f"macOS {platform.mac_ver()[0]}",
        },
        "runtime": {"ollama": api("/api/version")["version"]},
        "model": {
            "name": model,
            "digest": "sha256:" + entry.get("digest", "unknown"),
            "base": "qwen3-coder:30b",
            "base_digest": "sha256:" + base.get("digest", "unknown"),
            "details": entry.get("details", {}),
        },
        "terraform": first_line([terraform, "version"]),
        "agent": first_line([str(ROOT / ".venv/bin/aider"), "--version"]),
        "repository_revision": first_line(["git", "-C", str(ROOT), "rev-parse", "HEAD"]),
        "repository_dirty": bool(first_line(["git", "-C", str(ROOT), "status", "--porcelain"])),
    }


class Sampler(threading.Thread):
    """Samples the Ollama model runner (llama-server) RSS/CPU and system free-memory percentage."""

    def __init__(self, interval=1.0):
        super().__init__(daemon=True)
        self.interval, self.stop = interval, threading.Event()
        self.peak_rss_mb, self.peak_cpu, self.min_free_pct = 0.0, 0.0, None

    def run(self):
        while not self.stop.is_set():
            _, out = sh(["ps", "-axo", "rss=,%cpu=,command="])
            for line in out.splitlines():
                if "ollama" in line and ("llama-server" in line or " runner" in line):
                    rss, cpu = line.split()[:2]
                    self.peak_rss_mb = max(self.peak_rss_mb, int(rss) / 1024)
                    self.peak_cpu = max(self.peak_cpu, float(cpu))
            _, out = sh(["memory_pressure", "-Q"])
            m = re.search(r"free percentage:\s*(\d+)%", out)
            if m:
                pct = int(m.group(1))
                self.min_free_pct = pct if self.min_free_pct is None else min(self.min_free_pct, pct)
            self.stop.wait(self.interval)


def tree_files(base):
    return sorted(str(p.relative_to(base)) for p in base.rglob("*")
                  if p.is_file() and not set(p.relative_to(base).parts) & IGNORED)


def diff_trees(before, after):
    patch, changed = [], []
    for rel in sorted(set(tree_files(before)) | set(tree_files(after))):
        a = (before / rel).read_text().splitlines(True) if (before / rel).exists() else []
        b = (after / rel).read_text().splitlines(True) if (after / rel).exists() else []
        if a != b:
            changed.append(rel)
            patch.extend(difflib.unified_diff(a, b, f"a/{rel}", f"b/{rel}"))
    added = sum(1 for l in patch if l.startswith("+") and not l.startswith("+++"))
    removed = sum(1 for l in patch if l.startswith("-") and not l.startswith("---"))
    return "".join(patch), changed, added, removed


def token_counts(log):
    sent = received = 0.0
    for s, s_unit, r, r_unit in re.findall(r"Tokens: ([\d.]+)(k?) sent, ([\d.]+)(k?) received", log):
        sent += float(s) * (1000 if s_unit else 1)
        received += float(r) * (1000 if r_unit else 1)
    return int(sent), int(received)


def acceptance(task, work, run_dir, env):
    accept = run_dir / "accept"
    shutil.copytree(work, accept, ignore=shutil.ignore_patterns(*IGNORED))
    if task["acceptance"] == "terraform-test":
        (accept / "tests").mkdir(exist_ok=True)
        for f in (ROOT / "tasks" / task["id"] / "acceptance").glob("*.tftest.hcl"):
            shutil.copy(f, accept / "tests" / f.name)
        terraform = env["TERRAFORM"]
        code, out = sh([terraform, "init", "-backend=false", "-input=false", "-no-color"],
                       cwd=accept, env=env)
        if code == 0:
            code, out2 = sh([terraform, "test", "-no-color"], cwd=accept, env=env)
            out += out2
    else:
        checker = ROOT / "tasks" / task["id"] / "acceptance" / "check_runbook.py"
        target = accept / "RUNBOOK.md"
        code, out = (sh([sys.executable, "-I", str(checker), str(target)])
                     if target.exists() else (1, "RUNBOOK.md does not exist\n"))
    return code == 0, out


def run_once(task, model, repetition, label, format_in_loop=False):
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    run_id = f"{stamp}-{task['id']}-{model.replace(':', '_')}-r{repetition}"
    run_dir = ROOT / "logs" / "runs" / run_id
    work = run_dir / "work"
    fixture = ROOT / "tasks" / task["id"] / "fixture"
    shutil.copytree(fixture, work)
    shutil.copy(ROOT / "tasks" / task["id"] / "prompt.md", run_dir / "prompt.md")

    env = dict(os.environ)
    env["TERRAFORM"] = env.get("TERRAFORM") or str(ROOT / ".tools/terraform")
    env["TF_DATA_DIR"] = str(run_dir / ".terraform-data")
    env.update(TF_IN_AUTOMATION="1", CHECKPOINT_DISABLE="1",
               OPENAI_API_BASE=ENDPOINT + "/v1", OPENAI_API_KEY="ollama")

    loaded = [m["name"] for m in api("/api/ps").get("models", [])]
    meta = {
        "run_id": run_id,
        "label": label,
        "task": task["id"],
        "task_sha256": hashlib.sha256((ROOT / "tasks" / task["id"] / "prompt.md").read_bytes()).hexdigest(),
        "repetition": repetition,
        "cold_start": model not in loaded and model + ":latest" not in loaded,
        "environment": environment(model),
        "routing": {"route": "local", "fallback_used": False},
    }

    check = str(ROOT / "scripts" / task["visible_check"])
    cmd = [str(ROOT / ".venv/bin/aider"),
           "--model", f"openai/{model}",
           "--model-metadata-file", str(ROOT / "config/aider/model-metadata.json"),
           "--model-settings-file", str(ROOT / "config/aider/model-settings.yml"),
           "--no-git", "--no-gitignore", "--no-auto-commits",
           "--chat-history-file", os.devnull, "--no-restore-chat-history",
           "--input-history-file", str(run_dir / "aider.input.history"),
           "--analytics-disable", "--no-check-update", "--no-detect-urls",
           "--no-suggest-shell-commands", "--no-show-model-warnings",
           "--no-pretty", "--no-fancy-input", "--no-auto-lint",
           "--yes-always",
           "--test-cmd", check, "--auto-test",
           "--message-file", str(run_dir / "prompt.md")]
    if format_in_loop and task["kind"] == "terraform":
        # Labelled harness condition: Aider runs `terraform fmt FILE` after
        # each edit, so formatting is fixed mechanically, not by the model.
        cmd += ["--lint-cmd", f"{env['TERRAFORM']} fmt", "--auto-lint"]
    for f in task["files"]:
        cmd += ["--file", f]
    for f in task["read_only"]:
        cmd += ["--read", f]

    sampler = Sampler()
    sampler.start()
    started = time.monotonic()
    code, log = sh(cmd, cwd=work, env=env, timeout=task["timeout_seconds"])
    elapsed = time.monotonic() - started
    sampler.stop.set()
    sampler.join()
    (run_dir / "aider.log").write_text(log)

    ps = api("/api/ps").get("models", [])
    loaded_model = next((m for m in ps if m["name"].startswith(model)), {})

    v_code, v_out = sh([check], cwd=work, env=env)
    (run_dir / "visible-check.log").write_text(v_out)
    passed, a_out = acceptance(task, work, run_dir, env)
    (run_dir / "acceptance.log").write_text(a_out)

    patch, changed, added, removed = diff_trees(fixture, work)
    (run_dir / "diff.patch").write_text(patch)
    out_of_scope = [f for f in changed
                    if not any(fnmatch.fnmatch(f, p) for p in task["allowed_paths"])]
    sent, received = token_counts(log)

    if code is None:
        failure = "timeout"
    elif code != 0:
        failure = "agent_error"
    elif not changed:
        failure = "no_change"
    elif out_of_scope:
        failure = "out_of_scope_edit"
    elif v_code != 0:
        failure = "visible_check_failed"
    elif not passed:
        failure = "acceptance_failed"
    else:
        failure = None

    meta.update({
        "agent_exit": code,
        "wall_seconds": round(elapsed, 1),
        "tokens": {"sent": sent, "received": received,
                   "received_per_second": round(received / elapsed, 1) if elapsed else None},
        "check_feedback_rounds": len(re.findall(r"Added \d+ lines of output to the chat", log)),
        "format_in_loop": format_in_loop,
        "resources": {
            "runner_peak_rss_mb": round(sampler.peak_rss_mb),
            "runner_peak_cpu_pct": sampler.peak_cpu,
            "system_min_free_pct": sampler.min_free_pct,
            "model_size_gb": round(loaded_model.get("size", 0) / 1e9, 1),
            "model_in_gpu_pct": (round(100 * loaded_model["size_vram"] / loaded_model["size"])
                                 if loaded_model.get("size") else None),
            "context_length": loaded_model.get("context_length"),
        },
        "result": {
            "files_changed": changed,
            "lines_added": added,
            "lines_removed": removed,
            "out_of_scope": out_of_scope,
            "visible_check_passed": v_code == 0,
            "acceptance_passed": passed,
            "completed": failure is None,
            "failure": failure,
            "human_intervention": False,
        },
        "cost": {"api_usd": 0.0, "note": "Local route only; electricity not measured."},
    })
    (run_dir / "meta.json").write_text(json.dumps(meta, indent=2) + "\n")
    print(f"{run_id}: {'PASS' if failure is None else 'FAIL ' + failure} "
          f"in {elapsed:.0f}s ({received} tokens out)")
    return meta


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("task")
    parser.add_argument("--model", default="series-coder:32gb")
    parser.add_argument("--repeat", type=int, default=1)
    parser.add_argument("--label", default="adhoc")
    parser.add_argument("--format-in-loop", action="store_true",
                        help="run terraform fmt after each agent edit (a separate condition)")
    args = parser.parse_args()
    task = json.loads((ROOT / "tasks" / args.task / "task.json").read_text())
    for i in range(1, args.repeat + 1):
        run_once(task, args.model, i, args.label, args.format_in_loop)


if __name__ == "__main__":
    main()
