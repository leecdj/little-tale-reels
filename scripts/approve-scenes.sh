#!/usr/bin/env bash
# 🔴 **클립을 굽기 전에 사장님이 그림을 본다** (2026-09-20 사장님 지시
#    「매번 앞으로 클립 굽기 전에 나한테 이미지 보여주고 허락 받고 진행해 앞으로 항상」).
#
# 왜 기계인가: 이 레포는 같은 병을 두 번 앓았다 — 지시가 문서에 있어도
# **한 명령에 묶여 있지 않으면 사람도 AI도 건너뛴다**(`gate-clips.sh` 머리말이 그 기록이다).
# 그래서 «봤다»를 파일로 남기고, `gen-clips.sh` 가 그 파일 없이는 안 굽는다.
#
# 🔴 **승인은 «그때 그 그림»에만 붙는다.** 승인 뒤에 컷 하나라도 다시 구우면 승인이 깨진다 —
#    해시를 같이 적기 때문이다. 「한 장만 바꿨으니 괜찮겠지」가 가장 비싼 자리다.
#
# 사용법:
#   ./scripts/approve-scenes.sh <편 폴더>            승인 기록
#   ./scripts/approve-scenes.sh <편 폴더> --check     승인이 살아 있나 (gen-clips 가 부른다)
set -euo pipefail
D="${1:?편 폴더}"; MODE="${2:-set}"
A="$D/scenes/.approved"
[ -d "$D/scenes" ] || { echo "❌ $D/scenes 가 없다 — 그림부터 구워라" >&2; exit 1; }

_now() { find "$D/scenes" -maxdepth 1 -name 'cut*.png' -print0 \
           | sort -z | xargs -0 -r sha256sum | sha256sum | cut -d' ' -f1; }

H="$(_now)"
[ -n "$H" ] || { echo "❌ 그림이 한 장도 없다" >&2; exit 1; }

if [ "$MODE" = "--check" ]; then
  [ -s "$A" ] || {
    echo "❌ 그림 승인이 없다 — **클립을 굽기 전에 사장님이 그림을 본다** (2026-09-20 지시)." >&2
    echo "   사람에게 그림을 보여준 뒤:  ./scripts/approve-scenes.sh $D" >&2
    exit 1; }
  OLD="$(head -1 "$A")"
  [ "$OLD" = "$H" ] || {
    echo "❌ 승인 뒤에 그림이 바뀌었다 — 승인이 깨졌다." >&2
    echo "   승인 당시 $OLD" >&2
    echo "   지금    $H" >&2
    echo "   바뀐 그림을 다시 보여주고:  ./scripts/approve-scenes.sh $D" >&2
    exit 1; }
  exit 0
fi

printf '%s\n%s\n%s\n' "$H" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  "그림 $(find "$D/scenes" -maxdepth 1 -name 'cut*.png' | wc -l | tr -d ' ')장 — 사람이 보고 승인" > "$A"
echo "✅ 그림 승인 기록 · $A"
echo "   이제 클립을 구울 수 있다. 🔴 컷을 하나라도 다시 구우면 승인이 깨진다(해시가 달라진다)."
