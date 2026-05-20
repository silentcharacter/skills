#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

LIMIT=10
while [[ $# -gt 0 ]]; do
    case "$1" in
        --limit) LIMIT="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

response=$(ccv2_request GET "/builds?count=${LIMIT}")
echo "$response" | jq -r '
    ["BUILD CODE", "STATUS", "BRANCH", "NAME", "DEPLOYED", "CREATED"],
    ["----------", "------", "------", "----", "-------", "-------"],
    (.value // [] | sort_by(.buildStartTimestamp) | reverse | .[] |
    [.code, .status, .branch, (.name // "—"), (if .deployed then "yes" else "no" end), (.buildStartTimestamp // "—")])
    | @tsv
' 2>/dev/null || echo "$response"
