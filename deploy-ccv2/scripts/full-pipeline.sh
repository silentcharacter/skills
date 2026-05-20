#!/usr/bin/env bash
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/common.sh"

BRANCH=""
ENVIRONMENT=""
DB_MODE="UPDATE"
STRATEGY="ROLLING_UPDATE"
BUILD_NAME=""
BUILD_TIMEOUT=3600

while [[ $# -gt 0 ]]; do
    case "$1" in
        --branch)      BRANCH="$2"; shift 2 ;;
        --environment) ENVIRONMENT="$2"; shift 2 ;;
        --mode)        DB_MODE="$2"; shift 2 ;;
        --strategy)    STRATEGY="$2"; shift 2 ;;
        --name)        BUILD_NAME="$2"; shift 2 ;;
        --timeout)     BUILD_TIMEOUT="$2"; shift 2 ;;
        *) echo "Unknown option: $1"; exit 1 ;;
    esac
done

if [[ -z "$BRANCH" || -z "$ENVIRONMENT" ]]; then
    echo "ERROR: --branch and --environment are required" >&2
    exit 1
fi

echo "=========================================="
echo " CCv2 Full Pipeline (foreground)"
echo "=========================================="
echo " Branch:      $BRANCH"
echo " Environment: $ENVIRONMENT"
echo " DB Mode:     $DB_MODE"
echo " Strategy:    $STRATEGY"
echo "=========================================="
echo ""

echo "[1/3] Creating build..."
CREATE_ARGS="--branch $BRANCH"
[[ -n "$BUILD_NAME" ]] && CREATE_ARGS="$CREATE_ARGS --name $BUILD_NAME"
build_output=$(bash "$SCRIPT_DIR/create-build.sh" $CREATE_ARGS)
echo "$build_output"
BUILD_CODE=$(echo "$build_output" | grep -oP 'Code:\s+\K\S+' || true)

if [[ -z "$BUILD_CODE" ]]; then
    echo "ERROR: Could not extract build code" >&2; exit 1
fi

echo ""
echo "[2/3] Waiting for build $BUILD_CODE..."
if ! bash "$SCRIPT_DIR/wait-for-build.sh" --code "$BUILD_CODE" --timeout "$BUILD_TIMEOUT"; then
    echo "ERROR: Build failed or timed out. Aborting." >&2; exit 1
fi

echo ""
echo "[3/3] Deploying to $ENVIRONMENT..."
bash "$SCRIPT_DIR/deploy.sh" --code "$BUILD_CODE" --environment "$ENVIRONMENT" --mode "$DB_MODE" --strategy "$STRATEGY"

echo ""
echo "=========================================="
echo " Pipeline complete!"
echo "=========================================="
