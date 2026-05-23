#!/bin/bash
# Small STEAM wall-clock probe for reviewer latency tables (Google Translate, BO budget 20).
# Writes ONLY under results/steam_latency_probe/ — does not touch evaluation/gen shard outputs.
#
# Does not stop or modify run_pipeline_language_shard.sh; if both use the same GPU you may
# want to wait or set CUDA_VISIBLE_DEVICES for this probe.
#
# Usage:
#   bash evaluation/scripts/run_steam_latency_probe.sh [tgt_lang] [num_texts]
# Gemma 4 stack:
#   source .venv-gemma4/bin/activate && GEMMA4_PIPELINE=1 bash evaluation/scripts/run_steam_latency_probe.sh de 20
# Paper stack:
#   source .venv/bin/activate && bash evaluation/scripts/run_steam_latency_probe.sh de 20
#
# Optional cold-cache (skip in-process translation dict only):
#   STEAM_DISABLE_TRANSLATION_CACHE=1 bash evaluation/scripts/run_steam_latency_probe.sh de 20

set -euo pipefail

TGT_LANG="${1:-de}"
NUM_TEXTS="${2:-20}"
TRANSLATOR="${3:-google}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" &>/dev/null && pwd)"
WORK_DIR="$SCRIPT_DIR/../.."

# shellcheck disable=SC1091
source "$WORK_DIR/evaluation/common/config.sh"
# shellcheck disable=SC1091
source "$WORK_DIR/evaluation/common/utils.sh"

validate_translator "$TRANSLATOR"

CATEGORY="${STEAM_LATENCY_CATEGORY:-new_supported}"
WMETHOD="${STEAM_LATENCY_WM:-kgw}"
SEED_USE="${STEAM_LATENCY_SEED:-0}"

MODEL_NAME="${MODEL_NAMES[0]}"
MODEL_ABBR="${MODEL_ABBRS[0]}"

WATERMARK_DIR="$GEN_DIR/$MODEL_ABBR/$CATEGORY/${WMETHOD}_seed${SEED_USE}"
MOD_FILE="$WATERMARK_DIR/mc4.en-${TGT_LANG}.mod.jsonl"
HUM_FILE="$WATERMARK_DIR/mc4.en-${TGT_LANG}.hum.jsonl"
GAMMA_LANG_FILE="$DATA_DIR/gamma_lang/$MODEL_ABBR/${WMETHOD}_seed${SEED_USE}/gamma_lang.json"

if [ ! -f "$MOD_FILE" ] || [ ! -f "$HUM_FILE" ]; then
    echo "❌ Missing inputs: $MOD_FILE and/or $HUM_FILE"
    exit 1
fi
if [ ! -f "$GAMMA_LANG_FILE" ]; then
    echo "❌ Missing gamma_lang: $GAMMA_LANG_FILE"
    exit 1
fi

OUT_ROOT="$WORK_DIR/results/steam_latency_probe"
STAMP="$(date +%Y%m%d_%H%M%S)"
RUN_DIR="$OUT_ROOT/run_${STAMP}_${MODEL_ABBR}_${TGT_LANG}_n${NUM_TEXTS}"
mkdir -p "$RUN_DIR"

PREFIX="latency_${TGT_LANG}_${STAMP}"
LAT_JSONL="$RUN_DIR/${PREFIX}_timings.jsonl"

echo "📊 STEAM latency probe"
echo "   model=$MODEL_ABBR tgt_lang=$TGT_LANG num_texts=$NUM_TEXTS max_evaluations=20 translator=$TRANSLATOR"
echo "   outputs -> $RUN_DIR"
echo "   (Shard runs use evaluation/gen/...; this run does not write there.)"

python3 "$WORK_DIR/steam/detector.py" \
    --base_model "$MODEL_NAME" \
    --detect_file "$MOD_FILE" \
    --human_file "$HUM_FILE" \
    --output_dir "$RUN_DIR" \
    --tgt_lang "$TGT_LANG" \
    --gamma_lang_file "$GAMMA_LANG_FILE" \
    --translator "$TRANSLATOR" \
    --seed "$SEED_USE" \
    --num_texts "$NUM_TEXTS" \
    --max_evaluations 20 \
    --n_initial 3 \
    --output_prefix "$PREFIX" \
    --latency_jsonl "$LAT_JSONL" \
    --watermark_method "$WMETHOD"

echo ""
echo "✅ Raw timings: $LAT_JSONL"
echo "--- summary ---"
python3 "$WORK_DIR/evaluation/scripts/summarize_steam_latency_jsonl.py" "$LAT_JSONL"
