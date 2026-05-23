#!/bin/bash
# AUC / TPR@1% FPR for kgw, xsir, xkgw on translate-then-paraphrase attack (Gemma 4).
#
# Prerequisite: run_detect_post_paraphrase.sh
# Human z-scores: KGW on paraphrased human under kgw_seed*/ (same convention as evaluate_detection_translate.sh).

set -e
set -u

SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" &> /dev/null && pwd )"
WORK_DIR="$( cd "$SCRIPT_DIR/../.." && pwd )"

export GEMMA4_PIPELINE=1
source "$WORK_DIR/evaluation/common/config.sh"
source "$WORK_DIR/evaluation/common/languages.sh"
source "$WORK_DIR/evaluation/common/utils.sh"

CATEGORY="new_supported"
TARGET_LANGS=("${ATTACKER_DEFENDER_LANGS[@]}")

for i in "${!MODEL_NAMES[@]}"; do
    MODEL_ABBR="${MODEL_ABBRS[$i]}"
    for SEED in "${SEEDS[@]}"; do
        KGW_DIR="$GEN_DIR/$MODEL_ABBR/$CATEGORY/kgw_seed${SEED}"
        for WATERMARK_METHOD in "${WATERMARK_METHODS[@]}"; do
            WM_DIR="$GEN_DIR/$MODEL_ABBR/$CATEGORY/${WATERMARK_METHOD}_seed${SEED}"
            for TGT_LANG in "${TARGET_LANGS[@]}"; do
                HM_Z="$KGW_DIR/mc4.en-${TGT_LANG}.hum.post_paraphrase.z_score.jsonl"
                WM_Z="$WM_DIR/mc4.en-${TGT_LANG}.mod.post_paraphrase.z_score.jsonl"
                if [ ! -f "$HM_Z" ] || [ ! -f "$WM_Z" ]; then
                    continue
                fi
                echo "----------------------------------------"
                echo "$MODEL_ABBR $WATERMARK_METHOD seed=$SEED post-paraphrase attack ($TGT_LANG)"
                evaluate_detection "$HM_Z" "$WM_Z"
            done
        done
    done
done
