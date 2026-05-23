"""
In-language LLM paraphrase for jsonl attack corpora (OpenRouter API).

Each line must be JSON with a \"response\" field containing text already in
`--lang` (e.g. after en→tgt translation). Overwrites nothing until a line is
successfully paraphrased; supports resume via partial output file.

Requires: OPENROUTER_API_KEY
Optional: OPENROUTER_PARAPHRASE_MODEL (default: openai/gpt-5.4-nano)
"""

import os
import json
import argparse
from tqdm import tqdm
from openai import OpenAI
from langcodes import Language


def read_jsonl(file_path):
    with open(file_path, "r", encoding="utf-8") as f:
        return [json.loads(line) for line in f]


def main(args):
    api_key = os.getenv("OPENROUTER_API_KEY")
    if not api_key:
        raise SystemExit("Set OPENROUTER_API_KEY for OpenRouter paraphrasing.")

    model = args.model or os.getenv(
        "OPENROUTER_PARAPHRASE_MODEL", "openai/gpt-5.4-nano"
    )

    client = OpenAI(
        base_url="https://openrouter.ai/api/v1",
        api_key=api_key,
        default_headers={
            "HTTP-Referer": "https://github.com/",
            "X-Title": "STEAM translate-then-paraphrase",
        },
    )

    lang_name = Language.make(language=args.lang).display_name()

    def paraphrase(text: str) -> str | None:
        if not (text or "").strip():
            return text
        user = (
            f"The following text is written in {lang_name}. "
            "Paraphrase it in the same language, preserving meaning and tone. "
            "Output only the paraphrased text, with no preamble or quotes.\n\n"
            f"{text}"
        )
        try:
            r = client.chat.completions.create(
                model=model,
                messages=[
                    {
                        "role": "system",
                        "content": "You rewrite text faithfully in the same language.",
                    },
                    {"role": "user", "content": user},
                ],
                temperature=args.temperature,
                max_tokens=2048,
            )
            out = (r.choices[0].message.content or "").strip()
            return out or None
        except Exception as e:
            print(f"⚠️ OpenRouter paraphrase failed: {e}")
            return None

    input_data = read_jsonl(args.input_file)
    done = 0
    if os.path.exists(args.output_file):
        done = len(read_jsonl(args.output_file))

    total = len(input_data)
    print(
        f"Paraphrase ({lang_name}, model={model}): {total} lines, "
        f"{done} already done → {args.output_file}"
    )
    if total == done:
        print("✅ Already complete.")
        return

    os.makedirs(os.path.dirname(args.output_file) or ".", exist_ok=True)

    with open(args.output_file, "a", encoding="utf-8") as out_f:
        for idx in tqdm(range(done, total), desc="Paraphrasing", unit="line"):
            row = dict(input_data[idx])
            part = args.text_field
            if part not in row:
                raise KeyError(f"Missing field {part!r} in input line {idx}")
            new_text = paraphrase(row[part])
            if new_text is None:
                raise SystemExit(f"Aborted at line {idx} after API failure.")
            row[part] = new_text
            out_f.write(json.dumps(row, ensure_ascii=False) + "\n")
            out_f.flush()

    print(f"✅ Wrote {args.output_file}")


if __name__ == "__main__":
    p = argparse.ArgumentParser()
    p.add_argument("--input_file", type=str, required=True)
    p.add_argument("--output_file", type=str, required=True)
    p.add_argument(
        "--lang",
        type=str,
        required=True,
        help="ISO language code of the text (same as STEAM tgt_lang, e.g. de, hi, iw).",
    )
    p.add_argument("--text_field", type=str, default="response")
    p.add_argument(
        "--model",
        type=str,
        default=None,
        help="OpenRouter model id (overrides OPENROUTER_PARAPHRASE_MODEL).",
    )
    p.add_argument("--temperature", type=float, default=0.3)
    args = p.parse_args()
    main(args)
