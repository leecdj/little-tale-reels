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
# 🔴 **해시는 «그림 바이트»만 센다 — 폴더 경로는 안 센다** (2026-09-21 고침).
#    옛 판은 `sha256sum` **출력**을 그대로 해시에 넣었고, 그 출력엔 **경로 문자열이 붙는다.**
#    그래서 같은 그림이 다른 체크아웃에 있으면 승인이 깨졌다 — 워크트리에서 이어받거나
#    R2 에서 복원하면 **한 장도 안 바뀌었는데** 「승인 뒤에 그림이 바뀌었다」가 떴다.
#    실측: 세 편(한번만더·다해야돼·왜다글자야)이 이 자리에서 막혔고, 복원한 그림은
#    바이트까지 같았다(옛 판정을 상대경로로 다시 계산해 기록과 일치하는 것으로 증명).
#    승인은 «사람이 본 그림»에 붙는 것이라 **경로가 승인의 일부여서는 안 된다.**
#    → 이제 `scenes` 안에서 basename 으로 센다. 옛 기록은 --check 가 스스로 옮긴다(아래).
#
# 사용법:
#   ./scripts/approve-scenes.sh <편 폴더>            승인 기록
#   ./scripts/approve-scenes.sh <편 폴더> --check     승인이 살아 있나 (gen-clips 가 부른다)
#   ./scripts/approve-scenes.sh <편 폴더> --hash      지금 그림의 해시만 찍는다 (시험이 쓴다)
set -euo pipefail
D="${1:?편 폴더}"; MODE="${2:-set}"
A="$D/scenes/.approved"
[ -d "$D/scenes" ] || { echo "❌ $D/scenes 가 없다 — 그림부터 구워라" >&2; exit 1; }

# 지금 판정 — 경로와 무관하다. `cd` 로 들어가 basename(`./cut1.png`)만 해시에 들어간다.
# 🔴 파이프는 `set -u`·`pipefail` 아래서 **빈 폴더를 정상 입력으로** 받아야 한다.
_now() {
  ( cd "$D/scenes" && find . -maxdepth 1 -name 'cut*.png' -print0 2>/dev/null \
      | sort -z | xargs -0 -r sha256sum 2>/dev/null ) | sha256sum | cut -d' ' -f1
}

# 옛 판정 — 경로 문자열이 섞여 있었다. $1=cwd · $2=편 폴더 표기.
# 기록을 «옮길 수 있나»만 보려고 남긴다(새 기록에는 안 쓴다).
_legacy_at() {
  ( cd "$1" 2>/dev/null && find "$2/scenes" -maxdepth 1 -name 'cut*.png' -print0 2>/dev/null \
      | sort -z | xargs -0 -r sha256sum 2>/dev/null ) | sha256sum | cut -d' ' -f1
}

_count() { find "$D/scenes" -maxdepth 1 -name 'cut*.png' | wc -l | tr -d ' '; }

H="$(_now)"

if [ "$MODE" = "--hash" ]; then
  [ "$(_count)" != "0" ] || exit 1
  printf '%s\n' "$H"; exit 0
fi

[ "$(_count)" != "0" ] || { echo "❌ 그림이 한 장도 없다" >&2; exit 1; }

if [ "$MODE" = "--check" ]; then
  [ -s "$A" ] || {
    echo "❌ 그림 승인이 없다 — **클립을 굽기 전에 사장님이 그림을 본다** (2026-09-20 지시)." >&2
    echo "   사람에게 그림을 보여준 뒤:  ./scripts/approve-scenes.sh $D" >&2
    exit 1; }
  OLD="$(head -1 "$A")"
  [ "$OLD" = "$H" ] && exit 0

  # 옛 경로 섞인 기록인가 — 그때 그 바이트면 기록만 새 판정으로 «옮긴다».
  # 🔴 승인을 새로 만드는 게 아니다: 기록된 옛 해시를 **지금 그림으로 재현**해야만 옮긴다.
  #    재현되면 사람이 본 그림과 바이트가 같다는 뜻이다.
  TOP="$(git -C "$D" rev-parse --show-toplevel 2>/dev/null || true)"
  ABS="$(cd "$D" && pwd)"
  REL=""
  case "$ABS" in "$TOP"/*) REL="${ABS#$TOP/}";; esac
  MIGRATED=""
  [ "$(_legacy_at "$PWD" "$D")" = "$OLD" ] && MIGRATED="$D"
  if [ -z "$MIGRATED" ] && [ -n "$REL" ] && [ -n "$TOP" ]; then
    [ "$(_legacy_at "$TOP" "$REL")" = "$OLD" ] && MIGRATED="$REL"
  fi
  if [ -z "$MIGRATED" ]; then
    [ "$(_legacy_at "/" "${ABS#/}")" = "$OLD" ] && MIGRATED="$ABS"
  fi

  if [ -n "$MIGRATED" ]; then
    WHEN="$(sed -n '2p' "$A")"; NOTE="$(sed -n '3p' "$A")"
    printf '%s\n%s\n%s\n%s\n' "$H" "$WHEN" "$NOTE" \
      "옛 경로해시 $OLD 를 재현해 기록만 옮김 ($(date -u +%Y-%m-%dT%H:%M:%SZ) · 그림 바이트 동일)" > "$A"
    echo "ⓘ 승인 기록을 경로와 무관한 해시로 옮겼다 — 그림은 한 장도 바뀌지 않았다." >&2
    echo "   («$MIGRATED» 표기로 옛 해시가 재현됐다 · 승인 시각 $WHEN 을 그대로 든다)" >&2
    exit 0
  fi

  echo "❌ 승인 뒤에 그림이 바뀌었다 — 승인이 깨졌다." >&2
  echo "   승인 당시 $OLD" >&2
  echo "   지금    $H" >&2
  echo "   바뀐 그림을 다시 보여주고:  ./scripts/approve-scenes.sh $D" >&2
  exit 1
fi

printf '%s\n%s\n%s\n' "$H" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  "그림 $(_count)장 — 사람이 보고 승인" > "$A"
echo "✅ 그림 승인 기록 · $A"
echo "   이제 클립을 구울 수 있다. 🔴 컷을 하나라도 다시 구우면 승인이 깨진다(해시가 달라진다)."
