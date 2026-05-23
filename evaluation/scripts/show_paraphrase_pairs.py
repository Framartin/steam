#!/usr/bin/env python3
"""Print original vs post-paraphrase lines (same order; jsonl with --field, default response)."""

import argparse
import json
import textwrap


def read_responses(path: str, field: str, max_lines: int):
    out = []
    with open(path, encoding="utf-8") as f:
        for i, line in enumerate(f):
            if i >= max_lines:
                break
            obj = json.loads(line)
            out.append(obj.get(field, ""))
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--original", required=True, help="e.g. mc4.en-de.mod.jsonl")
    p.add_argument("--paraphrased", required=True, help="e.g. mc4.en-de.mod.post_paraphrase.jsonl")
    p.add_argument("-n", type=int, default=8, help="How many pairs to print")
    p.add_argument("--field", default="response", help="JSON field to compare")
    p.add_argument("--width", type=int, default=100, help="Wrap width for each column")
    args = p.parse_args()

    orig = read_responses(args.original, args.field, args.n)
    para = read_responses(args.paraphrased, args.field, args.n)
    if len(orig) != len(para):
        print(f"Warning: length mismatch original={len(orig)} paraphrased={len(para)}")

    for i, (o, pr) in enumerate(zip(orig, para)):
        sep = "=" * 72
        print(f"\n{sep}\nExample {i}\n{sep}")
        ow = textwrap.fill(o or "(empty)", width=args.width) if o else "(empty)"
        pw = textwrap.fill(pr or "(empty)", width=args.width) if pr else "(empty)"
        print("--- original ---\n" + ow + "\n--- paraphrased ---\n" + pw)


if __name__ == "__main__":
    main()
