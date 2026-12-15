#!/usr/bin/env bash
# reverse-ref.py 동작 검증
#
# 🔴 여기서 재는 건 «셀 수 있는 것»뿐이다 — 컷/장 개수, 참여율, 교차 변환 산수.
#    훅 유형·North Star 판정은 뜻을 읽어야 하므로 스크립트가 «빈 칸»만 찍는지 본다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qE "$3"; then echo "  ✗ $1 — 있으면 안 되는 게 있다"; FAIL=1; else echo "  ✓ $1"; fi; }

# ── 픽스처 A: 캐러셀 10장 ───────────────────────────────────────────────────
mkdir -p "$TMP/carousel"
cat > "$TMP/carousel/meta.json" <<'JSON'
{"shortcode":"RefPost0006","url":"https://www.instagram.com/p/RefPost0006/",
 "platform":"instagram","kind":"carousel","account":"benchmark_l","account_name":"벤치마크 계정 표시명",
 "posted":"2026-07-16",
 "caption":"아직 관계에 서툰 우리 아이들은 거절을 나쁜 행동이라고 오해하기도 합니다. 하지만 싫을 때 분명하게 거절해야 자신을 지킬 수 있습니다. 우리 아이는 어떤가요? 🙂",
 "likes":246,"comments":5,
 "engagement":0.0203,"media_count":10,"fetched":"2026-08-23"}
JSON

# ── 픽스처 B: 릴스 4컷 ──────────────────────────────────────────────────────
mkdir -p "$TMP/reel"
cat > "$TMP/reel/meta.json" <<'JSON'
{"shortcode":"RefPost0022","url":"https://www.instagram.com/reel/RefPost0022/",
 "platform":"instagram","kind":"video","account":"benchmark_l","account_name":"벤치마크 계정 표시명",
 "posted":"2026-08-01","caption":"훅 한 줄","likes":1200,"comments":84,
 "engagement":0.07,"media_count":1,"fetched":"2026-08-23","duration":149.73,
 "width":1080,"height":1920}
JSON
cat > "$TMP/reel/report.txt" <<'TXT'
# 릴스 분석 — reel

길이      : 149.733333s
해상도    : 1080x1920
컷 수     : 4 (장면 전환 임계 0.30)
컷 밀도    : 0.027 컷/초  (초당 시각 변화량)
TXT

r() { python3 scripts/reverse-ref.py "$1" --target "$2" >/dev/null && cat "$1/analysis.md"; }

echo "── 캐러셀 10장 → 카드뉴스 (직결)"
OUT="$(r "$TMP/carousel" cardnews)"
t "원본 수치"              "$OUT" '246'
t "참여율 표기"            "$OUT" '0\.0203'
t "장 10 인식"             "$OUT" '10'
t "직결이라 변환 없음"      "$OUT" '(직결|그대로)'

echo "── 캐러셀 10장 → 릴스 (펴기: 본문 8 → 목표 8컷, 병합 1)"
OUT="$(r "$TMP/carousel" reel)"
t "펴기라고 적는다"         "$OUT" '펴기'
t "목표 8컷"               "$OUT" '8컷'
t "병합 1건"               "$OUT" '병합.*1'

echo "── 릴스 4컷 → 릴스 (직결)"
OUT="$(r "$TMP/reel" reel)"
t "컷 수 4"                "$OUT" '4'
t "컷 밀도"                "$OUT" '0\.027'
t "우리 기준선 대조"        "$OUT" '0\.309'

echo "── 릴스 4컷 → 카드뉴스 (접기: 본문 3 → 목표 5, 분할 2)"
OUT="$(r "$TMP/reel" cardnews)"
t "접기라고 적는다"         "$OUT" '접기'
t "분할 2건"               "$OUT" '분할.*2'
t "1장·8장 고정 명시"       "$OUT" '1장'

echo "── 🔴 못 재는 건 판정하지 않는다"
OUT="$(r "$TMP/carousel" cardnews)"
t "훅 유형은 빈 칸"         "$OUT" '훅 유형.*(미판정|_+|채울)'
t "North Star 빈 칸"       "$OUT" 'North Star.*(미판정|_+|채울)'
t "참여율 판정 보류 명시"    "$OUT" '적기만 하고 판정하지 않는다'
t "터진 것만 넣는다는 전제"   "$OUT" '터진 것'

