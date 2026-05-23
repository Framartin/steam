#!/usr/bin/env bash
# Full "basic" 17-language pipeline (category new_supported) for google/gemma-4-E4B.
#
# Prerequisites:
#   1. uv venv .venv-gemma4 --python 3.10 && uv pip sync requirements-gemma4.lock -p .venv-gemma4/bin/python
#   2. source .venv-gemma4/bin/activate
#   3. data/dataset, dictionaries, data/model/transform_model_x-sbert.pth per README
#   4. API keys if using non-Google translators (see evaluation/common/config.sh)
#
# Usage (from repo root, with .venv-gemma4 activated):
#   bash evaluation/scripts/run_basic_pipeline_gemma4.sh
#
set -euo pipefail

export GEMMA4_PIPELINE=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$SCRIPT_DIR/../.."
cd "$WORK_DIR"

# config.sh pulls in config_gemma4.sh when GEMMA4_PIPELINE=1
source "$WORK_DIR/evaluation/common/config.sh"

echo "Using models: ${MODEL_NAMES[*]}"
echo "Model abbrev: ${MODEL_ABBRS[*]}"
echo ""

bash "$WORK_DIR/evaluation/scripts/generate_mapping.sh" new_supported
bash "$WORK_DIR/evaluation/scripts/generate_watermark_translate.sh" new_supported
bash "$WORK_DIR/evaluation/scripts/generate_human_translate.sh" new_supported
bash "$WORK_DIR/evaluation/scripts/evaluate_detection_translate.sh" new_supported

bash "$WORK_DIR/evaluation/scripts/compute_gamma_lang.sh"
bash "$WORK_DIR/evaluation/scripts/run_steam.sh" new_supported
bash "$WORK_DIR/evaluation/scripts/evaluate_detection_steam.sh" new_supported

echo "Done. Outputs under evaluation/gen/${MODEL_ABBRS[0]}/new_supported/ and data/gamma_lang/${MODEL_ABBRS[0]}/"
