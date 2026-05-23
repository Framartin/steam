#!/bin/bash
# Run detect.py on translate-then-paraphrase jsonl for kgw / xsir / xkgw (Gemma 4).
#
# Prerequisite: generate_translate_then_paraphrase.sh
# Produces mc4.en-<tgt>.mod.post_paraphrase.z_score.jsonl per method and
# mc4.en-<tgt>.hum.post_paraphrase.z_score.jsonl under kgw_seed<seed>/ only (KGW on human).
#
# Usage: bash evaluation/scripts/run_detect_post_paraphrase.sh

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
    MODEL_NAME="${MODEL_NAMES[$i]}"
    MODEL_ABBR="${MODEL_ABBRS[$i]}"
    for SEED in "${SEEDS[@]}"; do
        KGW_DIR="$GEN_DIR/$MODEL_ABBR/$CATEGORY/kgw_seed${SEED}"

        for TGT_LANG in "${TARGET_LANGS[@]}"; do
            HUM_IN="$KGW_DIR/mc4.en-${TGT_LANG}.hum.post_paraphrase.jsonl"
            HUM_Z="$KGW_DIR/mc4.en-${TGT_LANG}.hum.post_paraphrase.z_score.jsonl"
            if [ ! -f "$HUM_IN" ]; then
                echo "⚠️ Missing $HUM_IN — skip human detect for $TGT_LANG"
                continue
            fi
            echo "🔎 Human post-paraphrase KGW z-scores: $MODEL_ABBR seed=$SEED $TGT_LANG"
            run_detection "$MODEL_NAME" "$HUM_IN" "$HUM_Z" "--watermark_method kgw" "$SEED"
        done

        for WATERMARK_METHOD in "${WATERMARK_METHODS[@]}"; do
            OUT_DIR="$GEN_DIR/$MODEL_ABBR/$CATEGORY/${WATERMARK_METHOD}_seed${SEED}"
            MAPPING_FILE="$MAPPING_DIR/$WATERMARK_METHOD/$CATEGORY/300_mapping_${MODEL_ABBR}_seed${SEED}.json"
            WATERMARK_FLAGS="$(get_watermark_flags "$WATERMARK_METHOD" "$MAPPING_FILE")"

            for TGT_LANG in "${TARGET_LANGS[@]}"; do
                MOD_IN="$OUT_DIR/mc4.en-${TGT_LANG}.mod.post_paraphrase.jsonl"
                MOD_Z="$OUT_DIR/mc4.en-${TGT_LANG}.mod.post_paraphrase.z_score.jsonl"
                if [ ! -f "$MOD_IN" ]; then
                    echo "⚠️ Missing $MOD_IN — skip $WATERMARK_METHOD $TGT_LANG"
                    continue
                fi
                echo "🔎 WM post-paraphrase: $MODEL_ABBR $WATERMARK_METHOD seed=$SEED $TGT_LANG"
                run_detection "$MODEL_NAME" "$MOD_IN" "$MOD_Z" "$WATERMARK_FLAGS" "$SEED"
            done
        done
    done
done
