#!/usr/bin/env bash
# 🔴 **같은 값이 여러 파일에 있으면, 하나만 옛것이 되는 날이 온다.**
#
# 왜 생겼나 (2026-08-19 · 사용자 지시 「이번 실수를 시스템적으로 막아라」):
# 이 세션에서 **같은 형태의 사고가 네 번** 났다. 전부 «값은 하나인데 사본이 여럿»이었다.
#
#   ① `CLIP_SEC` — 계약 5 · 합성 5.04 · fit-to-voice 5.04.
#      계약만 옛값이라 **실제보다 0.04초 엄격**했고 5.06초 컷이 「클립보다 길다」로 반려됐다.
#      클립은 실제로 5.04 라 0.02 만 넘는 값이었다.
#   ② `TTL_Y` 상한 180 → 330 — 게이트는 고쳤는데 **그 값을 시험하는 픽스처**가 260 에 멈춰
#      있어서, 잡아야 할 걸 안 잡는 것처럼 보였다(다른 세션이 발견).
#   ③ `SLOW_MAX`/`STRETCH_MAX` — 합성에서 지웠는데 fit-to-voice 에 1.25 가 남아
#      죽은 경고를 낸다.
#   ④ `landSec` 2.5 — 계약과 합성 두 곳. 주석에 「같은 값이어야 한다」고 **적어만** 뒀다.
#
# 🔴 주석으로 「같은 값이어야 한다」를 적는 것은 방어가 아니다. 이 레포의 실패 형태가
#    정확히 그것이다 — **지시로 「확인하라」를 적어두면 안 본다**(ship-check.sh 머리말).
#    그래서 기계가 본다.
#
# 이 검사가 **못 하는 것**: 값이 «옳은지»는 못 본다. 셋 다 틀린 같은 값이면 통과한다.
# **할 수 있는 것**: 사본끼리 어긋나는 것은 완벽하게 본다.
#
# 사용법: ./scripts/check-constants.test.sh
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ✗ %s\n' "$1"; FAIL=1; }

# 한 줄 = 한 상수. `이름|파일:심볼[,파일:심볼…]`  🔴 주석을 SPECS **안에** 넣지 마라 — 행으로 파싱된다
# (gen-voice.sh 는 cs.CLIP_SEC 을 import 로 읽는다 — 사본이 아니라 파생이라 목록에 없다)
# 심볼이 파일마다 다를 수 있다(STRETCH_MAX ↔ SLOW_MAX) — 그래서 파일:심볼 쌍으로 적는다.
# 🔴 2026-08-29 (ADR-0138): v1(compose-reel.sh)이 `_archive/` 로 갔다. 그 파일의 사본
#    두 개(CLIP_SEC·LAND_STILL)는 여기서 빠지고, **v2 가 든 사본**이 대신 들어온다 —
#    `GAP` 이다. v2 는 클립 길이를 상수로 안 쓰고 ffprobe 로 재므로 CLIP_SEC 사본이 없다.
# 🔴 MIN_SLOT·DEAD 2행 추가 (2026-09-01 · P1 게이트 감사 §2 #19·#22) — SPECS 밖에서
#    살아 있던 사본쌍 둘. ship-check.sh:196 이 «계약 관계»라고 주석으로만 적어 두던 것과
#    check-clip-motion.py:47 의 «두 도구가 갈리면 서로 고치려 든다»를 기계로 올린다.
SPECS='
클립 길이|scripts/check-storyboard.py:CLIP_SEC,scripts/fit-to-voice.py:CLIP_SEC
음성 최소 자리|scripts/ship-check.sh:MIN_SLOT,scripts/fit-to-voice.py:MIN_SLOT
죽은 구간 문턱|scripts/check-clip-motion.py:DEAD,scripts/smooth-clip.py:DEAD
'

val() { # val <파일> <심볼> — `심볼 = 값` 의 값(숫자)만 뽑는다
  grep -m1 -E "^[[:space:]]*$2[[:space:]]*=" "$1" 2>/dev/null \
    | sed -E "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*//" \
    | grep -oE '^-?[0-9]+(\.[0-9]+)?'
}

echo "▶ 파일 간 상수 일치"
while IFS='|' read -r name pairs; do
  [ -z "${name:-}" ] && continue
  first=""; firstwhere=""; mismatch=0; missing=""
  IFS=',' read -ra PS <<< "$pairs"
  for p in "${PS[@]}"; do
    f="${p%%:*}"; sym="${p##*:}"
    v="$(val "$f" "$sym")"
    if [ -z "$v" ]; then missing="$missing $f:$sym"; continue; fi
    if [ -z "$first" ]; then first="$v"; firstwhere="$f:$sym"
    elif [ "$v" != "$first" ]; then
      bad "$name — $firstwhere=$first 인데 $f:$sym=$v"
      mismatch=1
    fi
  done
  if [ -n "$missing" ]; then
    bad "$name — 상수를 못 찾음:$missing (이름이 바뀌었으면 이 파일의 SPECS 도 같이 고쳐라)"
  elif [ "$mismatch" = "0" ]; then
    ok "$name = $first (${#PS[@]}곳 일치)"
  fi
