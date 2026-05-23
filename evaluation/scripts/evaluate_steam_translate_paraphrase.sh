#!/bin/bash
# Print AUC and TPR@1% FPR for STEAM outputs from run_steam_translate_paraphrase.sh
# (Gemma 4; sets GEMMA4_PIPELINE=1 when sourcing config.)
#
# Usage: ./evaluate_steam_translate_paraphrase.sh [translator]
#   translator must match run script (default: google)

set -e
set -u

TRANSLATOR="${1:-google}"

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
WORK_DIR="$( cd "$SCRIPT_DIR/../.." && pwd )"

export GEMMA4_PIPELINE=1
source "$WORK_DIR/evaluation/common/config.sh"
source "$WORK_DIR/evaluation/common/languages.sh"
source "$WORK_DIR/evaluation/common/utils.sh"

TARGET_LANGS=("${ATTACKER_DEFENDER_LANGS[@]}")

for MODEL_ABBR in "${MODEL_ABBRS[@]}"; do
    for SEED in "${SEEDS[@]}"; do
        WATERMARK_DIR="$GEN_DIR/$MODEL_ABBR/new_supported/kgw_seed${SEED}"
        for TGT_LANG in "${TARGET_LANGS[@]}"; do
            PREFIX="${TGT_LANG}.post_paraphrase.${TRANSLATOR}"
            WM_FILE="$WATERMARK_DIR/mc4.${PREFIX}.bo.z_score.jsonl"
            HM_FILE="$WATERMARK_DIR/mc4.${PREFIX}.bo.hum.z_score.jsonl"
            if [ ! -f "$WM_FILE" ] || [ ! -f "$HM_FILE" ]; then
                continue
            fi
            echo "----------------------------------------"
            echo "$MODEL_ABBR kgw seed=$SEED $TGT_LANG defender=$TRANSLATOR (post-paraphrase attack)"
            evaluate_detection "$HM_FILE" "$WM_FILE"
        done
    done
done
