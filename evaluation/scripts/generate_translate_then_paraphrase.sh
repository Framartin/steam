#!/bin/bash
# Translate-then-paraphrase attack corpus (reviewer combined attack).
#
# Prerequisite: Gemma 4 pipeline produced Google-translated jsonl under
#   evaluation/gen/gemma-4-E4B/new_supported/{kgw,xsir,xkgw}_seed<seed>/
#   (e.g. GEMMA4_PIPELINE=1 bash evaluation/scripts/run_basic_pipeline_gemma4.sh).
#
# Reads mc4.en-<tgt>.mod.jsonl per watermark method and writes
#   mc4.en-<tgt>.mod.post_paraphrase.jsonl
# Human text is paraphrased once under kgw_seed*/ then copied to xsir/xkgw dirs
# (same human baseline; avoids divergent LLM rewrites).
#
# Env: OPENROUTER_API_KEY (required)
#      OPENROUTER_PARAPHRASE_MODEL (optional; default in Python script)
#
# These scripts set GEMMA4_PIPELINE=1 (google/gemma-4-E4B, single seed; see config_gemma4.sh).
# Target languages: de, hi, iw (ATTACKER_DEFENDER_LANGS).

set -e
set -u

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
WORK_DIR="$( cd "$SCRIPT_DIR/../.." && pwd )"

export GEMMA4_PIPELINE=1
source "$WORK_DIR/evaluation/common/config.sh"
source "$WORK_DIR/evaluation/common/languages.sh"

TARGET_LANGS=("${ATTACKER_DEFENDER_LANGS[@]}")

for i in "${!MODEL_NAMES[@]}"; do
    MODEL_ABBR="${MODEL_ABBRS[$i]}"
    for SEED in "${SEEDS[@]}"; do
        KGW_DIR="$GEN_DIR/$MODEL_ABBR/new_supported/kgw_seed${SEED}"

        for WATERMARK_METHOD in "${WATERMARK_METHODS[@]}"; do
            OUT_DIR="$GEN_DIR/$MODEL_ABBR/new_supported/${WATERMARK_METHOD}_seed${SEED}"

            for TGT_LANG in "${TARGET_LANGS[@]}"; do
                MOD_IN="$OUT_DIR/mc4.en-${TGT_LANG}.mod.jsonl"
                MOD_OUT="$OUT_DIR/mc4.en-${TGT_LANG}.mod.post_paraphrase.jsonl"
                if [ ! -f "$MOD_IN" ]; then
                    echo "⚠️ Missing $MOD_IN — skip $WATERMARK_METHOD mod $TGT_LANG"
                    continue
                fi
                if [ -f "$MOD_OUT" ] && [ "$(wc -l < "$MOD_OUT")" -eq "$(wc -l < "$MOD_IN")" ]; then
                    echo "✅ Already complete: $MOD_OUT"
                else
                    echo "📝 Paraphrase mod $WATERMARK_METHOD $TGT_LANG (seed=$SEED)"
                    python3 "$WORK_DIR/attack/openrouter_paraphrase.py" \
                        --input_file "$MOD_IN" \
                        --output_file "$MOD_OUT" \
                        --lang "$TGT_LANG"
                fi
            done
        done

        for TGT_LANG in "${TARGET_LANGS[@]}"; do
            HUM_IN="$KGW_DIR/mc4.en-${TGT_LANG}.hum.jsonl"
            HUM_CANON="$KGW_DIR/mc4.en-${TGT_LANG}.hum.post_paraphrase.jsonl"
            if [ ! -f "$HUM_IN" ]; then
                echo "⚠️ Missing $HUM_IN — skip hum $TGT_LANG"
                continue
            fi
            if [ -f "$HUM_CANON" ] && [ "$(wc -l < "$HUM_CANON")" -eq "$(wc -l < "$HUM_IN")" ]; then
                echo "✅ Already complete: $HUM_CANON"
            else
                echo "📝 Paraphrase hum (canonical) $TGT_LANG (seed=$SEED)"
                python3 "$WORK_DIR/attack/openrouter_paraphrase.py" \
                    --input_file "$HUM_IN" \
                    --output_file "$HUM_CANON" \
                    --lang "$TGT_LANG"
            fi
            for WATERMARK_METHOD in "${WATERMARK_METHODS[@]}"; do
                [ "$WATERMARK_METHOD" = "kgw" ] && continue
                OTHER_DIR="$GEN_DIR/$MODEL_ABBR/new_supported/${WATERMARK_METHOD}_seed${SEED}"
                HUM_DST="$OTHER_DIR/mc4.en-${TGT_LANG}.hum.post_paraphrase.jsonl"
                mkdir -p "$OTHER_DIR"
                if [ ! -f "$HUM_DST" ] || ! cmp -s "$HUM_CANON" "$HUM_DST"; then
                    cp -f "$HUM_CANON" "$HUM_DST"
                    echo "📋 Synced human post-paraphrase → $HUM_DST"
                fi
            done
        done
    done
done