done <<< "$SPECS"

# 🔴 폐기한 보정이 되살아나지 않았나 — ADR-0032 ③ 은 슬로모·tpad 를 없앴다.
#    합성에 이게 다시 들어오면 «정지·슬로모로 때우기»가 조용히 돌아온다.
#
# 🔴 병합 판정 (2026-08-29 · PR #99 ↔ main). 이 자리에서 채택된 결정 둘이 정면으로 부딪혔다:
#    · ADR-0138(#99) — 「`clipTail` 이 setpts 를 **일부러** 되살렸으니 setpts 는 이제 안 본다」
#    · ADR-0136(main · **사용자 반려**) — 그 setpts 가 바로 그 사고였다:
#      「슬로우 모션 이상해. 차라리 그냥 반복으로 바꾸자.」 (1.0초를 2.31초로 편 것 = 2.31배)
#    → **ADR-0136 이 이긴다.** 사용자 판정이고 더 나중이다. 지금 v2 는 `-stream_loop` 으로
#      **반복**하고 setpts 를 안 쓴다(실측 확인). 그래서 setpts 를 다시 막는다.
#
# 🔴 보는 파일은 **v2 하나**다 — #99 가 v1 을 `_archive/` 로 치웠다(ADR-0138).
#    그리고 **없는 파일을 grep 하면 조용히 통과한다** — 이 편의 LESSONS 가 바로 그 함정을
#    적어 뒀다(더킹 가드가 옮겨진 파일을 grep 해 초록이 될 뻔했다). 그래서 존재부터 본다.
echo "▶ 폐기된 보정이 되살아나지 않았나 (ADR-0032 ③ · ADR-0136)"
COMPOSER=scripts/compose-reel-v2.sh
if [ ! -f "$COMPOSER" ]; then
  bad "$COMPOSER 가 없다 — 합성기를 옮겼으면 이 가드도 같이 옮겨라 (없는 파일 grep 은 조용히 통과한다)"
# 🔴 **`asetpts` 는 이 가드의 대상이 아니다** (2026-09-23). 옛 자 `setpts=PTS` 는
#    닫는 커튼 소리의 `[1:a]…,asetpts=PTS-STARTPTS,…` 안에서 «setpts=PTS» 를 집어
#    **origin/main 이 이 시험을 빨간 채로 들고 있었다.** `asetpts` 는 오디오 타임스탬프를
#    0 으로 되돌리는 것이지 슬로모가 아니다 — 막으려는 것은 **영상**의 `setpts` 다.
#    👉 앞 글자가 알파벳이면 다른 필터다. 진짜 `,setpts=PTS*2` 는 여전히 걸린다.
elif grep -qE '(^|[^a-z])tpad=|(^|[^a-z])setpts=PTS' "$COMPOSER"; then
  bad "$(basename "$COMPOSER") 에 tpad/setpts 가 있다 — 슬로모·정지 보정은 폐지됐다(ADR-0032 ③ · ADR-0136)"
else
  ok "$(basename "$COMPOSER") 에 tpad·setpts 없음"
fi

# 🔴 열린 착지 카드 초 — 계약이 권위이고 합성기는 **폴백**으로 같은 값을 들고 있다.
#    v2 는 `sb["meta"].get("landSec", 2.5)` 로 읽는다. 그 2.5 가 계약의 LAND_STILL 과
#    갈리면, meta.landSec 을 안 적은 편에서 카드 길이가 조용히 달라진다.
#    (#99 가 SPECS 의 `compose-reel.sh:LAND_STILL` 행을 빼면서 대신 넣은 검사다 —
#     v1 이 보관으로 갔으니 짝을 v2 폴백에서 직접 잰다.)
echo "▶ 열린 착지 카드 초 — 계약 ↔ 합성기 폴백"
LS_C="$(val scripts/check-storyboard.py LAND_STILL)"
LS_V="$(grep -oE '"landSec", *[0-9]+(\.[0-9]+)?' "$COMPOSER" | grep -oE '[0-9]+(\.[0-9]+)?$' | head -1)"
if [ -z "$LS_C" ] || [ -z "$LS_V" ]; then
  bad "열린 착지 카드 초를 못 찾음 — check-storyboard.py:LAND_STILL='$LS_C' / $(basename "$COMPOSER") 폴백='$LS_V' (코드가 바뀌었으면 이 파일도 같이 고쳐라)"
