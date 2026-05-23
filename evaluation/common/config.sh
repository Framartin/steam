#!/bin/bash
# Shared configuration for all evaluation scripts

# Model names and abbreviations
MODEL_NAMES=(
    "meta-llama/Llama-3.2-1B"
    "CohereForAI/aya-23-8B"
    "LLaMAX/LLaMAX3-8B"
)

MODEL_ABBRS=(
    "llama-3.2-1B"
    "aya-23-8B"
    "llamax3-8B"
)

# Watermark methods and seeds
WATERMARK_METHODS=("kgw" "xsir" "xkgw")
SEEDS=(0 42 123)

# Translators (used as attackers and defenders)
TRANSLATORS=("google" "deepseek" "gpt4o")


DATA_DIR="$WORK_DIR/data"
GEN_DIR="$WORK_DIR/evaluation/gen"
ATTACK_DIR="$WORK_DIR/attack"
MAPPING_DIR="$DATA_DIR/mapping"

# Model configuration
BATCH_SIZE=32
TRANSFORM_MODEL="$DATA_DIR/model/transform_model_x-sbert.pth"
EMBEDDING_MODEL="paraphrase-multilingual-mpnet-base-v2"

# Validate model configuration
if [ ${#MODEL_NAMES[@]} -ne ${#MODEL_ABBRS[@]} ]; then
    echo "❌ MODEL_NAMES and MODEL_ABBRS length mismatch."
    exit 1
fi

# When GEMMA4_PIPELINE=1 (see evaluation/scripts/run_basic_pipeline_gemma4.sh), override paper models / batch / dtype for Gemma 4.
_CONFIG_COMMON_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [ "${GEMMA4_PIPELINE:-}" = 1 ] && [ -f "$_CONFIG_COMMON_DIR/config_gemma4.sh" ]; then
    # shellcheck disable=SC1091
    source "$_CONFIG_COMMON_DIR/config_gemma4.sh"
fi