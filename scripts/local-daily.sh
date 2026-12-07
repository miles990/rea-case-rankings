#!/usr/bin/env bash
# Daily run on this machine, where Claude Code and the browser are already
# signed in, so no subscription credential ever has to live in GitHub.
# collect (all sources; X via Grok and Reddit via OpenCLI when installed) → score →
# translate → daily brief → push → ask GitHub Actions to deploy. Runs under Git Bash
# on a Mac (launchd, see scripts/install-mac-schedule.sh; the Mac mini runs it
# since 2026-12-06) or on Windows (Task Scheduler, scripts/install-windows-schedule.ps1).
# Only one machine should run it. GitHub Actions has no schedule of its own.
set -euo pipefail
cd "$(dirname "$0")/.."
# Retired on Windows: scripts/retire-windows.mjs removes the old task and stops.
case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) [ "${REA_ALLOW_WINDOWS:-}" = 1 ] || { node scripts/retire-windows.mjs; exit 3; } ;; esac
export PATH="$HOME/.grok/bin:$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:$PATH"
export GITHUB_TOKEN="$(gh auth token)" CLAUDE_MODEL=sonnet
# X (Grok) only runs where the grok CLI is installed and signed in.
command -v grok >/dev/null && export ENABLE_GROK=1 || true
echo "== $(date '+%F %T') start"
git pull --rebase --autostash --quiet
# One tiny call up front. If Claude is signed out or out of quota, the run still
# collects and publishes, the reason lands in this log, and the task ends with
# exit 1 so Task Scheduler / launchd show it failed. Scores and briefs missed
# meanwhile are filled in by the first run after Claude works again.
claude_ok=1
if ! node -e 'import("./scripts/claude.mjs").then((m) => process.exit(m.claudeAvailable() ? 0 : 1))'; then
  claude_ok=0
  echo "!! Claude unavailable: scoring and the daily brief are skipped this run."
  echo "!! Fix: open a terminal on this machine, run 'claude', and sign in (/login)."
fi
node scripts/collect.mjs all
node scripts/translate.mjs
node scripts/daily.mjs
rm -f data/.pending-context.json
node scripts/validate.mjs
git add data/
# GitHub Actions may have pushed a daily update meanwhile, so rebase before pushing.
if ! git diff --cached --quiet; then
  git commit -q -m "data: local daily run $(date +%F)"
  git pull --rebase --autostash -q
  git push -q
fi
gh workflow run daily.yml -R miles990/rea-case-rankings -f skip_collect=true
# Personal radar (private repo next to this one): once a day, on the first run
# that day (normally 08:18; later only if the machine was off in the morning).
stamp="$HOME/.cache/rea-case-rankings/radar-last-run"
if [ "$(cat "$stamp" 2>/dev/null)" = "$(date +%F)" ]; then
  echo "radar already ran today"
elif [ -x ../radar/scripts/daily.sh ] && ../radar/scripts/daily.sh; then
  mkdir -p "$(dirname "$stamp")" && date +%F > "$stamp"
else
  echo "radar skipped"
fi
echo "== $(date '+%F %T') done"
[ "$claude_ok" = 1 ] || { echo "== finished WITHOUT Claude (see the reason above)"; exit 1; }
