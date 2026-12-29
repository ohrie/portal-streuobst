#!/bin/bash

# Cron Job Setup for Streuobstwiesen Data Processing
# This script sets up automated weekly data processing

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROCESS_SCRIPT="$SCRIPT_DIR/process_streuobstwiesen.py"
LAENDER_STATS_SCRIPT="$SCRIPT_DIR/process_laender_stats.py"
VENV_PYTHON="$SCRIPT_DIR/.venv/bin/python"
LOG_FILE="$SCRIPT_DIR/cron.log"

if [ ! -x "$VENV_PYTHON" ]; then
    echo "❌ $VENV_PYTHON not found. Run ./setup.sh or 'uv sync --locked' first."
    exit 1
fi

# Create wrapper script for cron
cat > "$SCRIPT_DIR/run_processing.sh" << EOF
#!/bin/bash

# Set PATH for cron environment
export PATH="/usr/local/bin:/usr/bin:/bin:\$PATH"

# Change to script directory
cd "$SCRIPT_DIR"

# Run processing with logging (uses the uv environment directly)
echo "\$(date): Starting Streuobstwiesen data processing" >> "$LOG_FILE"
"$VENV_PYTHON" "$PROCESS_SCRIPT" >> "$LOG_FILE" 2>&1
EXIT_CODE=\$?

if [ \$EXIT_CODE -eq 0 ]; then
    echo "\$(date): Processing completed successfully" >> "$LOG_FILE"
    echo "\$(date): Starting Bundesland statistics" >> "$LOG_FILE"
    "$VENV_PYTHON" "$LAENDER_STATS_SCRIPT" >> "$LOG_FILE" 2>&1
    LAENDER_EXIT=\$?
    if [ \$LAENDER_EXIT -eq 0 ]; then
        echo "\$(date): Bundesland statistics completed successfully" >> "$LOG_FILE"
    else
        echo "\$(date): Bundesland statistics failed with exit code \$LAENDER_EXIT" >> "$LOG_FILE"
    fi
else
    echo "\$(date): Processing failed with exit code \$EXIT_CODE" >> "$LOG_FILE"
fi

exit \$EXIT_CODE
EOF

# Make wrapper script executable
chmod +x "$SCRIPT_DIR/run_processing.sh"

echo "🕐 Setting up cron job for weekly data processing"

# Create cron job entry
CRON_ENTRY="0 2 * * 0 $SCRIPT_DIR/run_processing.sh"

# Check if cron job already exists
if crontab -l 2>/dev/null | grep -q "$SCRIPT_DIR/run_processing.sh"; then
    echo "⚠️  Cron job already exists"
else
    # Add cron job
    (crontab -l 2>/dev/null; echo "$CRON_ENTRY") | crontab -
    echo "✅ Cron job added successfully"
fi

echo ""
echo "📅 Cron job configuration:"
echo "   Schedule: Every Sunday at 2:00 AM"
echo "   Command: $SCRIPT_DIR/run_processing.sh"
echo "   Log file: $LOG_FILE"
echo ""
echo "To modify the schedule, edit the cron job:"
echo "   crontab -e"
echo ""
echo "To view current cron jobs:"
echo "   crontab -l"
echo ""
echo "To monitor the log:"
echo "   tail -f $LOG_FILE"
