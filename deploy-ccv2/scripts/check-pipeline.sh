#!/usr/bin/env bash
# check-pipeline.sh — Check status of background pipeline
LOG_DIR="${HOME}/.ccv2-logs"
PID_FILE="${LOG_DIR}/pipeline-latest.pid"
LOG_PATH_FILE="${LOG_DIR}/pipeline-latest.log-path"

if [[ "${1:-}" == "--log" && -n "${2:-}" ]]; then
    [[ -f "$2" ]] && cat "$2" || echo "Log file not found: $2"
    exit 0
fi

if [[ ! -f "$PID_FILE" ]]; then
    echo "No background pipeline found."
    echo ""
    echo "Available logs:"
    ls -lt "$LOG_DIR"/pipeline-*.log 2>/dev/null | head -10 || echo "  (none)"
    exit 0
fi

PID=$(cat "$PID_FILE")
LOG_FILE=$(cat "$LOG_PATH_FILE" 2>/dev/null || echo "unknown")

echo "Latest background pipeline:"
echo "  PID:  $PID"
echo "  Log:  $LOG_FILE"
echo ""

if kill -0 "$PID" 2>/dev/null; then
    echo "  Status: RUNNING"
    echo ""
    echo "Last 10 lines:"
    tail -10 "$LOG_FILE" 2>/dev/null
    echo ""
    echo "Follow live: tail -f $LOG_FILE"
else
    echo "  Status: FINISHED"
    echo ""
    if grep -q "PIPELINE COMPLETE" "$LOG_FILE" 2>/dev/null; then
        echo "  Result: SUCCESS"
        echo ""
        grep -A 10 "PIPELINE COMPLETE" "$LOG_FILE"
    elif grep -q "FAILED\|TIMEOUT" "$LOG_FILE" 2>/dev/null; then
        echo "  Result: FAILED"
        echo ""
        grep "FAILED\|TIMEOUT\|ERROR" "$LOG_FILE"
    else
        echo "  Result: UNKNOWN"
        echo ""
        tail -10 "$LOG_FILE" 2>/dev/null
    fi
fi

echo ""
echo "All pipeline logs:"
ls -lt "$LOG_DIR"/pipeline-*.log 2>/dev/null | head -5 || echo "  (none)"
