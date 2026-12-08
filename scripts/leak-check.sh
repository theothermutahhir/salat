#!/usr/bin/env bash
# This repository is public. Fail if a tracked file carries something personal
# or secret: a real-looking email address, a home folder path, a private key
# or a token. Example values belong on example.com.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
bad=0
check() { # name, pattern, allowed
  local hits
  hits="$(git grep -nIE -e "$2" -- . ':!scripts/leak-check.sh' | grep -vE "${3:-^$}" || true)"
  if [ -n "$hits" ]; then echo "leak-check: $1"; echo "$hits"; bad=1; fi
}
check "email address" '[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[a-z]{2,}' '@(example\.(com|org)|users\.noreply\.github\.com|anthropic\.com)|@v[0-9]|git@github\.com|actions/|@executable_path'
check "home folder path" '(/home/|/Users/)[a-z][a-z0-9_-]+/' '/home/runner/|/Users/runner/'
check "private key" 'BEGIN [A-Z ]*PRIVATE KEY'
check "token" '(ghp_|gho_|github_pat_|sk-ant-|AKIA)[A-Za-z0-9_-]{12,}'
exit $bad
