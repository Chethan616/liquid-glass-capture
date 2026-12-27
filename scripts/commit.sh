#!/bin/bash
# Copies out/ into captures/ and pushes to main. Runs even when ci.sh failed so
# partial results and logs are kept.
set -u
git config user.name chethan616
git config user.email Chethan616@users.noreply.github.com
# out/ is always merged over captures/ so earlier subsets (lum, extra, pos) are kept
# out/ is merged over captures/; earlier captures stay unless a full run replaces them
mkdir -p captures/logs
[ -d out ] && cp -R out/. captures/
cp ci.log captures/logs/ci.log 2>/dev/null || true
echo "run ${GITHUB_RUN_ID:-local} attempt ${GITHUB_RUN_ATTEMPT:-1} sha ${GITHUB_SHA:-?} $(date -u)" > captures/logs/run.txt
git add -A captures
git commit -q -m "Captures from run ${GITHUB_RUN_ID:-local}${1:+ ($1)}" || { echo "nothing to commit"; exit 0; }
for i in 1 2 3 4 5; do
  git pull -q --rebase origin main && git push -q origin HEAD:main && exit 0
  sleep $((i * 5))
done
exit 1
