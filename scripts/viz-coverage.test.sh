#!/usr/bin/env bash
# viz-coverage.py 동작 검증 — 실행 기반
#
# 회귀 1순위: 원본 parse_topics()는 `## P<n>` 을 만나야만 기둥을 바꾸고, 그 외 `##`
# 헤딩에서는 cur 을 놓지 않는다. 그래서 `## 진행 상황` 표가 마지막 기둥(P6)에
# 흡수됐다 (2026-08-06 실측: 서브토픽 35로 셈, 실제 31).
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

cat > "$TMP/TOPICS.md" <<'MD'
# TOPICS

## P1. 상상력·창작

| 서브토픽 | 앵글 예시 |
|---------|----------|
| 이야기 만들기 | a |
| 질문의 힘 | b |

## P2. 정서·공감

| 서브토픽 | 앵글 예시 |
|---------|----------|
| 불안·두려움 | c |

## 진행 상황
| 기둥 | 제작 완료 |
|------|----------|
| P3 읽기 | 반복 읽기 |
MD

cat > "$TMP/log.jsonl" <<'JSONL'
{"date":"2026-08-01","pillar":"P1","subtopic":"이야기 만들기","title":"x"}
{"date":"2026-08-02","pillar":"P1","subtopic":"이야기 만들기","title":"y"}
JSONL

OUT="$(python3 scripts/viz-coverage.py --topics "$TMP/TOPICS.md" --log "$TMP/log.jsonl" --out "$TMP/cov.svg" 2>&1)"

t "기둥 밖 섹션 표를 흡수하지 않는다 (서브토픽 3개)" "$OUT" "서브토픽 3"
t "제작된 칸 1개"                                      "$OUT" "제작된 칸 1"
t "공백 2개"                                           "$OUT" "공백 2"
t "SVG 파일이 생겼다"                                  "$(test -s "$TMP/cov.svg" && echo yes)" "yes"
t "같은 칸 2편은 진한 색(c2)으로 칠해진다"             "$(grep -c '#2a78d6' "$TMP/cov.svg")" "^[1-9]"

# --list-gaps: 같은 판정을 에이전트가 읽는 텍스트로 낸다 (그림은 사람용)
GAPS="$(python3 scripts/viz-coverage.py --topics "$TMP/TOPICS.md" --log "$TMP/log.jsonl" --list-gaps 2>/dev/null)"
t "--list-gaps 가 빈 칸을 낸다"          "$GAPS" "질문의 힘"
t "--list-gaps 에 제작된 칸은 안 나온다" "$(echo "$GAPS" | grep -c '이야기 만들기')" "^0$"
t "--list-gaps 는 SVG를 만들지 않는다"   "$(test -f "$TMP/gapsonly.svg" && echo yes || echo no)" "^no$"

# 로그에만 있고 지도에 없는 항목은 경고로 드러나야 한다 (조용히 사라지면 안 된다)
echo '{"date":"2026-08-03","pillar":"P9","subtopic":"없는것","title":"z"}' >> "$TMP/log.jsonl"
OUT2="$(python3 scripts/viz-coverage.py --topics "$TMP/TOPICS.md" --log "$TMP/log.jsonl" --out "$TMP/cov2.svg" 2>&1)"
t "지도에 없는 로그 항목을 경고한다" "$OUT2" "TOPICS에 없음"

echo
[ $FAIL -eq 0 ] && echo "✅ viz-coverage 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
