#!/usr/bin/env bash
# Start HindSight, connecting to LM Studio's model.
#
# Override defaults via environment variables:
#   HINDSIGHT_LM_BASE_URL  — LM Studio API URL (default: http://192.168.1.82:1234)
#   HINDSIGHT_LM_MODEL     — Model name (default: qwen/qwen3.6-35b-a3b)

set -euo pipefail

# Defaults — override by exporting before running this script
: "${HINDSIGHT_LM_BASE_URL:=http://localhost:1234/v1}"
: "${HINDSIGHT_LM_MODEL:=google/gemma-4-e4b}"

docker run -d --pull always --name hindsight --restart unless-stopped \
  -p 8888:8888 -p 9999:9999 \
  -e HINDSIGHT_API_WORKER_ID=hindsight \
  -e HINDSIGHT_API_LLM_PROVIDER=lmstudio \
  -e HINDSIGHT_API_LLM_BASE_URL="$HINDSIGHT_LM_BASE_URL" \
  -e HINDSIGHT_API_LLM_MODEL="$HINDSIGHT_LM_MODEL" \
  -v "$HOME/.hindsight-docker:/home/hindsight/.pg0" \
  ghcr.io/vectorize-io/hindsight:latest
