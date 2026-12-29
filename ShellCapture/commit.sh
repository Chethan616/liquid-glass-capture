#!/bin/bash
# Copies ShellCapture/out into ShellCapture/captures and pushes it to this branch.
set -u
git config user.name chethan616
git config user.email Chethan616@users.noreply.github.com
mkdir -p ShellCapture/captures
[ -d ShellCapture/out ] && cp -R ShellCapture/out/. ShellCapture/captures/
mkdir -p ShellCapture/captures/logs; cp ci.log ShellCapture/captures/logs/ci-$(date -u +%H%M).txt 2>/dev/null || true
echo "run ${GITHUB_RUN_ID:-local} sha ${GITHUB_SHA:-?} $(date -u)" > ShellCapture/captures/run.txt
git add -A ShellCapture/captures
git commit -q -m "Shell captures from run ${GITHUB_RUN_ID:-local}" || { echo "nothing to commit"; exit 0; }
BR=${GITHUB_REF_NAME:-viewer-study}
for i in 1 2 3 4; do
  git pull -q --rebase origin "$BR" && git push -q origin "HEAD:$BR" && exit 0
  sleep $((i * 5))
done
exit 1