elif [ "$LS_C" != "$LS_V" ]; then
  bad "열린 착지 카드 초 — 계약 $LS_C 인데 $(basename "$COMPOSER") 폴백은 $LS_V"
else
  ok "열린 착지 카드 초 = $LS_C (계약 ↔ 합성기 폴백 일치)"
fi

# 🔴 죽은 상수가 «다른 값»으로 되살아나지 않았나. 음성 위치는 voSec 하나가 정한다 —
#    compose 에 GAP 이 다시 생기면 fit-to-voice(0.15)와 어긋나 줄마다 벌어진다(실제로 났던 사고).
# 🔴 **길이 상한은 계약이 유일한 권위다.** ship-check 에 사본이 생기면 조용히 어긋난다 —
#    2026-08-19 에 실제로 났다(계약 32.0 · 실물검사 20.0 → 통과한 편이 반려됐다).
echo "▶ 길이 상한 사본이 생기지 않았나 (계약이 유일한 권위)"
DUP=""
grep -qE '^[[:space:]]*TOTAL_MAX[[:space:]]*=[[:space:]]*\{' scripts/ship-check.sh && DUP="$DUP TOTAL_MAX"
grep -qE '^TAIL_MAX[^=]*=[^_]*[0-9]' scripts/ship-check.sh && DUP="$DUP TAIL_MAX"
if [ -n "$DUP" ]; then
  bad "ship-check.sh 가 상한을 자기가 적고 있다:$DUP — check-storyboard.py 에서 읽어라"
else
  ok "ship-check 는 길이·정지 상한을 계약에서 읽는다"
fi

