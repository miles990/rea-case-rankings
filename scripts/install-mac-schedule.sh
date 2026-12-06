#!/usr/bin/env bash
# Registers the daily local run with launchd on a Mac: 08:18 and 12:30 local time
# (Taipei), the same times as the Windows task. Run once from this repo:
#   bash scripts/install-mac-schedule.sh            install or update
#   bash scripts/install-mac-schedule.sh --remove   take it away
# A run missed while the Mac slept starts when it wakes. Logs, one file a day:
#   ~/Library/Logs/rea-case-rankings/daily-YYYY-MM-DD.log
# Only one machine should run the schedule: unregister the Windows task first.
set -euo pipefail
label="com.rea-case-rankings.daily"
plist="$HOME/Library/LaunchAgents/$label.plist"
repo="$(cd "$(dirname "$0")/.." && pwd)"
logs="$HOME/Library/Logs/rea-case-rankings"

launchctl bootout "gui/$(id -u)/$label" 2>/dev/null || true
if [ "${1:-}" = "--remove" ]; then rm -f "$plist"; echo "removed $label"; exit 0; fi

mkdir -p "$logs" "$(dirname "$plist")"
cat > "$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/bash</string>
    <string>-c</string>
    <string>cd '$repo' &amp;&amp; ./scripts/local-daily.sh &gt;&gt; '$logs'/daily-\$(date +%F).log 2&gt;&amp;1</string>
  </array>
  <key>StartCalendarInterval</key>
  <array>
    <dict><key>Hour</key><integer>8</integer><key>Minute</key><integer>18</integer></dict>
    <dict><key>Hour</key><integer>12</integer><key>Minute</key><integer>30</integer></dict>
  </array>
  <key>ProcessType</key><string>Background</string>
</dict>
</plist>
EOF
plutil -lint "$plist" >/dev/null
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "installed $label: 08:18 and 12:30 daily, logs in $logs"
echo "run now: launchctl kickstart gui/$(id -u)/$label"
