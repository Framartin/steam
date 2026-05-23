#!/usr/bin/env python3
"""Aggregate mean timings from detector.py --latency_jsonl output (one JSON per line)."""
from __future__ import annotations

import argparse
import json
import statistics
import sys
from typing import Any, Dict, List


def _mean(xs: List[float]) -> float:
    return statistics.mean(xs) if xs else 0.0


def main() -> None:
    p = argparse.ArgumentParser(description="Summarize STEAM latency JSONL from --latency_jsonl")
    p.add_argument("jsonl_path", nargs="?", help="Path to latency .jsonl (default: stdin)")
    args = p.parse_args()

    rows: List[Dict[str, Any]] = []
    if args.jsonl_path:
        with open(args.jsonl_path, encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if line:
                    rows.append(json.loads(line))
    else:
        for line in sys.stdin:
            line = line.strip()
            if line:
                rows.append(json.loads(line))

    if not rows:
        print("No rows.", file=sys.stderr)
        sys.exit(1)

    keys = [
        "sec_wall_bo",
        "sec_sum_translate",
        "sec_sum_detect",
        "sec_sum_bo_gp_fit",
        "sec_sum_bo_acquisition",
        "sec_other_bo_loop",
        "sec_wall_human_followup",
        "sec_sum_translate_human",
        "sec_sum_detect_human",
    ]
    n = len(rows)
    means = {k: _mean([float(r.get(k, 0.0)) for r in rows]) for k in keys}

    # Per-text "detection" wall for reviewer: BO on watermarked text only (excludes human follow-up).
    per_text_bo = [float(r.get("sec_wall_bo", 0.0)) for r in rows]
    mean_bo = _mean(per_text_bo)

    print(f"n_texts={n}")
    print(
        f"mean_sec_wall_bo_per_text (STEAM BO on watermarked text; "
        f"budget max_evaluations={rows[0].get('max_evaluations', '?')}): {mean_bo:.4f}"
    )
    print("Component means (seconds, summed over BO evaluations per text unless noted):")
    for k in keys:
        print(f"  {k}: {means[k]:.6f}")
    print(
        "  (sec_sum_translate = defender translate API incl. rate-limit sleep; "
        "sec_sum_detect = local KGW detect; sec_sum_bo_gp_fit / sec_sum_bo_acquisition = BO surrogate; "
        "sec_other_bo_loop = Python/overhead not attributed above.)"
    )

    # End-to-end including human line (matches one full iteration of the inner loop in run())
    e2e = []
    for r in rows:
        e2e.append(float(r.get("sec_wall_bo", 0.0)) + float(r.get("sec_wall_human_followup", 0.0)))
    print(f"mean_sec_wall_bo_plus_human_followup_per_text: {_mean(e2e):.4f}")


if __name__ == "__main__":
    main()