# 🔴 배우 명단 사본 — 세 파일에 있다. 한 곳만 배우를 더하면 새 배우가 조용히 반려되거나
#    프롬프트에서 빠진다 (2026-08-19 토리·오냐 등록 때 네 곳을 손으로 맞췄다).
echo "▶ 배우 명단이 세 파일에서 같나"
# 🔴 **줄바꿈 하나에 이 계약이 죽었다** (2026-09-23 실측). 옛 자는 `grep -oE` 였고
#    grep 은 **줄 단위**라, 배우가 늘어 튜플이 두 줄로 갈리는 순간 `[^)]*\)` 가 영영
#    안 맞아 **양쪽이 빈 문자열**로 읽혔다 — 그러면 「CAST 가 다르다」로 떨어지고,
#    빈 값끼리 같았다면 더 나빴다(**아무 배우도 안 들어 있는 명단**이 «일치»가 된다).
#    엄마 편 배우 셋을 등록하며 줄이 갈렸고 그 자리에서 났다.
#    👉 파이썬으로 **여러 줄에 걸친 튜플**을 읽고, 이름만 뽑아 정규화해서 견준다.
_cast_of() { python3 -c "
import re, sys
t = open(sys.argv[1], encoding='utf-8').read()
m = re.search(r'^\s*CAST\s*=\s*\(([^)]*)\)', t, re.M | re.S)
if not m:
    sys.exit(0)
print(' '.join(sorted(re.findall(r'\"([^\"]+)\"', m.group(1)))))" "$1"; }
C1="$(_cast_of scripts/acting-direction.py)"
C2="$(_cast_of scripts/check-storyboard.py)"
# 🔴 **빈 값은 «일치»가 아니다** — 읽기가 실패한 것이다. 둘 다 비면 위 옛 자에서
#    「아무 배우도 안 든 명단끼리 같다」로 통과할 뻔했다(조용히 헛도는 게이트).
if [ -z "$C1" ] || [ -z "$C2" ]; then
  bad "배우 명단을 못 읽었다 — acting-direction:[$C1] check-storyboard:[$C2]. CAST 튜플의 꼴이 바뀌었으면 위 _cast_of 도 같이 고쳐라"
elif [ "$C1" = "$C2" ]; then
  MISS=""
  for n in 밀리 엄마 아빠 토리 오냐; do
    echo "$C1" | grep -q "$n" || continue
    grep -q "\"$n\"" scripts/scene-prompt.py || MISS="$MISS $n"
  done
  if [ -n "$MISS" ]; then bad "scene-prompt.py 에 배우가 빠졌다:$MISS"
  else ok "배우 명단 일치 ($C1)"; fi
else
  bad "CAST 가 다르다 — acting-direction: $C1 / check-storyboard: $C2"
fi

# 🔴 v2 도 같은 병을 앓았다 (2026-08-28 · ADR-0132). v1 에서 2026-08-19 에 지운 GAP 이
#    v2 에는 `GAP=0.12` 로 되살아나 있었고, 그래서 합성이 `dur(mp3)+GAP` 로 줄 자리를
#    **다시 쟀다** — fit-to-voice 의 실측 쉼·MIN_SLOT·squeeze 가 전부 빠진 값이다.
#    (#99 는 「v2 의 GAP 은 «줄 끝의 숨»이라 정당하다」고 적었지만 ADR-0132 가 그걸 뒤집고
#     v2 에서 GAP 을 지웠다 — 지금 v2 엔 없다. 그래서 main 쪽 규칙을 남긴다.)
echo "▶ 지운 상수가 되살아나지 않았나"
if [ ! -f "$COMPOSER" ]; then
  bad "$COMPOSER 가 없다 — 위와 같은 이유로 여기서 멈춘다"
else
  if grep -qE '^[[:space:]]*(W, H, FPS, )?GAP[[:space:]]*=' "$COMPOSER"; then
    bad "$(basename "$COMPOSER") 에 GAP 이 되살아났다 — 줄 자리는 voSec·fit-to-voice.slot_seconds 가 정한다"
  else
    ok "$(basename "$COMPOSER") 에 GAP 없음 (voSec 이 유일한 권위)"
  fi
  # 🔴 #99 가 새로 심은 가드 — 늘림 상한 상수(ADR-0032 ③). main 엔 없어서 같이 남긴다.
  if grep -qE '^[[:space:]]*SLOW_MAX[[:space:]]*=|^[[:space:]]*STRETCH_MAX[[:space:]]*=' "$COMPOSER"; then
    bad "$(basename "$COMPOSER") 에 SLOW_MAX/STRETCH_MAX 가 되살아났다 — 늘림 상한 보정은 폐지됐다(ADR-0032 ③)"
  else
    ok "$(basename "$COMPOSER") 에 늘림 상한 상수 없음"
  fi
fi


# 🔴 세션이 여럿이다 — **고정 이름 임시파일**은 전부 오염 경로다 (CLAUDE.md ④).
#    2026-08-18 렌더 사고(한 편의 착지·CTA 가 다른 편 내용으로 나갔다)와 같은 형태다.
#    새 임시파일이 `$$` 없이 들어오면 여기서 걸린다.
echo "▶ 임시파일이 세션마다 갈라져 있나 (CLAUDE.md ④)"
BADTMP="$(grep -nE '/tmp/lt-[a-z-]+\.txt' scripts/*.sh 2>/dev/null | grep -v '\$\$' || true)"
if [ -n "$BADTMP" ]; then
  bad "고정 이름 임시파일이 있다 — \$\$ 로 가르고 trap 으로 치워라:"
  printf '      %s\n' "$BADTMP"
else
  ok "임시파일이 전부 세션별(\$\$)"
fi


# ══ CSS ↔ 상수 «계약 관계» ═══════════════════════════════════════════════════
# 🔴 왜 생겼나 (2026-08-25 사용자 지시 «다음 릴스에도 이런 식으로 되도록»):
#    2026-08-24 하루에 **같은 형태의 사고가 여섯 번** 났다. 위 SPECS 가 보는 «같은 숫자가
#    두 파일에» 와는 형태가 다르다 — **CSS 를 바꿨는데 그 값에서 파생된 파이썬 상수가
#    안 따라간** 것이다. 숫자가 같지 않으니 사본 비교로는 안 잡힌다.
#
#      자막 폰트 5.8 → 7.4cqw   → CAP_WIDTH_MAX 19 그대로  → 자막이 조용히 두 줄로 꺾임
#      연구 카드 top 이동       → RC_Y 상수 그대로         → 멀쩡한 편이 반려
#      제목 띠 두 줄 열기       → TTL_Y 한 줄 상한 그대로   → 본문 프레임 전부 반려
#      연구 자막 bottom 15%     → CAP_BOTTOM 하나뿐        → 자막 위치 검사 오탐
#
# 🔴 «둘이 같아야 한다»가 아니라 **«한쪽이 바뀌면 다른 쪽을 다시 재야 한다»**이다.
#    그래서 CSS 선언을 **고정(pin)** 해두고, 달라지면 실패시킨다 — 값이 옳은지는 못 보지만
#    «짝을 안 보고 지나가는 것»은 완벽하게 막는다. 다시 잰 뒤 여기 값을 갱신하면 통과한다.
#
# 한 줄 = `이름|선택자|속성|고정값|다시 재야 할 곳`
# 🔴 **다시 잰 판** (2026-08-31). 아래 값은 «CSS 를 읽어서 옮겨 적은 것»이 아니라
#    1080×1920 컨테이너에 실제 렌더해 `getBoundingClientRect()` 로 잰 것이다
#    (폰트 로드 완료 후). 잰 값: 띠 y0~481 · 앞줄 59.4px · 본줄 119.34px ·
#    연구 카드 top 528(=27.5%) · 자막 top 1524.9.
#
# 🔴 낡아 있던 것 넷을 여기서 고쳤다 — 넷 다 «선택자가 사라졌거나 값이 옮겨간» 자리다:
#      · `.ttl.two`          — 없어졌다. 두 줄 제목은 이제 `.lead`+`.main` 구조와
#                              `fitTitle()` 자동 축소가 맡는다(ADR-0129). 그래서 그 둘을 핀으로 건다.
#      · `.frame.rc.ttl2`    — 없어졌다. 두 줄 제목이라고 카드를 내리지 않는다(제목이 줄어든다).
#      · `TITLE_MAX_2`       — 짝으로 적혀 있었는데 **그 상수가 이제 없다.**
#      · `CAP_WIDTH_MAX`     — 13.5 로 적혀 있었는데 실제는 27.0 이다.
#
# 🔴🔴 «제목 띠 여백» 핀 — **핀이 초록이라고 짝이 맞는다는 뜻은 아니었다** (2026-08-31).
#    핀은 «CSS 가 바뀌었나»만 본다. 그래서 CSS(23.7cqw → 띠 아랫변 481px 실측)와
#    `check-render.py TTL_BAND_BOTTOM(399)` 이 **안 맞는 채로** 초록이 떴다.
#    🔴 **해소 (2026-09-01 · ADR-0153)** — 상수가 481 로 올라갔고 정수리 창도 28.2% 로
#    같이 내려갔다(사용자 확정 ⓑ). 값만 고치면 같은 병이 또 나므로 **핀 밑에 기계를
#    하나 더 달았다**: 아래 «파생 계약» 절이 CSS 기본값에서 산식(×10.8+225)으로 띠
#    아랫변을 **계산해** 상수와 대조하고, 정수리 창이 그 띠 밖인지도 본다.
#    핀은 «바뀌었나»를, 그 절은 «파생이 따라왔나»를 본다 — 이번 드리프트는 둘째가 없어서
#    82px 동안 안 잡혔다.
CSSPINS='
자막 글자 크기|.cap|font-size|7.4cqw|check-storyboard.py CAP_WIDTH_MAX(27.0) · check-render.py CAP_H1(91)
제목 띠 여백|.ttl|padding|var(--ttl-pad,23.7cqw) 4cqw 1.2cqw|check-render.py TTL_BAND_BOTTOM · ttl_band_bottom() 기본값 · TTL_SAFE_TOP(108)
코너 버그 자리|.bug|top|17.5%|check-render.py BUG_BOTTOM(672) · scene-prompt.py BUG_HEAD_TOP_PCT(35.0) — ADR-0314 §A-2 · ADR-0362 · 2026-09-14 제목 줄
코너 버그 간격|.bug|gap|1.3cqw|BUG_BOTTOM 산식의 «간격» 몫
코너 버그 프로그램|.bug .prog|font-size|9.12cqw|BUG_BOTTOM 산식의 «속마음극장» 몫 (커버·본문 동일)
코너 버그 제목|.bug .chan|font-size|5.3cqw|BUG_BOTTOM 산식의 «편 제목» 몫 — 2026-09-14 사장님 지시로 LITTLE TALE 에서 제목으로 바뀌었다 (커버·본문 동일 · 줄 수는 .bug --chan-lines)
커버 인용 크기|.frame.covfree.covq .ttl .ql|font-size|var(--q-size,17.6cqw)|🔴 실제 크기는 CSS 가 아니라 reel-frame.html 의 _qsz 가 글자 수로 계산한다(한글 .783em · 따옴표 .50em · 상자 87.5cqw). 여기 17.6 은 «상한 겸 폴백»이다. 판정은 check-render.py R11-21 이 픽셀로 한다 — ADR-0362
제목 앞줄 크기|.ttl .lead|font-size|5.5cqw|check-render.py TTL_Y(0,560) · 띠 산식의 «잉크 아래 고정분 225»
제목 본줄 크기|.ttl .main|font-size|11.05cqw|check-render.py TTL_Y(0,560)·TTL_Y2_MAX
연구 카드 자리|.frame.rc .rcard|top|35%|check-render.py RC_Y 윗변(362)·RC_GAP_MIN(24) — 🔴 27.5%→35% (2026-09-23): 간판이 넉 줄이 되면서 14.6% 에서 아랫변이 y553 이라 옛 자리(y528)면 판이 간판을 덮는다. 아랫변도 20.5% 로 같이 내렸다 — top 만 내리면 판이 154px 짧아져 FITFAIL 이 난다
연구 자막 자리|.frame.rc .cap|bottom|15%|check-render.py CAP_BOTTOM_RC(1611)
리스트 판 자리|.lst|top|40%|check-render.py LST_Y(740~1265)
'
echo "▶ CSS ↔ 상수 계약 (한쪽을 바꾸면 짝을 다시 잰다)"
CSSFILE=brand/reel-frame.css
# 🔴 파이프가 아니라 **히어스트링**으로 돈다 (2026-08-31). 파이프로 넣으면 `while` 이
#    서브셸에서 돌아 그 안의 `bad` 가 올린 FAIL 이 **부모로 안 돌아온다** — 그래서 이 절은
#    ✗ 를 여러 줄 찍고도 종료 코드 0 으로 끝났다(§9 의 «조용히 통과»). 위 SPECS 루프는
#    처음부터 `<<<` 를 쓰고 있었다 — 같은 파일 안에서 두 루프가 갈려 있었다.
while IFS='|' read -r name sel prop want mate; do
  [ -n "${name:-}" ] || continue
  got="$(SEL="$sel" PROP="$prop" python3 - "$CSSFILE" <<'PYX'
import os, re, sys
css = open(sys.argv[1], encoding="utf-8").read()
css = re.sub(r"/\*.*?\*/", "", css, flags=re.S)          # 주석 제거
sel, prop = os.environ["SEL"], os.environ["PROP"]
# 선택자가 «단독으로» 쓰인 규칙 블록을 찾는다 (`.cap` 이 `.rcard .cap` 에 안 걸리게)
for m in re.finditer(r"(^|\})([^{}]+)\{([^{}]*)\}", css, flags=re.M):
    if sel not in [x.strip() for x in m.group(2).split(",")]:
        continue
    for d in m.group(3).split(";"):
        k, _, v = d.partition(":")
        if k.strip() == prop:
            print(v.strip()); raise SystemExit
print("(없음)")
PYX
)"
  if [ "$got" = "$want" ]; then
    ok "$name — $sel{$prop:$got}"
  else
    bad "$name — $sel{$prop} 이 «$want» → «$got» 로 바뀌었다. 짝을 다시 재라: $mate"
    bad "   (다시 잰 뒤 check-constants.test.sh 의 CSSPINS 값을 «$got» 로 갱신한다)"
  fi
