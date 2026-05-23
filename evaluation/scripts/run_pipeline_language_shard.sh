#!/bin/bash
# Sharded STEAM only — same behavior as run_steam.sh, but only for a slice of target languages.
# Use when the full run_steam.sh loop is too slow; run shards 1–4 in parallel.
#
# Usage:
#   ./run_pipeline_language_shard.sh <category> <shard_id> [translator]
#
#   category    new_supported | original_supported | unsupported
#   shard_id    1–4 (contiguous language slices)
#   translator  google (default), deepseek, gpt4o
#
# Example (Gemma4):
#   source .venv-gemma4/bin/activate && export GEMMA4_PIPELINE=1
#   for s in 1 2 3 4; do
#     bash evaluation/scripts/run_pipeline_language_shard.sh new_supported "$s" &
#   done
#   wait

set -e
set -u

NUM_SHARDS=4

usage() {
    echo "Usage: $0 <category> <shard_id_1_to_${NUM_SHARDS}> [translator]"
    echo "  category: new_supported, original_supported, unsupported"
    echo "  translator (optional): google | deepseek | gpt4o"
    exit 1
}

if [ $# -lt 2 ]; then
    usage
fi

CATEGORY="$1"
SHARD_ID="$2"
TRANSLATOR="${3:-google}"

if [ $# -gt 3 ]; then
    echo "❌ Too many arguments"
    usage
fi

if ! [[ "$SHARD_ID" =~ ^[0-9]+$ ]] || [ "$SHARD_ID" -lt 1 ] || [ "$SHARD_ID" -gt "$NUM_SHARDS" ]; then
    echo "❌ shard_id must be an integer from 1 to $NUM_SHARDS"
    exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
WORK_DIR="$SCRIPT_DIR/../.."

# shellcheck disable=SC1091
source "$WORK_DIR/evaluation/common/config.sh"
# shellcheck disable=SC1091
source "$WORK_DIR/evaluation/common/languages.sh"
# shellcheck disable=SC1091
source "$WORK_DIR/evaluation/common/utils.sh"

validate_translator "$TRANSLATOR"

case "$CATEGORY" in
    "new_supported")
        TGT_LANGS=("${NEW_SUPPORTED_LANGS[@]}")
        ;;
    "original_supported")
        TGT_LANGS=("${ORIGINAL_SUPPORTED_LANGS[@]}")
        ;;
    "unsupported")
        TGT_LANGS=("${UNSUPPORTED_LANGS[@]}")
        ;;
    *)
        echo "❌ Unknown category: $CATEGORY"
        exit 1
        ;;
esac

n="${#TGT_LANGS[@]}"
start=$(( (SHARD_ID - 1) * n / NUM_SHARDS ))
end=$(( SHARD_ID * n / NUM_SHARDS ))

SHARD_LANGS=()
for ((i = start; i < end; i++)); do
    SHARD_LANGS+=("${TGT_LANGS[i]}")
done

if [ "${#SHARD_LANGS[@]}" -eq 0 ]; then
    echo "⚠️ No languages in shard $SHARD_ID for category $CATEGORY (empty range)."
    exit 0
fi

echo "📂 STEAM shard $SHARD_ID/${NUM_SHARDS} category=$CATEGORY langs=[${SHARD_LANGS[*]}] translator=$TRANSLATOR"

WATERMARK_FLAGS="--watermark_method kgw"

# override the watermark method to kgw
WATERMARK_METHODS=("kgw")


for i in "${!MODEL_NAMES[@]}"; do
    MODEL_NAME="${MODEL_NAMES[$i]}"
    MODEL_ABBR="${MODEL_ABBRS[$i]}"

    for SEED in "${SEEDS[@]}"; do
        for WATERMARK_METHOD in "${WATERMARK_METHODS[@]}"; do
            WATERMARK_DIR="$GEN_DIR/$MODEL_ABBR/$CATEGORY/${WATERMARK_METHOD}_seed${SEED}"

            for TGT_LANG in "${SHARD_LANGS[@]}"; do
                MOD_FILE="$WATERMARK_DIR/mc4.en-${TGT_LANG}.mod.jsonl"
                HUM_FILE="$WATERMARK_DIR/mc4.en-${TGT_LANG}.hum.jsonl"

                if [ ! -f "$MOD_FILE" ] || [ ! -f "$HUM_FILE" ]; then
                    echo "⚠️ Missing files for $TGT_LANG — skipping"
                    continue
                fi

                echo "=== $MODEL_ABBR $WATERMARK_METHOD seed=$SEED $TGT_LANG (defense=$TRANSLATOR) [shard $SHARD_ID] ==="

                run_steam "$MODEL_NAME" "$MODEL_ABBR" "$MOD_FILE" "$HUM_FILE" \
                    "$WATERMARK_DIR" "$TGT_LANG" "$TRANSLATOR" "$SEED" "$WATERMARK_FLAGS"

                echo ""
            done
        done
    done
done
