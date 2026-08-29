#!/usr/bin/env bash
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mkdir -p "$TMP/output/en/편" "$TMP/output/drafts/편"
mkc() { python3 - "$1" "$2" <<'PY'
import json, sys
json.dump({"meta": {"lang": sys.argv[2]}, "cuts": [], "cta": {}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
  printf 'caption' > "$1/caption.txt"; : > "$1/reel.mp4"; }
mkc "$TMP/output/en/편" en
mkc "$TMP/output/drafts/편" ko

run() { LT_IGNORE_ENV_FILE=1 "$@" 2>&1; }
echo "▶ publish-buffer 언어 가드"

t "영문 폴더인데 EN 채널이 없으면 거절" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID_EN"
t "영문 폴더 + EN 채널이면 그 채널을 쓴다" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "ch_en"
# 🔴 폴더와 meta.lang 이 어긋나면 «영문 폴더에 든 한국어 대본»이다 — 둘 중 하나만 보면 못 잡는다
mkc "$TMP/output/en/편" ko
t "폴더는 en 인데 대본이 ko 면 거절" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "언어가 어긋"
mkc "$TMP/output/drafts/편" en
t "폴더는 ko 인데 대본이 en 이면 거절" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "언어가 어긋"
# 🔴 한국어 경로는 회귀 0 — 지금 동작 그대로다
mkc "$TMP/output/drafts/편" ko
t "한국어 폴더는 지금 그대로 돈다" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "ch_ko"
t "dry-run 이 언어를 찍는다" \
  "$(BUFFER_CHANNEL_ID=ch_ko run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "언어 ko"

# 🔴 F1 (심판 재현, 2026-08-29): `BUFFER_CHANNEL_ID` 는 docs/AUTOMATION.md 가 «한국
#    채널 고정용»으로 안내한다 — 즉 실 .env 에 이미 들어있을 값이다. 그게 en 경로로
#    새면 이 태스크가 막으려던 사고가 가드를 넣은 뒤에도 그대로 난다. 위 6개 단언은
#    전부 `BUFFER_CHANNEL_ID_EN` 을 명시해서 «BUFFER_CHANNEL_ID 만 있을 때»를
#    한 번도 안 봤다 — 그래서 F1 을 못 잡았다. 아래는 그 결함이 사는 조건을 만든다.
echo "▶ 채널 출처 구분 (F1 재발 방지)"
mkc "$TMP/output/en/편" en   # 위 mismatch 테스트가 남긴 ko 를 되돌린다

t "BUFFER_CHANNEL_ID 만 있어도(EN 아님) en 폴더면 거절" \
  "$(BUFFER_CHANNEL_ID=ch_ko_env run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID_EN"
t "그 거절 메시지가 BUFFER_CHANNEL_ID 를 이름으로 짚는다" \
  "$(BUFFER_CHANNEL_ID=ch_ko_env run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID 는 한국"
t "채널이 아예 없어도 en 폴더면 거절" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)" "BUFFER_CHANNEL_ID_EN"
t "--channel 명시는 en 에서도 통한다(환경변수 없이)" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/en/편" --channel ch_explicit --dry-run)" "ch_explicit"
t "BUFFER_CHANNEL_ID_EN 만 있어도 ko 폴더는 그걸 안 집는다" \
  "$(BUFFER_CHANNEL_ID_EN=ch_en_only run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "DRY_RUN_CHANNEL"

echo "▶ meta.lang 오타 (F3)"
python3 - "$TMP/output/en/편" <<'PY'
import json, sys
json.dump({"meta": {"lang": "kr"}, "cuts": [], "cta": {}},
          open(sys.argv[1] + "/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
OUT="$(BUFFER_CHANNEL_ID_EN=ch_en run ./scripts/publish-buffer.sh "$TMP/output/en/편" --dry-run)"
t "meta.lang 오타는 트레이스백이 아니라 스크립트 에러로 잡는다" "$OUT" "meta\.lang"
t "파이썬 트레이스백이 안 새어 나간다" \
  "$(echo "$OUT" | grep -c 'Traceback (most recent call last)')" "^0$"
mkc "$TMP/output/en/편" en   # 다음 실행을 위해 되돌린다

# 🔴 F4 (심판 지적, 2026-08-29): F1 이 en 쪽 «첫 인스타 채널 폴백»을 막았는데, ko 쪽
#    자동조회(publish-buffer.sh:236 부근)는 아직 `[.data.channels[]|select(instagram)][0]`
#    다 — 인스타 계정이 둘이 되면 그 «첫 번째»가 영문 계정일 수 있다. 거울상 사고다.
#    실 Buffer API 를 안 부르고 응답을 주입하는 시험 전용 손잡이 `LT_FAKE_CHANNELS`
#    (JSON 배열)로 0개·1개·2개 세 경우를 본다. ko 폴더 + 채널 미지정이어야 이 블록을 탄다.
echo "▶ ko 채널 자동조회 — 계정 수 (F4)"
IG1='[{"id":"ig_only","name":"ig","displayName":"우리집","service":"instagram","isQueuePaused":false}]'
IG0='[{"id":"fb_only","name":"fb","displayName":"페북","service":"facebook","isQueuePaused":false}]'
IG2='[{"id":"ig_ko","name":"ig","displayName":"한국","service":"instagram","isQueuePaused":false},
      {"id":"ig_en","name":"ig","displayName":"영문","service":"instagram","isQueuePaused":false}]'

t "인스타 0개 — 기존 거절 그대로" \
  "$(LT_FAKE_CHANNELS="$IG0" run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "인스타 채널을 못 찾았습니다"
t "인스타 1개 — 회귀 0, 그대로 집는다" \
  "$(LT_FAKE_CHANNELS="$IG1" run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "ig_only"
t "인스타 2개 — 첫 번째를 안 집고 거절한다" \
  "$(LT_FAKE_CHANNELS="$IG2" run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "2개라 자동으로 못 고릅니다"
OUT2="$(LT_FAKE_CHANNELS="$IG2" run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)"
t "2개 거절 메시지가 둘 다 나열한다 (한국)" "$OUT2" "한국 → ig_ko"
t "2개 거절 메시지가 둘 다 나열한다 (영문)" "$OUT2" "영문 → ig_en"
t "시험 손잡이를 탔다는 걸 사람이 본다" "$OUT2" "LT_FAKE_CHANNELS 로 채널 목록을 주입"
t "LT_FAKE_CHANNELS 없으면 이 손잡이는 안 켜진다(일반 dry-run 은 DRY_RUN_CHANNEL)" \
  "$(run ./scripts/publish-buffer.sh "$TMP/output/drafts/편" --dry-run)" "DRY_RUN_CHANNEL"

# 🔴 F4 후속(심판 지적, 2026-08-29): 안내 한 줄만으로는 방어선이 못 된다 — 시험
#    손잡이가 실전(--dry-run 없음)에 켜져 있으면 **거절**해야 한다(조용히 무시하면
#    사람이 시험한 줄 알고 실전을 돌린 게 된다). BUFFER_API_KEY 를 일부러 안 줘서,
#    이 거절이 진짜 API 호출(R2·Buffer 어느 쪽도) 전에 난다는 걸 같이 확인한다 —
#    키가 없는데도 "키가 없다"(exit 2)가 아니라 이 거절(exit 1)이 먼저 뜨면
#    호출 전 배치가 맞다는 뜻이다.
echo "▶ LT_FAKE_CHANNELS 실전 차단 (F4 후속)"
OUT3="$(LT_FAKE_CHANNELS="$IG1" run ./scripts/publish-buffer.sh "$TMP/output/drafts/편")"; RC3=$?
t "DRY=0 + LT_FAKE_CHANNELS → 실행 자체를 거절한다" "$OUT3" "실전 실행에 켜져"
[ "$RC3" -ne 0 ] && echo "  ✓ 실패 코드로 끝난다" || { echo "  ✗ 거절인데 exit 0"; FAIL=1; }
# grep -E(ERE)는 부정 전방탐색이 없어 t() 로는 «안 들어있다»를 못 본다 — 직접 판정한다
if echo "$OUT3" | grep -q "BUFFER_API_KEY"; then
  echo "  ✗ 거절 사유에 BUFFER_API_KEY 가 섞여 있다(API 호출 전 배치가 아닐 수 있음) — 받음: '$OUT3'"; FAIL=1
else
  echo "  ✓ 거절 사유가 BUFFER_API_KEY 없음이 아니라 시험 손잡이다(API 호출 전 배치 확인)"
fi

[ "$FAIL" -eq 0 ] && echo "✅ buffer 언어 가드" || echo "❌ buffer 언어 가드"
exit "$FAIL"
