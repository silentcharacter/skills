#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

BUILD_CODE=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --code) BUILD_CODE="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if [[ -z "$BUILD_CODE" ]]; then
    echo "ERROR: --code is required" >&2; exit 1
fi

response=$(ccv2_request GET "/builds/${BUILD_CODE}")
echo "$response" | jq '{
    code, name, branch, status, buildVersion,
    createdBy, createdTimestamp, buildStartTimestamp, buildEndTimestamp,
    properties: (.properties // [])
}' 2>/dev/null || echo "$response"
