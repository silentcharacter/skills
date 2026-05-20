#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

ENVIRONMENT=""
LIMIT=10

while [[ $# -gt 0 ]]; do
    case "$1" in
        --environment) ENVIRONMENT="$2"; shift 2 ;;
        --limit)       LIMIT="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

QUERY="?count=${LIMIT}"
[[ -n "$ENVIRONMENT" ]] && QUERY="${QUERY}&environmentCode=${ENVIRONMENT}"

response=$(ccv2_request GET "/deployments${QUERY}")
echo "$response" | jq -r '
    .value // [] | sort_by(.createdTimestamp) | reverse |
    .[] |
    "Deploy: \(.code)  Env: \(.environmentCode)  Build: \(.buildCode)  Status: \(.status)  DB: \(.databaseUpdateMode)  Created: \(.createdTimestamp)"
' 2>/dev/null || echo "$response"