done <<< "$CSSPINS"

# 🔴 **파생 계약** (2026-09-01 · ADR-0153). 위 핀은 «CSS 선언이 그대로인가»만 본다.
#    2026-08-27 커밋 02cb295 는 그 선언을 **바꾸면서**(16.1→23.7cqw) 파생 상수를 안
#    고쳤고, 핀은 새 값으로 갱신되며 초록이 됐다 — 그 뒤 게이트가 82px 느슨한 쪽으로
#    틀린 채 12편 중 9편에 적용됐다. 그래서 «같은 값인가»가 아니라 **«산식으로 계산한
#    값과 같은가»**를 본다. 산식은 check-render.py `ttl_band_bottom()` 과 같은 것이다.
echo "▶ 파생 계약 — 제목 띠 481px (CSS 기본 → TTL_BAND_BOTTOM → 정수리 창)"
while IFS='|' read -r st msg; do

  [ -n "${st:-}" ] || continue
  if [ "$st" = "OK" ]; then ok "$msg"; else bad "$msg"; fi
done <<< "$(python3 - <<'PYB'
import re
def out(good, msg):
    print(("OK" if good else "NO") + "|" + msg)
css = re.sub(r"/\*.*?\*/", "", open("brand/reel-frame.css", encoding="utf-8").read(), flags=re.S)
m = re.search(r"padding:\s*var\(--ttl-pad,\s*([\d.]+)cqw\)", css)
c = re.search(r"^TTL_BAND_BOTTOM\s*=\s*(\d+)", open("scripts/check-render.py", encoding="utf-8").read(), re.M)
h = re.search(r'^HEAD_TOP_PCT\s*=\s*"([\d.]+)"', open("scripts/scene-prompt.py", encoding="utf-8").read(), re.M)
if not (m and c and h):
    out(False, "제목 띠 계약을 못 읽었다 — CSS `--ttl-pad` 기본값 · check-render.py "
               "TTL_BAND_BOTTOM · scene-prompt.py HEAD_TOP_PCT 중 하나가 사라졌다 (ADR-0153)")
    raise SystemExit
