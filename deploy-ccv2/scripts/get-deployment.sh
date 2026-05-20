#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

DEPLOY_CODE=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --code) DEPLOY_CODE="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if [[ -z "$DEPLOY_CODE" ]]; then
    echo "ERROR: --code is required" >&2; exit 1
fi

response=$(ccv2_request GET "/deployments/${DEPLOY_CODE}")
echo "$response" | jq '{
    code, buildCode, environmentCode, status,
    databaseUpdateMode, strategy,
    createdBy, createdTimestamp, deployedTimestamp, scheduledTimestamp
}' 2>/dev/null || echo "$response"
