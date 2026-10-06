#!/usr/bin/env bash
# EP 번호를 **받는다** — 세지 않는다 (2026-10-06 신설 · ADR-0639)
#
#   ./scripts/ep-claim.sh              # 한 개
#   ./scripts/ep-claim.sh -n 3         # 세 개 (연속 보장 없음 — 유일성만 보장한다)
#   ./scripts/ep-claim.sh --list       # 지금 예약·실물 현황
#   ./scripts/ep-claim.sh --conflicts  # 🔴 지금 겹쳐 있는 번호를 전수로 센다
#
# 🔴 **왜 이게 있나:** ADR 번호(ADR-0174)·규칙 번호(ADR-0193)와 **같은 병**이다.
#    세는 자는 자기 브랜치만 보므로 두 세션이 같은 번호를 각각 세고 둘 다 머지된다.
#    2026-10-06 실측으로 **열세 개가 겹쳐 있었다**(EP.23 은 넷).
set -uo pipefail
cd "$(dirname "$0")/.."
. scripts/_ep_number.sh

N=1; OWNER=""; MODE=""
while [ $# -gt 0 ]; do
  case "$1" in
    -n) N="${2:-1}"; shift 2 ;;
    --owner) OWNER="${2:-}"; shift 2 ;;
    --list) MODE=list; shift ;;
    --conflicts) MODE=conflicts; shift ;;
    *) echo "모르는 옵션: $1"; exit 2 ;;
  esac
done

if [ "$MODE" = "list" ]; then
  echo "▶ 실물에서 쓰는 번호 (전 브랜치의 meta.ep)"
  lt_ep_used_real | tr '\n' ' '; echo
  echo "▶ 로컬 예약 (.git/ep-reserved · 워크트리 공유 · 커밋 안 됨)"
  ls "$_EPN_RESV" 2>/dev/null | tr '\n' ' '; echo
  echo "▶ 원격 예약 (refs/ep-claims/*)"
  git ls-remote origin 'refs/ep-claims/*' 2>/dev/null \
    | sed -n 's#.*refs/ep-claims/0*\([0-9]\{1,\}\).*#   EP.\1#p' | tr '\n' ' '; echo
  echo "▶ 다음에 나갈 번호: EP.$(( $(lt_ep_known_max) + 1 ))"
  exit 0
fi

if [ "$MODE" = "conflicts" ]; then
  python3 - <<'PY'
import json, re, subprocess, collections
def git(*a): return subprocess.run(["git",*a],capture_output=True,text=True).stdout
eps = collections.defaultdict(set)
for b in {l.strip() for l in git("branch","-a","--format=%(refname:short)").splitlines()
          if l.strip() and "HEAD" not in l}:
    for f in git("ls-tree","-r","--name-only","-z",b,"output/drafts").split("\0"):
        if not f.endswith("storyboard.json"): continue
        try: ep = (json.loads(git("show",f"{b}:{f}")).get("meta") or {}).get("ep")
        except Exception: continue
        if ep: eps[str(ep)].add(f.split("/")[2])
bad = {k: v for k, v in eps.items() if len(v) > 1}
if not bad:
    print("✅ 겹침 0건"); raise SystemExit(0)
print(f"🔴 겹친 EP 번호 {len(bad)}개 — 성과 원장이 두 편을 한 편으로 읽습니다\n")
for k in sorted(bad, key=lambda e:(len(e),e)):
    print(f"   {k:8} {', '.join(sorted(bad[k]))}")
print("\n   👉 늦게 만든 편이 새 번호를 받습니다: ./scripts/ep-claim.sh")
raise SystemExit(1)
PY
  exit $?
fi

[ -n "$OWNER" ] || OWNER="$(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo unknown)"
case "$N" in ''|*[!0-9]*) echo "❌ -n 은 숫자여야 합니다: $N"; exit 1 ;; esac

GOT=""; i=0
while [ "$i" -lt "$N" ]; do
  num="$(lt_ep_claim "$OWNER")" || { echo "❌ 번호를 못 받았습니다"; exit 1; }
  GOT="$GOT EP.$num"; i=$((i + 1))
done
echo "✅ 받았습니다:$GOT   (주인: $OWNER)"
echo
echo "   🔴 이 번호는 **계속 당신 것**입니다 — 필요한 건 «최댓값»이 아니라 «유일성»입니다."
echo "   🔴 \`meta.ep\` 에 \"EP.N\" 꼴로 적으세요. 화면 배지 아래에 찍힙니다(ADR-0623)."
