"""Summarise run metadata into publishable Markdown tables.

Usage: python3 -I scripts/summarise_runs.py [--label LABEL]

Reads only logs/runs/*/meta.json. It never reads prompts, agent transcripts,
diffs, or check output, so the summary contains no raw model text.
"""

import argparse
import json
import statistics
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def load(label):
    runs = []
    for path in sorted((ROOT / "logs" / "runs").glob("*/meta.json")):
        meta = json.loads(path.read_text())
        if label is None or meta.get("label") == label:
            runs.append(meta)
    return runs


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--label")
    runs = load(parser.parse_args().label)
    if not runs:
        raise SystemExit("No runs found.")

    env = runs[0]["environment"]
    print("## Environment\n")
    print("| Item | Value |\n| --- | --- |")
    print(f"| Host | {env['host']['chip']}, {env['host']['memory_gb']} GB, {env['host']['os']} |")
    print(f"| Runtime | Ollama {env['runtime']['ollama']} |")
    print(f"| Model | `{env['model']['name']}` from `{env['model']['base']}` "
          f"(`{env['model']['base_digest'][:19]}…`), "
          f"{env['model']['details'].get('quantization_level', '?')} |")
    print(f"| Agent | {env['agent']} |")
    print(f"| Terraform | {env['terraform']} |")
    if any(r.get("acceptance_rescored_at_revision") for r in runs):
        rev = next(r["acceptance_rescored_at_revision"] for r in runs if r.get("acceptance_rescored_at_revision"))
        print(f"| Acceptance re-scored | at `{rev[:7]}` (checker fix; model output unchanged) |")
    print(f"| Repository revision | `{env['repository_revision'][:7]}`"
          f"{' (uncommitted changes)' if env['repository_dirty'] else ''} |")

    print("\n## Per-task results\n")
    print("| Task | Runs | Completed | Visible check | Acceptance | Median wall (s) "
          "| Median tokens out | Failures |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- |")
    by_task = defaultdict(list)
    for r in runs:
        by_task[r["task"]].append(r)
    for task, rs in by_task.items():
        failures = defaultdict(int)
        for r in rs:
            if r["result"]["failure"]:
                failures[r["result"]["failure"]] += 1
        n = len(rs)
        print(f"| {task} | {n} "
              f"| {sum(r['result']['completed'] for r in rs)}/{n} "
              f"| {sum(r['result']['visible_check_passed'] for r in rs)}/{n} "
              f"| {sum(r['result']['acceptance_passed'] for r in rs)}/{n} "
              f"| {statistics.median(r['wall_seconds'] for r in rs):.0f} "
              f"| {statistics.median(r['tokens']['received'] for r in rs):.0f} "
              f"| {', '.join(f'{k} ×{v}' for k, v in failures.items()) or 'none'} |")

    print("\n## Per-run record\n")
    print("| Run | Task | Rep | Cold | Wall (s) | Tokens in/out | Out tok/s "
          "| Check feedback | Runner peak RSS (MB) | Min free mem | Model in GPU | Result |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |")
    for r in runs:
        res, tok = r["resources"], r["tokens"]
        print(f"| `{r['run_id'][:16]}` | {r['task']} | {r['repetition']} "
              f"| {'yes' if r['cold_start'] else 'no'} | {r['wall_seconds']:.0f} "
              f"| {tok['sent']}/{tok['received']} | {tok['received_per_second']} "
              f"| {r.get('check_feedback_rounds', '?')} | {res['runner_peak_rss_mb']} | {res['system_min_free_pct']}% "
              f"| {res['model_in_gpu_pct']}% "
              f"| {'pass' if r['result']['completed'] else r['result']['failure']} |")


if __name__ == "__main__":
    main()
