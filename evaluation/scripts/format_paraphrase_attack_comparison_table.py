#!/usr/bin/env python3
"""Build markdown tables: baseline (translation-only) vs post-paraphrase attack.

Parses the same eval_detection block shape as ``format_xkgw_xsir_log_table.py``:

- **Baseline**: ``results/gemma4/xkgw_xsir_kgw.txt`` (KGW / X-KGW / X-SIR) +
  ``results/gemma4/steam.txt`` (STEAM-BO rows).
- **Post-paraphrase**: ``results/gemma4/paraphrase_then_translate.txt`` and/or
  ``results/gemma4/paraphrase_then_translate_steam.txt`` — each file may contain
  either ``… post-paraphrase attack (lang)`` (detect.py eval) or
  ``… kgw … (lang) defender=… (post-paraphrase attack)`` (STEAM eval); both patterns
  are scanned from every paraphrase log path you pass.

By default only **de, hi, iw** are shown (override with ``--langs``).

Example::

    python evaluation/scripts/format_paraphrase_attack_comparison_table.py \\
        -o results/gemma4/paraphrase_attack_tables.md
"""

from __future__ import annotations

import argparse
import importlib.util
import sys
from pathlib import Path

import re

# --- Post-paraphrase log headers (evaluate_detection_post_paraphrase.sh / evaluate_steam_translate_paraphrase.sh)

POST_PARAPHRASE_STANDARD_RE = re.compile(
    r"^\S+\s+(?P<method>xkgw|xsir|kgw)\s+seed=\d+\s+post-paraphrase attack\s+\((?P<lang>[a-z]+)\)\s*$",
    re.IGNORECASE,
)
POST_PARAPHRASE_STEAM_RE = re.compile(
    r"^\S+\s+kgw\s+seed=\d+\s+(?P<lang>[a-z]+)\s+defender=\S+\s+\(post-paraphrase attack\)\s*$",
    re.IGNORECASE,
)

AUC_RE = re.compile(r"^AUC:\s*(?P<v>.+)$")
TPR01_RE = re.compile(r"^TPR@FPR=0\.01:\s*(?P<v>.+)$")


def _repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def _load_formatter():
    path = _repo_root() / "evaluation" / "scripts" / "format_xkgw_xsir_log_table.py"
    spec = importlib.util.spec_from_file_location("fmt_xkgw", path)
    if spec is None or spec.loader is None:
        raise RuntimeError(f"Cannot load formatter module from {path}")
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _parse_block(
    lines: list[str],
    j: int,
    break_pred,
) -> tuple[dict[str, str], int]:
    auc_val = tpr_val = ""
    while j < len(lines):
        line = lines[j]
        if break_pred(line.strip()):
            break
        s = line.strip()
        if (am := AUC_RE.match(s)):
            auc_val = am.group("v").strip()
        if (tm := TPR01_RE.match(s)):
            tpr_val = tm.group("v").strip()
        j += 1
    return {"auc": auc_val, "tpr01": tpr_val}, j


def parse_post_paraphrase_standard(text: str) -> dict[str, dict[str, dict[str, str]]]:
    """kgw / xkgw / xsir rows from ``… post-paraphrase attack (lang)`` headers."""
    rows: dict[str, dict[str, dict[str, str]]] = {}
    order: list[str] = []
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        m = POST_PARAPHRASE_STANDARD_RE.match(lines[i].strip())
        if not m:
            i += 1
            continue
        method = m.group("method").lower()
        lang = m.group("lang")
        if lang not in rows:
            rows[lang] = {}
            order.append(lang)

        def _break(t: str) -> bool:
            return bool(
                POST_PARAPHRASE_STANDARD_RE.match(t)
                or POST_PARAPHRASE_STEAM_RE.match(t)
            )

        cell, j = _parse_block(lines, i + 1, _break)
        rows[lang][method] = cell
        i = j
    unique = list(dict.fromkeys(order))
    return {k: rows[k] for k in unique}


