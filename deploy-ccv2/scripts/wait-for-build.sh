#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

BUILD_CODE=""
TIMEOUT=3600
INTERVAL=30

while [[ $# -gt 0 ]]; do
    case "$1" in
        --code)     BUILD_CODE="$2"; shift 2 ;;
        --timeout)  TIMEOUT="$2"; shift 2 ;;
        --interval) INTERVAL="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if [[ -z "$BUILD_CODE" ]]; then
    echo "ERROR: --code is required" >&2; exit 1
fi

echo "Waiting for build $BUILD_CODE (timeout: ${TIMEOUT}s, poll: ${INTERVAL}s)..."

ELAPSED=0
while [[ $ELAPSED -lt $TIMEOUT ]]; do
    response=$(ccv2_request GET "/builds/${BUILD_CODE}")
    STATUS=$(echo "$response" | jq -r '.status // "UNKNOWN"')

    case "$STATUS" in
        SUCCESS)
            echo ""
            echo "Build $BUILD_CODE completed successfully!"
            echo "  Version: $(echo "$response" | jq -r '.buildVersion // "N/A"')"
            echo "  Duration: ${ELAPSED}s"
            exit 0
            ;;
        FAIL|DELETED)
            echo ""
            echo "Build $BUILD_CODE FAILED with status: $STATUS"
            echo "$response" | jq '.properties // []' 2>/dev/null
            exit 1
            ;;
        *)
            printf "\r  Status: %-12s Elapsed: %ds" "$STATUS" "$ELAPSED"
            sleep "$INTERVAL"
            ELAPSED=$((ELAPSED + INTERVAL))
            ;;
    esac
done

echo ""
echo "TIMEOUT: Build $BUILD_CODE did not complete within ${TIMEOUT}s"
exit 2
