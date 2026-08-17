#!/usr/bin/env bash
# make-srt.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

mk() { # mk <이름> <파이썬 cuts 표현식>
  local d="$TMP/$1"; mkdir -p "$d"
  python3 - "$d" "$2" <<'PY'
import json, sys
json.dump({"meta": {}, "cuts": eval(sys.argv[2]),
           "cta": {"sec": 5, "img": "cta.png"}},
          open(f"{sys.argv[1]}/storyboard.json", "w", encoding="utf-8"), ensure_ascii=False)
PY
  echo "$d"
}
srt() { python3 scripts/make-srt.py "$1" --stdout 2>&1; }

echo "▶ make-srt.py"

# 한 컷에 자막 하나 — 컷 시간을 통째로 쓴다
D="$(mk one '[{"sec":3,"vo":["첫 줄"]}]')"
t "타임코드 형식"        "$(srt "$D")" "00:00:00,000 --> 00:00:03,000"
t "자막 문구가 그대로"    "$(srt "$D")" "첫 줄"
t "번호가 1부터"         "$(srt "$D")" "^1$"

# 🔴 한 컷에 자막 셋 — compose-reel 과 같은 규칙으로 **균등 분할**한다
D="$(mk three '[{"sec":6,"vo":["가","나","다"]}]')"
t "3분할 첫 장 0~2초"    "$(srt "$D")" "00:00:00,000 --> 00:00:02,000"
t "3분할 둘째 2~4초"     "$(srt "$D")" "00:00:02,000 --> 00:00:04,000"
t "3분할 셋째 4~6초"     "$(srt "$D")" "00:00:04,000 --> 00:00:06,000"

# 컷이 이어지면 시각이 누적된다
D="$(mk seq '[{"sec":2,"vo":["앞"]},{"sec":3,"vo":["뒤"]}]')"
t "둘째 컷이 2초에 시작"  "$(srt "$D")" "00:00:02,000 --> 00:00:05,000"

# 자막 없는 컷은 건너뛰되 **시간은 흘러야** 한다 — 안 그러면 뒤 자막이 통째로 당겨진다
D="$(mk gap '[{"sec":2,"vo":[]},{"sec":2,"vo":["뒤"]}]')"
t "자막 없는 컷도 시간을 먹는다" "$(srt "$D")" "00:00:02,000 --> 00:00:04,000"

# CTA 엔드카드는 자막이 아니다 (이야기 밖 프레임)
D="$(mk cta '[{"sec":2,"vo":["끝"]}]')"
t "CTA는 SRT에 안 들어간다" "$(srt "$D" | grep -c '00:00:02,000 -->')" "^0$"

# 옛 대사 스키마 호환 — {text:…} 도 읽는다
D="$(mk legacy '[{"sec":2,"vo":[{"speaker":"child","text":"옛 스키마"}]}]')"
t "옛 {text:…} 스키마도 읽는다" "$(srt "$D")" "옛 스키마"

# 실패 경로
t "자막이 하나도 없으면 오류" "$(srt "$(mk none '[{"sec":2,"vo":[]}]')")" "자막이 하나도 없다"
t "없는 폴더는 오류"         "$(python3 scripts/make-srt.py "$TMP/없음" 2>&1)" "storyboard.json 없음"

# 파일 출력
D="$(mk file '[{"sec":2,"vo":["파일로"]}]')"
python3 scripts/make-srt.py "$D" >/dev/null 2>&1
t "reel.srt 파일이 생긴다"   "$([ -f "$D/reel.srt" ] && echo ok)" "^ok$"
# CapCut 은 BOM 이 붙으면 첫 자막 번호를 못 읽는다 — 첫 바이트가 EF(BOM) 가 아니어야 한다
t "BOM 없는 UTF-8"          "$(head -c 1 "$D/reel.srt" | xxd -p)" "^31$"   # '1' = 0x31

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
