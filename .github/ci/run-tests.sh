#!/usr/bin/env bash
# Runs every tracked *.test.sh one by one, except those listed in known-failing.txt.
# The list is explicit on purpose: each entry says why it is skipped in this public copy.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
skip_file=.github/ci/known-failing.txt
git config --global user.name ci >/dev/null 2>&1 || true
git config --global user.email ci@example.invalid >/dev/null 2>&1 || true
pass=0; fail=0; skipped=0; failed=()
while IFS= read -r -d '' f; do
  name=$(basename "$f" .test.sh)
  if grep -qE "^${name}([[:space:]]|$)" "$skip_file"; then skipped=$((skipped+1)); continue; fi
  if perl -e 'alarm shift; exec @ARGV' 420 bash "$f" >"/tmp/ci-$name.log" 2>&1; then
    pass=$((pass+1)); echo "ok   $name"
  else
    fail=$((fail+1)); failed+=("$name"); echo "FAIL $name"; tail -20 "/tmp/ci-$name.log"
  fi
done < <(git ls-files -z 'scripts/*.test.sh' ':!:scripts/_archive/*' ':!:scripts/_pending/*')
echo "passed $pass · failed $fail · skipped $skipped"
[ "$pass" -gt 0 ] || { echo "0 tests ran"; exit 1; }
[ "$fail" -eq 0 ] || { echo "failed: ${failed[*]}"; exit 1; }
