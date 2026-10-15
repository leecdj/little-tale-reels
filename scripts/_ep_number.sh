#!/usr/bin/env bash
# EP 번호 발급 — ADR·규칙 번호와 **같은 장치**다 (2026-10-06 신설 · ADR-0639)
#
# 🔴 **왜 생겼나.** ADR 번호는 «받고»(ADR-0174) 규칙 번호도 «받는데»(ADR-0193)
#    **EP 번호만 «세고» 있었다.** 2026-10-06 전수 실측:
#
#      EP.18 · 22 · 23 · 24 · 25 · 26 · 27 · 28 · 29 · 30 · 31 · 32 · 33
#      — **열세 개가 둘·셋씩 겹쳤다.** EP.23 은 넷이다.
#
#    원인이 ADR-0193 이 적은 그것과 한 글자도 안 다르다: 세는 자가 **자기 브랜치만**
#    보므로, 두 세션이 같은 날 각자 「다음은 32」라고 세고 **둘 다 머지된다.**
#    그리고 EP 번호는 화면에 찍히고(ADR-0623) 원장의 키이므로, 겹치면
#    **성과 분석이 두 편을 한 편으로 읽는다.**
#
# 🔴 **실물까지 센다 — 예약 장부만 보면 안 된다.** ADR-0562 가 같은 자리에서 앓았다:
#    「예약 원장이 실물보다 뒤처지면 발급기가 **이미 쓰는 번호**를 내준다.」
#    그래서 `lt_ep_known_max` 는 셋을 다 본다 — 원격 예약 · 로컬 장부 · **전 브랜치의
#    `output/drafts/*/storyboard.json` 의 `meta.ep`**.
#
# 쓰는 법:
#   . scripts/_ep_number.sh
#   NUM="$(lt_ep_claim "<주인>")"      # "32" 처럼 숫자만. 실패면 비어 있고 rc≠0

set -uo pipefail
_EPN_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
_EPN_RESV="$(git -C "$_EPN_ROOT" rev-parse --git-common-dir 2>/dev/null)/ep-reserved"

lt_ep_remote_up() { git -C "$_EPN_ROOT" ls-remote --exit-code origin HEAD >/dev/null 2>&1; }

# 🔴 **실물 — 전 브랜치의 `meta.ep` 를 전수로 센다.** 여기가 ADR-0562 의 교훈이다.
lt_ep_used_real() {
  git -C "$_EPN_ROOT" rev-parse --git-dir >/dev/null 2>&1 || return 0
  "${PYTHON:-python3}" - "$_EPN_ROOT" <<'PY'
import json, re, subprocess, sys
root = sys.argv[1]
def git(*a):
    return subprocess.run(["git","-C",root,*a], capture_output=True, text=True).stdout
seen = set()
for b in {l.strip() for l in git("branch","-a","--format=%(refname:short)").splitlines()
          if l.strip() and "HEAD" not in l}:
    for f in git("ls-tree","-r","--name-only","-z",b,"output/drafts").split("\0"):
        if not f.endswith("storyboard.json"):
            continue
        try:
            ep = (json.loads(git("show", f"{b}:{f}")).get("meta") or {}).get("ep")
        except Exception:
            continue
        m = re.search(r"(\d+)", str(ep or ""))
        if m:
            seen.add(int(m.group(1)))
print("\n".join(str(n) for n in sorted(seen)))
PY
}

lt_ep_known_max() {
  local mx=0 n
  # ① 원격 예약
  for n in $(git -C "$_EPN_ROOT" ls-remote origin 'refs/ep-claims/*' 2>/dev/null \
             | sed -n 's#.*refs/ep-claims/0*\([0-9]\{1,\}\).*#\1#p'); do
    [ "$n" -gt "$mx" ] 2>/dev/null && mx="$n"
  done
  # ② 로컬 장부 (워크트리 공유 · 커밋 안 됨)
  if [ -d "$_EPN_RESV" ]; then
    for n in $(ls "$_EPN_RESV" 2>/dev/null | sed -n 's#^0*\([0-9]\{1,\}\)$#\1#p'); do
      [ "$n" -gt "$mx" ] 2>/dev/null && mx="$n"
    done
  fi
  # ③ 🔴 실물 — 전 브랜치가 실제로 쓰는 번호
  for n in $(lt_ep_used_real); do
    [ "$n" -gt "$mx" ] 2>/dev/null && mx="$n"
  done
  echo "$mx"
}

lt_ep_try_claim() {
  # 🔴 `ref` 를 **다음 줄에서** 만든다 — 같은 `local` 안에서 `$num` 을 쓰면 안 된다.
  #    `local` 은 빌트인이라 bash 가 인자를 먼저 전개하므로 그 시점에 `num` 이 없고,
  #    `set -u` 가 짚어도 치명적이 아니라서 `ref` 가 **빈 채로** 이어진다 →
  #    `refs/ep-claims/` 로 push 하다 전부 거절됐다(2026-10-15 실측: 50번 전부 실패).
  #    오프라인 길은 조용히 성공해서 아무도 안 터뜨렸다. 짝 시험 ①이 지킨다.
  local num="$1" owner="$2" online="$3" ref
  ref="refs/ep-claims/$(printf '%04d' "$num")"
  if [ "$online" = "1" ]; then
    git -C "$_EPN_ROOT" push -q origin \
      "$(git -C "$_EPN_ROOT" rev-parse HEAD):$ref" 2>/dev/null || return 1
  fi
  mkdir -p "$_EPN_RESV"
  [ -e "$_EPN_RESV/$(printf '%04d' "$num")" ] && return 1
  printf '%s\t%s\n' "$owner" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    > "$_EPN_RESV/$(printf '%04d' "$num")"
  return 0
}

# 성공: 번호를 stdout 으로(숫자만). 실패: 빈 문자열 + rc≠0. 안내는 stderr.
lt_ep_claim() {
  local owner="${1:-unknown}" online=0 mx cand i
  if lt_ep_remote_up; then
    online=1
  else
    echo "   🔺 origin 에 못 닿아 **로컬로만** 예약합니다 — 다른 머신과 겹칠 수 있습니다." >&2
  fi
  mx="$(lt_ep_known_max)"
  for i in $(seq 1 50); do
    cand=$((mx + i))
    if lt_ep_try_claim "$cand" "$owner" "$online"; then
      echo "$cand"
      return 0
    fi
  done
  echo "   ❌ 50번 시도했는데 빈 번호를 못 잡았습니다 (mx=$mx)" >&2
  return 1
}
