#!/bin/bash
# Override paper defaults for Gemma 4 (google/gemma-4-E4B). Sourced from config.sh when
#   export GEMMA4_PIPELINE=1
# is set (e.g. by evaluation/scripts/run_basic_pipeline_gemma4.sh) before any script that
# sources config.sh. For a one-off command: GEMMA4_PIPELINE=1 bash evaluation/scripts/... 
#
# Run Python from the Gemma stack: source .venv-gemma4/bin/activate

MODEL_NAMES=(
    "google/gemma-4-E4B"
)

MODEL_ABBRS=(
    "gemma-4-E4B"
)

# Paper scripts iterate SEEDS=(0 42 123). For Gemma-only runs that match a single checkpoint,
# keep one seed unless you export SEEDS=(0 42 123) before sourcing config.
SEEDS=(0)

# Watermarks to run in evaluation/scripts/*.sh loops.
# KGW needs no mapping step. Use ("xsir" "xkgw") or ("xsir" "xkgw" "kgw") if you want semantic methods too.
#WATERMARK_METHODS=("kgw")

# ~8B-class generation: reduce batch size if you hit CUDA OOM (try 4 or 2).
BATCH_SIZE=8

# Recommended dtype for Gemma 4 on recent NVIDIA GPUs; utils.sh uses STEAM_DTYPE_FLAGS in run_generation.
export STEAM_DTYPE_FLAGS="--bf16"
