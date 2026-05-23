#!/bin/bash
# Run STEAM on translate-then-paraphrase attack files (Gemma 4, KGW, de/hi/iw).
#
# Prerequisite: generate_translate_then_paraphrase.sh
#
# Usage: ./run_steam_translate_paraphrase.sh [translator]
#   translator: google (default) | deepseek | gpt4o  (back-translation for STEAM)

set -e
set -u

TRANSLATOR="${1:-google}"

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
WORK_DIR="$( cd "$SCRIPT_DIR/../.." && pwd )"

export GEMMA4_PIPELINE=1
source "$WORK_DIR/evaluation/common/config.sh"
source "$WORK_DIR/evaluation/common/languages.sh"
source "$WORK_DIR/evaluation/common/utils.sh"

validate_translator "$TRANSLATOR"

WATERMARK_METHODS=("kgw")
TARGET_LANGS=("${ATTACKER_DEFENDER_LANGS[@]}")

for i in "${!MODEL_NAMES[@]}"; do
    MODEL_NAME="${MODEL_NAMES[$i]}"
    MODEL_ABBR="${MODEL_ABBRS[$i]}"
    for SEED in "${SEEDS[@]}"; do
        WATERMARK_DIR="$GEN_DIR/$MODEL_ABBR/new_supported/kgw_seed${SEED}"
        WATERMARK_FLAGS="--watermark_method kgw"
        for TGT_LANG in "${TARGET_LANGS[@]}"; do
            MOD_FILE="$WATERMARK_DIR/mc4.en-${TGT_LANG}.mod.post_paraphrase.jsonl"
            HUM_FILE="$WATERMARK_DIR/mc4.en-${TGT_LANG}.hum.post_paraphrase.jsonl"
            if [ ! -f "$MOD_FILE" ] || [ ! -f "$HUM_FILE" ]; then
                echo "⚠️ Missing paraphrase attack files for $TGT_LANG — skip"
                continue
            fi
            PREFIX="${TGT_LANG}.post_paraphrase.${TRANSLATOR}"
            echo "=== STEAM post-paraphrase attack: $TGT_LANG ($MODEL_ABBR seed=$SEED, defender=$TRANSLATOR) ==="
            run_steam "$MODEL_NAME" "$MODEL_ABBR" "$MOD_FILE" "$HUM_FILE" \
                "$WATERMARK_DIR" "$TGT_LANG" "$TRANSLATOR" "$SEED" "$WATERMARK_FLAGS" "$PREFIX"
        done
    done
done