def parse_post_paraphrase_steam(text: str) -> dict[str, dict[str, dict[str, str]]]:
    """STEAM rows from ``… kgw … (lang) defender=… (post-paraphrase attack)``."""
    rows: dict[str, dict[str, dict[str, str]]] = {}
    order: list[str] = []
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        m = POST_PARAPHRASE_STEAM_RE.match(lines[i].strip())
        if not m:
            i += 1
            continue
        lang = m.group("lang")
        if lang not in rows:
            rows[lang] = {}
            order.append(lang)

        def _break(t: str) -> bool:
            return bool(
                POST_PARAPHRASE_STANDARD_RE.match(t) or POST_PARAPHRASE_STEAM_RE.match(t)
            )

        cell, j = _parse_block(lines, i + 1, _break)
        rows[lang]["steam"] = cell
        i = j
    unique = list(dict.fromkeys(order))
    return {k: rows[k] for k in unique}


def parse_paraphrase_log_paths(
    paths: list[Path], merge_row_dicts
) -> dict[str, dict[str, dict[str, str]]]:
    chunks: list[dict[str, dict[str, dict[str, str]]]] = []
    for path in paths:
        if not path.is_file():
            print(f"Skip missing paraphrase log: {path}", file=sys.stderr)
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        chunks.append(
            merge_row_dicts(
                parse_post_paraphrase_standard(text),
                parse_post_paraphrase_steam(text),
            )
        )
    if not chunks:
        return {}
    return merge_row_dicts(*chunks)


def slice_langs(
    rows: dict[str, dict[str, dict[str, str]]], langs: list[str]
) -> dict[str, dict[str, dict[str, str]]]:
    return {L: dict(rows.get(L, {})) for L in langs}


def main() -> None:
    f = _load_formatter()

    root = _repo_root()
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "--baseline-std",
        type=Path,
        default=root / "results" / "gemma4" / "xkgw_xsir_kgw.txt",
        help="Baseline KGW / X-KGW / X-SIR log (Translation (lang))",
    )
    p.add_argument(
        "--baseline-steam",
        type=Path,
        default=root / "results" / "gemma4" / "steam.txt",
        help="Baseline STEAM log (STEAM-BO (lang))",
    )
    p.add_argument(
        "--paraphrase",
        type=Path,
        nargs="*",
        default=None,
        help="Post-paraphrase eval logs (omit to use paraphrase_then_translate.txt + _steam.txt)",
    )
    p.add_argument(
        "--langs",
        type=str,
        default="de,hi,iw",
        help="Comma-separated language codes (row order)",
    )
    p.add_argument(
        "-o",
        "--output",
        type=Path,
        default=None,
        help="Write markdown to this file instead of stdout",
    )
    p.add_argument(
        "--html",
        action="store_true",
        help="Emit HTML instead of markdown for each table",
    )
    args = p.parse_args()

    langs = [x.strip() for x in args.langs.split(",") if x.strip()]
    if not langs:
        print("No languages in --langs", file=sys.stderr)
        sys.exit(1)

    para_paths: list[Path]
    if args.paraphrase:
        para_paths = list(args.paraphrase)
    else:
        para_paths = [
            root / "results" / "gemma4" / "paraphrase_then_translate.txt",
            root / "results" / "gemma4" / "paraphrase_then_translate_steam.txt",
        ]

    baseline: dict[str, dict[str, dict[str, str]]] = {}
    if args.baseline_std.is_file():
        baseline = f.parse_standard_log(
            args.baseline_std.read_text(encoding="utf-8", errors="replace")
        )
    else:
        print(f"Missing baseline std log: {args.baseline_std}", file=sys.stderr)
    if args.baseline_steam.is_file():
        baseline = f.merge_row_dicts(
            baseline,
            f.parse_steam_kgw_log(
                args.baseline_steam.read_text(encoding="utf-8", errors="replace")
            ),
        )
    else:
        print(f"Missing baseline steam log: {args.baseline_steam}", file=sys.stderr)

    baseline_tbl = slice_langs(baseline, langs)
    paraphrase_tbl = slice_langs(parse_paraphrase_log_paths(para_paths, f.merge_row_dicts), langs)

    title_base = "### Baseline (Google translation attack, no LLM paraphrase)"
    title_para = "### Post-paraphrase attack (translate → in-language LLM paraphrase)"
    if args.html:
        block_base = f.html_table(baseline_tbl)
        block_para = f.html_table(paraphrase_tbl)
    else:
        block_base = f.markdown_table(baseline_tbl)
        block_para = f.markdown_table(paraphrase_tbl)

    out = f"{title_base}\n\n{block_base}\n\n{title_para}\n\n{block_para}\n"
    if args.output is not None:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        args.output.write_text(out, encoding="utf-8")
    else:
        print(out, end="")


if __name__ == "__main__":
    main()
