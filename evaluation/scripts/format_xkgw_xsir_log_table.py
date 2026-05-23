#!/usr/bin/env python3
"""Parse eval_detection logs (KGW / X-KGW / X-SIR + optional STEAM-BO) into markdown / HTML tables.

Column order: KGW, X-KGW, X-SIR, **STEAM (ours)** (STEAM from ``kgw … STEAM-BO (lang)`` lines only).
Default inputs: ``results/gemma4/xkgw_xsir_kgw.txt`` and ``results/gemma4/steam.txt`` when present.
"""

from __future__ import annotations

import argparse
import html
import re
import sys
from pathlib import Path

# Longer alternatives first so "xkgw" is not parsed as "kgw".
STANDARD_HEADER_RE = re.compile(
    r"^\S+\s+(?P<method>xkgw|xsir|kgw)\s+\(seed=\d+\)\s+"
    r"(?:No-attack|Translation\s+\((?P<lang>[a-z]+)\))\s*$",
    re.IGNORECASE,
)
STEAM_KGW_HEADER_RE = re.compile(
    r"^\S+\s+kgw\s+\(seed=\d+\)\s+STEAM-BO\s+\((?P<lang>[a-z]+)\)\s*$",
    re.IGNORECASE,
)
# Any eval block start (ends current steam block); used when scanning steam.txt.
ANY_BLOCK_HEADER_RE = re.compile(
    r"^\S+\s+(?:xkgw|xsir|kgw)\s+\(seed=\d+\)\s+\S",
    re.IGNORECASE,
)
AUC_RE = re.compile(r"^AUC:\s*(?P<v>.+)$")
TPR01_RE = re.compile(r"^TPR@FPR=0\.01:\s*(?P<v>.+)$")

METHOD_ORDER = ("kgw", "xkgw", "xsir", "steam")


def _lang_from_standard(m: re.Match[str]) -> str:
    return m.group("lang") or "No-attack"


def parse_standard_log(text: str) -> dict[str, dict[str, dict[str, str]]]:
    """rows[lang][method] = {'auc': str, 'tpr01': str} for kgw / xkgw / xsir blocks."""
    rows: dict[str, dict[str, dict[str, str]]] = {}
    order: list[str] = []
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        m = STANDARD_HEADER_RE.match(lines[i].strip())
        if not m:
            i += 1
            continue
        method = m.group("method").lower()
        lang = _lang_from_standard(m)
        if lang not in rows:
            rows[lang] = {}
            order.append(lang)
        auc_val = tpr_val = ""
        j = i + 1
        while j < len(lines):
            line = lines[j]
            if STANDARD_HEADER_RE.match(line.strip()):
                break
            s = line.strip()
            if (am := AUC_RE.match(s)):
                auc_val = am.group("v").strip()
            if (tm := TPR01_RE.match(s)):
                tpr_val = tm.group("v").strip()
            j += 1
        rows[lang][method] = {"auc": auc_val, "tpr01": tpr_val}
        i = j

    unique = list(dict.fromkeys(order))
    ordered_langs = [x for x in unique if x == "No-attack"] + [x for x in unique if x != "No-attack"]
    return {k: rows[k] for k in ordered_langs}


def parse_steam_kgw_log(text: str) -> dict[str, dict[str, dict[str, str]]]:
    """Only ``... kgw (seed=*) STEAM-BO (lang)`` blocks → method key ``steam``."""
    rows: dict[str, dict[str, dict[str, str]]] = {}
    order: list[str] = []
    lines = text.splitlines()
    i = 0
    while i < len(lines):
        m = STEAM_KGW_HEADER_RE.match(lines[i].strip())
        if not m:
            i += 1
            continue
        lang = m.group("lang")
        if lang not in rows:
            rows[lang] = {}
            order.append(lang)
        auc_val = tpr_val = ""
        j = i + 1
        while j < len(lines):
            line = lines[j]
            t = line.strip()
            if STEAM_KGW_HEADER_RE.match(t) or ANY_BLOCK_HEADER_RE.match(t):
                break
            if (am := AUC_RE.match(t)):
                auc_val = am.group("v").strip()
            if (tm := TPR01_RE.match(t)):
                tpr_val = tm.group("v").strip()
            j += 1
        rows[lang]["steam"] = {"auc": auc_val, "tpr01": tpr_val}
        i = j

    unique = list(dict.fromkeys(order))
    ordered_langs = [x for x in unique if x == "No-attack"] + [x for x in unique if x != "No-attack"]
    return {k: rows[k] for k in ordered_langs}


def merge_row_dicts(
    *parts: dict[str, dict[str, dict[str, str]]],
) -> dict[str, dict[str, dict[str, str]]]:
    merged: dict[str, dict[str, dict[str, str]]] = {}
    lang_order: list[str] = []

    for part in parts:
        for lang in part:
            if lang not in merged:
                merged[lang] = {}
                lang_order.append(lang)
            merged[lang].update(part[lang])

    unique = list(dict.fromkeys(lang_order))
    ordered = [x for x in unique if x == "No-attack"] + [x for x in unique if x != "No-attack"]
    return {k: merged[k] for k in ordered}


def format_cell(
    rows: dict[str, dict[str, dict[str, str]]],
    lang: str,
    method: str,
    key: str,
) -> str:
    d = rows.get(lang, {}).get(method, {})
    v = d.get(key, "")
    return v if v else "—"