echo "── 말투 — 형태 지표 (사용자 확정: 글 톤까지 이식한다)"
OUT="$(r "$TMP/carousel" cardnews)"
t "문장 수를 센다"          "$OUT" '문장 \*\*4개\*\*'
t "종결어미 분포"           "$OUT" '합니다체 2'
t "질문 문장 1개"           "$OUT" '질문 문장 1개'
t "이모지 1개"              "$OUT" '이모지 1개'
t "호칭 잡아냄"             "$OUT" '우리 아이'
t "🔴 합니다체 우세로 잡는다" "$OUT" '합니다체.*우세다'
t "🔴 어미 이식 금지라고 말한다" "$OUT" '어미는 이식하지 않는다'
t "절대룰 1 이 이긴다"       "$OUT" '절대룰 1'
t "대사는 그림에서 읽으라고 한다" "$OUT" 'subs-.*png'

echo "── 🔴 표 칸에 든 «|» 가 표를 쪼개지 않는다 (계정 표시명에 실제로 있었다)"
mkdir -p "$TMP/pipe"
python3 - "$TMP/pipe/meta.json" <<'PY'
import json, sys
json.dump({"shortcode":"PIPE","url":"https://www.instagram.com/p/PIPE/","platform":"instagram",
 "kind":"carousel","account":"benchmark_l","account_name":"벤치마크 계정 표시명 | 육아 정보 계정",
 "posted":"2026-07-16","caption":"짧아요.","likes":10,"comments":1,"engagement":0.1,
 "media_count":8,"fetched":"2026-08-23"}, open(sys.argv[1],"w"), ensure_ascii=False)
PY
OUT="$(r "$TMP/pipe" cardnews)"
t "표시명의 | 가 이스케이프됐다" "$OUT" '벤치마크 계정 표시명 \\\| 육아 정보'
# 표 구분자로 «살아있는» | 만 센다 — 마크다운 렌더러가 칸을 가르는 것과 같은 기준이다.
# 계정 줄은 `| 계정 | @acc (…) |` 이므로 살아있는 | 가 정확히 3개여야 한다.
t "계정 줄의 살아있는 | 는 3개" \
  "$(python3 -c "
import re,sys
row=[l for l in sys.stdin.read().splitlines() if l.startswith('| 계정 ')][0]
print(len(re.findall(r'(?<!\\\\)\|', row)))
" <<< "$OUT")" '^3$'

echo "── 🔴 해요체가 아니면 어미를 이식하지 않는다 (명사형 우세도 포함)"
mkdir -p "$TMP/nouny"
python3 - "$TMP/nouny/meta.json" <<'PY'
import json, sys
json.dump({"shortcode":"NOUN","url":"https://www.instagram.com/p/NOUN/","platform":"instagram",
 "kind":"carousel","account":"acc","account_name":"acc","posted":"2026-07-16",
 "caption":"육아 정보. 발달 단계. 놀이 방법. 우리 아이 관찰.",
 "likes":10,"comments":1,"engagement":0.1,"media_count":8,"fetched":"2026-08-23"}, open(sys.argv[1],"w"), ensure_ascii=False)
PY
OUT="$(r "$TMP/nouny" cardnews)"
t "명사형 우세로 잡는다"        "$OUT" '명사형'
t "어미 이식 금지라고 말한다"    "$OUT" '어미는 이식하지 않는다'
tn "«규격과 맞는다»고 말하지 않는다" "$OUT" '어미가 우리 규격\(해요체\)과 맞는다'

echo "── 판정란에 대사·기획이 있다"
t "훅 문형 뼈대 칸"         "$OUT" '훅 문형 뼈대'
t "기획 각도 칸"            "$OUT" '기획 각도'
t "대사 리듬 칸"            "$OUT" '대사 리듬'

echo "── 🔴 댓글 본문이 리포트에 새지 않는다"
tn "댓글 본문 없음"         "$OUT" '(comment_text|top_comments|댓글 본문:)'

echo "── 인자 계약"
OUT="$(python3 scripts/reverse-ref.py "$TMP/없는폴더" --target reel 2>&1 || true)"
t "없는 폴더면 실패"        "$OUT" 'meta.json'

echo
[ $FAIL -eq 0 ] && echo "✅ reverse-ref.py 전부 통과" || echo "❌ 실패 있음"
exit $FAIL
