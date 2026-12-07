#!/usr/bin/env bash
# Registers the daily local run with launchd on a Mac: 08:18 and 12:30 local time
# (Taipei), the same times as the Windows task. Run once from this repo:
#   bash scripts/install-mac-schedule.sh            install or update
#   bash scripts/install-mac-schedule.sh --remove   take it away
# launchd fires every hour at :18 and :30 and the command itself checks the
# local clock. launchd keeps the time zone it booted with: this Mac booted
# before it was set to Taipei, so a plain "Hour 8" fired at 00:18 Taipei
# (2026-12-07). date(1) reads the current zone, so the check below is right
# either way. Logs, one file a day:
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
# Runs only between 08:18-08:29 and 12:30-12:41 by the current local clock.
cmd="t=\$((10#\$(date +%H%M))); if (( (t >= 818 && t < 830) || (t >= 1230 && t < 1242) )); then cd '$repo' && ./scripts/local-daily.sh >> '$logs'/daily-\$(date +%F).log 2>&1; fi"
cmd_xml=$(printf '%s' "$cmd" | sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g')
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
    <string>$cmd_xml</string>
  </array>
  <key>StartCalendarInterval</key>
  <array>
    <dict><key>Minute</key><integer>18</integer></dict>
    <dict><key>Minute</key><integer>30</integer></dict>
  </array>
  <key>ProcessType</key><string>Background</string>
</dict>
</plist>
EOF
plutil -lint "$plist" >/dev/null
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "installed $label: 08:18 and 12:30 daily, logs in $logs"
echo "run now: ./scripts/local-daily.sh (a kickstart outside those times does nothing)"
