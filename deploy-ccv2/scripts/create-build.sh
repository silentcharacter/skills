#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

BRANCH=""
BUILD_NAME=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --branch) BRANCH="$2"; shift 2 ;;
        --name)   BUILD_NAME="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if [[ -z "$BRANCH" ]]; then
    echo "ERROR: --branch is required" >&2
    echo "Usage: create-build.sh --branch <branch-name> [--name <build-name>]" >&2
    exit 1
fi

if [[ -z "$BUILD_NAME" ]]; then
    TIMESTAMP=$(date '+%Y%m%d-%H%M%S')
    SAFE_BRANCH=$(echo "$BRANCH" | sed 's/[^a-zA-Z0-9_-]/-/g' | head -c 40)
    BUILD_NAME="${SAFE_BRANCH}-${TIMESTAMP}"
fi

payload=$(jq -n --arg branch "$BRANCH" --arg name "$BUILD_NAME" \
    '{ branch: $branch, name: $name }')

echo "Creating build from branch '$BRANCH' with name '$BUILD_NAME'..."
response=$(ccv2_request POST "/builds" "$payload")

if ! echo "$response" | jq empty 2>/dev/null; then
    echo "ERROR: API returned non-JSON response:" >&2
    echo "$response" >&2
    exit 1
fi

BUILD_CODE=$(echo "$response" | jq -r '.code // empty')

if [[ -n "$BUILD_CODE" ]]; then
    echo "Build created successfully!"
    echo "  Code:   $BUILD_CODE"
    echo "  Name:   $BUILD_NAME"
    echo "  Branch: $BRANCH"
    echo "  Status: $(echo "$response" | jq -r '.status // "UNKNOWN"')"
    echo ""
    echo "Track progress with: bash scripts/get-build.sh --code $BUILD_CODE"
else
    echo "Build creation response:"
    echo "$response" | jq . 2>/dev/null || echo "$response"
fi