def method_header_cell(method: str, *, html_out: bool) -> str:
    if method == "steam":
        return "<strong>STEAM (ours)</strong>" if html_out else "**STEAM (ours)**"
    labels = {"kgw": "KGW", "xkgw": "X-KGW", "xsir": "X-SIR"}
    return labels[method]


def markdown_table(rows: dict[str, dict[str, dict[str, str]]]) -> str:
    langs = list(rows.keys())
    n = len(METHOD_ORDER)
    # Row 1: corner + AUC (n spacer cells) + TPR@1% (n spacer cells)
    r1 = [""] + ["**AUC**"] + [""] * (n - 1) + ["**TPR@1%**"] + [""] * (n - 1)
    r2 = ["**Language**"] + [method_header_cell(m, html_out=False) for m in METHOD_ORDER] * 2
    sep = "|" + "|".join([" --- "] * (1 + 2 * n)) + "|"
    out_lines = [
        "| " + " | ".join(r1) + " |",
        "| " + " | ".join(r2) + " |",
        sep,
    ]
    for lang in langs:
        row = [lang]
        for key in ("auc", "tpr01"):
            for m in METHOD_ORDER:
                row.append(format_cell(rows, lang, m, key))
        out_lines.append("| " + " | ".join(row) + " |")
    return "\n".join(out_lines)


def html_table(rows: dict[str, dict[str, dict[str, str]]]) -> str:
    langs = list(rows.keys())
    n = len(METHOD_ORDER)
    lines = [
        "<table>",
        "<thead>",
        "<tr>",
        '<th rowspan="2">Language</th>',
        f'<th colspan="{n}">AUC</th>',
        f'<th colspan="{n}">TPR@1%</th>',
        "</tr>",
        "<tr>",
        "".join(f"<th>{method_header_cell(m, html_out=True)}</th>" for m in METHOD_ORDER) * 2,
        "</tr>",
        "</thead>",
        "<tbody>",
    ]
    for lang in langs:
        tds = [f"<td>{html.escape(lang)}</td>"]
        for key in ("auc", "tpr01"):
            for m in METHOD_ORDER:
                cell = format_cell(rows, lang, m, key)
                tds.append(f"<td>{html.escape(cell)}</td>")
        lines.append("<tr>" + "".join(tds) + "</tr>")
    lines.extend(["</tbody>", "</table>"])
    return "\n".join(lines)


def _repo_root() -> Path:
    return Path(__file__).resolve().parents[2]


def parse_log_file(path: Path, text: str) -> dict[str, dict[str, dict[str, str]]]:
    """Use ``steam.txt`` basename for STEAM-only kgw rows; otherwise standard kgw/xkgw/xsir."""
    if path.name == "steam.txt":
        return parse_steam_kgw_log(text)
    std = parse_standard_log(text)
    if std:
        return std
    return parse_steam_kgw_log(text)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument(
        "logs",
        nargs="*",
        type=Path,
        help="Raw eval logs (standard: kgw/xkgw/xsir; file named steam.txt → kgw+STEAM-BO only)",
    )
    p.add_argument(
        "--steam",
        type=Path,
        metavar="PATH",
        help="Extra STEAM log (kgw + STEAM-BO rows only), e.g. if not named steam.txt",
    )
    p.add_argument(
        "--html",
        action="store_true",
        help="Emit HTML table with colspan headers instead of markdown pipe table",
    )
    args = p.parse_args()
    root = _repo_root()
    default_std = root / "results" / "gemma4" / "xkgw_xsir_kgw.txt"
    default_steam = root / "results" / "gemma4" / "steam.txt"
    legacy_std = root / "results" / "gemma4" / "xkgw_xsir.txt"

    log_paths: list[Path] = list(args.logs) if args.logs else []
    if not log_paths:
        if default_std.is_file():
            log_paths.append(default_std)
        elif legacy_std.is_file():
            log_paths.append(legacy_std)
        if default_steam.is_file() and default_steam not in log_paths:
            log_paths.append(default_steam)

    chunks: list[dict[str, dict[str, dict[str, str]]]] = []
    seen: set[Path] = set()
    for path in log_paths:
        rp = path.resolve()
        if rp in seen:
            continue
        seen.add(rp)
        if not path.is_file():
            print(f"Skip missing file: {path}", file=sys.stderr)
            continue
        text = path.read_text(encoding="utf-8", errors="replace")
        chunks.append(parse_log_file(path, text))

    if args.steam is not None:
        sp = args.steam
        if not sp.is_file():
            print(f"Missing --steam file: {sp}", file=sys.stderr)
        else:
            rp = sp.resolve()
            if rp not in seen:
                chunks.append(parse_steam_kgw_log(sp.read_text(encoding="utf-8", errors="replace")))
                seen.add(rp)

    if not chunks:
        print("No log files read; pass paths or add results under results/gemma4/.", file=sys.stderr)
        sys.exit(1)

    rows = merge_row_dicts(*chunks)
    if not rows:
        print("No blocks matched; check log format.", file=sys.stderr)
        sys.exit(1)

    out = html_table(rows) if args.html else markdown_table(rows)
    print(out)


if __name__ == "__main__":
    main()