pad, band, crown = float(m.group(1)), int(c.group(1)), round(float(h.group(1)) / 100 * 1920)
want = int(round(pad * 10.8 + 225))
out(want == band,
    "띠 아랫변 — CSS 기본 %scqw × 10.8 + 225 = %dpx ↔ TTL_BAND_BOTTOM=%d%s"
    % (m.group(1), want, band,
       "" if want == band else " · 갈렸다. CSS 를 바꿨으면 상수·정수리 창·템플릿 주석까지 "
                               "같이 옮겨라 (ADR-0153 당사자 목록)"))
out(crown >= band,
    "정수리 창 — HEAD_TOP_PCT=%s%% = y%d ≥ 띠 아랫변 y%d (여유 %dpx)%s"
    % (h.group(1), crown, band, crown - band,
       "" if crown >= band else " · 창이 띠 **안**이다. 그대로 그리면 R11-13 이 반려한다"))
PYB
)"

# 🔴 **코너 버그 파생 계약** (ADR-0314 §A-2 · 2026-09-11 ADR-0362 으로 재측정).
#    🔴 이 절은 2026-09-11 까지 **띠 루프 안에** 들어가 있었다 — 입력 줄마다 다시 돌아서
#    같은 판정을 두 번 찍었다. 그보다 나쁜 건 블록 높이를 **상수 95 로 박아 둔 것**이다:
#    2026-09-05 에 사용자가 글자를 키우자(5.1→6.4cqw) 실제 블록은 121px 이 됐고
#    `BUG_BOTTOM` 은 345 로 따라갔는데, 이 산식만 95 에 멈춰 **«CSS 는 300 인데 상수는
#    345»로 엿새 동안 빨간불**이었다. 계약을 지키라는 시험이 계약을 못 읽고 있었다.
#    👉 이제 높이도 **CSS 에서 읽어 계산한다**: 이름(line-height 1) + 간격 + 채널(1).
echo "▶ 파생 계약 — 코너 버그 (CSS → BUG_BOTTOM → 정수리 창) · ADR-0314 §A-2 · ADR-0362"
_bug_bottom=$(python3 -c "
import re
css=open('brand/reel-frame.css',encoding='utf-8').read()
css=re.sub(r'/\*.*?\*/','',css,flags=re.S)
blk=re.search(r'(?:^|\})\s*\.bug\s*\{([^}]*)\}',css,re.M).group(1)
def d(b,k):
    m=re.search(k+r'\s*:\s*([\d.]+)cqw',b); return float(m.group(1)) if m else None
def fs(sel):
    b=re.search(r'(?:^|\})\s*'+re.escape(sel)+r'\s*\{([^}]*)\}',css,re.M).group(1)
    return d(b,'font-size')
# 🔴 top 은 **cqw 도 % 도** 받는다 — % 는 세로(1920) 기준이다 (2026-09-11 · ADR-0362).
# 🔴 이 주석에 역따옴표를 쓰지 마라 — 이 블록은 python3 -c \"...\" 안이라 셸이
#    **명령으로 실행한다.** 2026-09-12 실측: «top» 이 그대로 실행돼 머지 게이트가
#    **40분 동안 멈춰 있었다**(top 은 인자 없이 부르면 안 끝난다). 같은 실수를
#    같은 날 render-reel-frames.sh 에서도 했다 — 그쪽은 «command not found» 라
#    지나갔고 여기는 **멈췄다.** 조용히 틀리는 것보다 멈추는 게 낫지만, 둘 다 사고다.
m=re.search(r'top\s*:\s*([\d.]+)(cqw|%)',blk)
top_px=float(m.group(1))*(10.8 if m.group(2)=='cqw' else 19.2)
gap=d(blk,'gap')
# 🔴 둘째 줄(편 제목)은 여러 줄이 될 수 있다 (2026-09-14). 줄 수는 CSS 의 --chan-lines 가
#    들고 있고 line-height 는 그 셀렉터에서 읽는다 — 산식에 상수를 박으면 2026-09-05 의
#    «상수 95» 사고가 재발한다(아래 주석).
# 🔴 이 주석에 역따옴표를 쓰지 마라 — 이 블록은 python3 -c 안이라 셸이 명령으로 실행한다.
#    2026-09-14 실측: --chan-lines 를 역따옴표로 감쌌더니 command not found 가 찍혔다.
#    파일 머리의 같은 경고를 읽고도 그대로 밟았다.
_ml=re.search(r'--chan-lines\s*:\s*([\d.]+)',blk); lines=float(_ml.group(1)) if _ml else 1.0
_cb=re.search(r'(?:^|\})\s*\.bug \.chan\s*\{([^}]*)\}',css,re.M).group(1)
_lh=re.search(r'line-height\s*:\s*([\d.]+)',_cb); lh=float(_lh.group(1)) if _lh else 1.0
_eb=re.search(r'(?:^|\})\s*\.bug \.ep\s*\{([^}]*)\}',css,re.M)
# 🔴 **회차는 이제 제 «줄»을 안 쓴다** (2026-09-23 밤 · 사장님 「ep 바로 옆에 제목」).
#    «.bugrow» 가 «회차 | (대사/뒤집는 줄)» 을 한 줄에 놓으므로 그 줄의 높이는 «.chan» 이
#    정한다. 옛 산식은 회차를 따로 한 줄로 세서 **40px 을 두 번 셌다.**
_ep = 0.0
if _eb and not re.search(r'(?:^|\})\s*\.bug \.bugrow\s*\{', css, re.M):
    _ef=d(_eb.group(1),'font-size') or 0.0
    _el=re.search(r'line-height\s*:\s*([\d.]+)',_eb.group(1))
    _ep=_ef*(float(_el.group(1)) if _el else 1.0)+gap
# 🔴 **판(«.prog»)은 글자만이 아니다** (2026-09-23 밤). 안쪽 여백과 테두리가 높이를 만든다 —
#    (역따옴표 금지 — 이 블록은 python3 -c "..." 안이라 셸이 명령으로 실행한다. 파일 머리의
#     같은 경고를 읽고도 또 밟았다: 2026-09-23 실측 «.prog: command not found».)
#    판을 1.2배로 키우면서 그 몫이 같이 자랐는데 산식이 글자만 세어 60px 이 모자랐다.
#    (그 차이를 «+80 여유» 로 덮으면 계약이 무뎌진다 — 여백을 세는 게 옳다.)
_pb=re.search(r'(?:^|\})\s*\.bug \.prog\s*\{([^}]*)\}',css,re.M).group(1)
_plh=re.search(r'line-height\s*:\s*([\d.]+)',_pb)
_ppad=re.search(r'padding\s*:\s*([\d.]+)cqw\s+[\d.]+cqw\s+([\d.]+)cqw',_pb)
_pbor=re.search(r'border\s*:\s*([\d.]+)cqw',_pb)
_prog=fs('.bug .prog')*(float(_plh.group(1)) if _plh else 1.0)
if _ppad: _prog+=float(_ppad.group(1))+float(_ppad.group(2))
if _pbor: _prog+=float(_pbor.group(1))*2
print(int(round(top_px+(_prog+gap+_ep+fs('.bug .chan')*lines*lh)*10.8)))")
_bug_const=$(python3 -c "
import re
print(re.search(r'^BUG_BOTTOM = (\d+)', open('scripts/check-render.py',encoding='utf-8').read(), re.M).group(1))")
# 🔴 **산식은 «바닥»이지 «정답»이 아니다** (2026-09-23). 판(`.prog`)은 안쪽 여백과
#    획(`-webkit-text-stroke`)이 있어서 글자 크기만으로는 높이를 못 센다 — 실측이 산식보다
#    40px 크다. ±8 로 묶으면 **상수를 실측보다 작게 잡도록 강제**하게 되고, 그러면 간판
#    아랫부분이 창 밖으로 흘러 R11-5 가 그걸 말풍선으로 센다(여덟 편이 그렇게 반려됐다).
#    👉 «산식 ≤ 상수 ≤ 산식+80». CSS 가 자라면 여전히 빨간불이 뜬다 — 그게 이 계약의 목적이다.
if [ "$_bug_const" -ge "$_bug_bottom" ] && [ "$_bug_const" -le $((_bug_bottom+80)) ]; then
  ok "버그 아랫변 — CSS 산식(top + 이름+간격+EP+간격+채널) = ${_bug_bottom}px ≤ BUG_BOTTOM=${_bug_const} ≤ +80"
else
  bad "버그 아랫변 — CSS 산식은 ${_bug_bottom}px 인데 BUG_BOTTOM=${_bug_const} — 짝을 다시 재라 (상수는 산식 이상 +80 이내)"
fi
_bhead=$(python3 -c "
import re
print(re.search(r'^BUG_HEAD_TOP_PCT = \"([\d.]+)\"', open('scripts/scene-prompt.py',encoding='utf-8').read(), re.M).group(1))")
_bhead_px=$(python3 -c "print(int(round(float('$_bhead')/100*1920)))")
if [ "$_bhead_px" -ge "$_bug_const" ]; then
  ok "정수리 창 — BUG_HEAD_TOP_PCT=${_bhead}% = y${_bhead_px} ≥ 버그 아랫변 y${_bug_const}"
else
  bad "정수리 창 — y${_bhead_px} 가 버그 아랫변 y${_bug_const} 위다 — 표지가 머리를 덮는다"
fi

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
