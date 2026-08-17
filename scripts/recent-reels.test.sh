#!/usr/bin/env bash
# recent-reels.py 동작 검증 — 실행 기반
#
# 회귀 1순위: 이 스크립트가 생긴 이유는 make-reel Phase 1 이 `data/log.jsonl` 을
# 읽고 있었기 때문이다. 릴스는 게시 0편이라 그 파일에 type:"reel" 줄이 없어서
# 다양성 판정이 **빈 결과 위에서 통과**했다 (재고 3편의 theme 가 전부 «가족»).
# 그러므로 이 테스트가 지켜야 하는 것은 둘: ①로그가 아니라 재고 폴더를 읽는가
# ②축이 전부 같으면 조용히 넘어가지 않는가.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# 픽스처 — 레포 루트 흉내(output/drafts, output/approved). --root 로 격리한다.
sb() { # sb <base> <slug> <pillar> <theme> <format>
  mkdir -p "$TMP/output/$1/$2"
  cat > "$TMP/output/$1/$2/storyboard.json" <<JSON
{"meta":{"pillar":"$3","theme":"$4","format":"$5","casting":"밀리","ask":"질문 $2?"}}
JSON
}

echo "── 재고 폴더를 읽는다 (로그가 아니라)"
sb drafts 2026-08-01-a "P1" "밤" "F1"
sb drafts 2026-08-02-b "P2" "가족" "F3"
OUT="$(python3 scripts/recent-reels.py --root "$TMP" 2>&1)"
t "재고 2편을 찾는다" "$OUT" "2026-08-02-b"
t "기둥을 뽑는다" "$OUT" "P2"
t "형식을 뽑는다" "$OUT" "F3"

echo "── approved/ 도 이력이다 (승인됐다고 사라지면 안 된다)"
sb approved 2026-08-03-c "P3" "자연" "F2"
OUT="$(python3 scripts/recent-reels.py --root "$TMP" 2>&1)"
t "approved 편도 센다" "$OUT" "2026-08-03-c"

echo "── _archive/ 는 안 읽는다 (format_history 와 같은 판단)"
sb _archive 2026-08-04-d "P6" "마법" "F1"
OUT="$(python3 scripts/recent-reels.py --root "$TMP" -n 0 2>&1)"
t "치운 편은 로테이션 창에서 빠진다" "$(echo "$OUT" | grep -c '2026-08-04-d')" "^0$"

echo "── 이름순 = 시간순, 최근 n편"
OUT="$(python3 scripts/recent-reels.py --root "$TMP" -n 1 2>&1)"
t "-n 1 은 가장 최근 1편만" "$(echo "$OUT" | grep -cE '^2026-')" "^1$"
t "그 1편은 가장 늦은 날짜다" "$OUT" "2026-08-03-c"

echo "── 🔴 축이 전부 같으면 경고한다 (이 스크립트의 존재 이유)"
TMP2="$(mktemp -d)"; trap 'rm -rf "$TMP" "$TMP2"' EXIT
mkdir -p "$TMP2/output/approved"
for s in 2026-08-01-x 2026-08-02-y 2026-08-03-z; do
  mkdir -p "$TMP2/output/drafts/$s"
  cat > "$TMP2/output/drafts/$s/storyboard.json" <<JSON
{"meta":{"pillar":"P2","theme":"가족","format":"F3","casting":"밀리","ask":"q $s?"}}
JSON
done
ERR="$(python3 scripts/recent-reels.py --root "$TMP2" 2>&1 >/dev/null)"
t "theme 가 전부 같으면 경고" "$ERR" "theme 가 전부 '가족'"
t "pillar 가 전부 같아도 경고" "$ERR" "pillar 가 전부 'P2'"
ERR2="$(python3 scripts/recent-reels.py --root "$TMP2" --axis theme 2>&1 >/dev/null)"
t "--axis 에서도 경고한다" "$ERR2" "축을 바꿔라"
OUT2="$(python3 scripts/recent-reels.py --root "$TMP2" --axis theme 2>/dev/null)"
t "--axis 는 값만 낸다" "$(echo "$OUT2" | sort -u | tr -d ' \n')" "^가족$"

echo "── 빈 재고·깨진 파일에도 안 죽는다"
EMPTY="$(mktemp -d)"
OUT="$(python3 scripts/recent-reels.py --root "$EMPTY" 2>&1)"; RC=$?
t "재고가 비면 안내하고 정상 종료" "$RC" "^0$"
t "빈 재고 안내가 나온다" "$OUT" "최근 릴스 없음"
mkdir -p "$TMP2/output/drafts/2026-08-04-broken"
echo '{이건 JSON이 아니다' > "$TMP2/output/drafts/2026-08-04-broken/storyboard.json"
OUT="$(python3 scripts/recent-reels.py --root "$TMP2" 2>&1)"; RC=$?
t "깨진 storyboard 한 편이 전체를 죽이지 않는다" "$RC" "^0$"
rm -rf "$EMPTY"

if [ "$FAIL" = 0 ]; then echo "✅ recent-reels 전부 통과"; else echo "❌ 실패 있음"; fi
exit "$FAIL"
