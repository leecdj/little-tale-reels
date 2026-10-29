#!/usr/bin/env bash
# collect-hook-material.sh 짝 시험 — 원천 하나가 죽어도 월요 아침이 끝까지 간다 (ADR-0755 D5 · P5 Task 3 · 스펙 E9). 네트워크 0.
# 🔴 왜: 네이버 키가 만료되면(2027-06-30) 그 아침 첫마디 6개가 아예 안 선다 — 원천별 실패는 missing 에 적고 종료 0 이어야 한다.
#    수집기는 LT_HM_NAVER_CMD · LT_HM_YT_CMD 로 갈아끼운다(시험 전용 이음새 · 실제 명령과 같은 인자를 받는다).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
R="$(mktemp -d "${TMPDIR:-/tmp}/lt-hm-test-$$-XXXXXX")"
trap 'rm -rf "$R"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }
LONG="$(python3 -c "print('가' * 300)")"
# 가짜 YouTube 수집기 — --out 뒤의 폴더에 오늘자 댓글 파일 하나를 쓴다(진짜 collect-comments.sh 의 꼴)
cat > "$R/fake-yt.sh" <<'SH'
#!/usr/bin/env bash
OUT=""; while [ $# -gt 0 ]; do case "$1" in --out) OUT="$2"; shift 2;; *) shift;; esac; done
mkdir -p "$OUT"; cat > "$OUT/2026-11-02-vid123.json" <<JSON
{"snap_date":"2026-11-02","video_id":"vid123","comments":[{"comment_id":"c1","author":"a","text":"우리 애도 아빠 죽어 라고 해요 ㅠㅠ","likes":12,"published":"2026-10-30T01:00:00Z","replies":0},
 {"comment_id":"c2","author":"b","text":"$LONG_TEXT","likes":3,"published":"2026-10-29T01:00:00Z","replies":1}]}
JSON
SH
sed -i '' "s/\$LONG_TEXT/$LONG/" "$R/fake-yt.sh"; chmod +x "$R/fake-yt.sh"
# 가짜 네이버 수집기 — 성공판: --type 과 --out 을 읽어 그 꼴로 쓴다 · 실패판은 `false`
cat > "$R/fake-naver.sh" <<'SH'
#!/usr/bin/env bash
OUT=""; TYPE=""; while [ $# -gt 0 ]; do case "$1" in --out) OUT="$2"; shift 2;; --type) TYPE="$2"; shift 2;; *) shift;; esac; done
mkdir -p "$OUT"; printf '[{"title":"5살 아이가 자꾸 죽어 라고 해요","link":"https://kin.naver.com/q/1","description":"화나면 아빠 죽어 라고 하는데 어떻게 해야 할까요","source":"지식iN","postdate":null}]' > "$OUT/2026-11-02-$TYPE-센말.json"
SH
chmod +x "$R/fake-naver.sh"
printf '[{"src":"reddit","text":"My 5yo says I hate you daily","url":"https://reddit.com/r/Parenting/1"}]' > "$R/reddit.json"

# ① 네이버가 죽어도 종료 0 · missing 둘 · youtube 는 있다 · 200자 자름 · --merge 가 reddit 을 덧쓴다
EC=0; LT_HM_NAVER_CMD=false LT_HM_YT_CMD="$R/fake-yt.sh" bash "$HERE/collect-hook-material.sh" 2026-11-02 --keywords "센 말,동생" --out "$R/m.json" --merge "$R/reddit.json" >"$R/o1.txt" 2>&1 || EC=$?
[ -f "$R/m.json" ] || { echo "❌ 실행 실패(종료 $EC):"; cat "$R/o1.txt"; exit 1; }
OUT="$(python3 - "$R/m.json" <<'PY'
import json, sys
m = json.load(open(sys.argv[1], encoding="utf-8"))
print("HEAD", m["week"], bool(m.get("collected_at")), sorted(m["sources"].keys()), m["missing"])
yt = m["sources"]["youtube_comments"]
print("YT", len(yt), yt[0]["src"], yt[0]["text"], yt[0]["url"], max(len(i["text"]) for i in yt), yt[0]["at"])
print("REDDIT", len(m["sources"]["reddit"]), m["sources"]["reddit"][0]["text"], m["sources"]["naver_kin"], m["keywords"])
PY
)"
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "① 머리 — week · collected_at · 원천 넷(IG 없음) · 네이버 둘이 missing · 종료 0" "$(g HEAD) $EC" "2026-11-02 True ['naver_cafe', 'naver_kin', 'reddit', 'youtube_comments'] ['naver_kin', 'naver_cafe'] 0"
t "① youtube 항목 — src · text · url 은 영상 · 200자에서 잘림 · at · 좋아요 순" "$(g YT)" "2 youtube_comments 우리 애도 아빠 죽어 라고 해요 ㅠㅠ https://youtu.be/vid123 200 2026-10-30T01:00:00Z"
t "① --merge 가 sources.reddit 을 채운다 · 죽은 원천은 [] · 키워드가 남는다" "$(g REDDIT)" "1 My 5yo says I hate you daily [] ['센 말', '동생']"
# ② 전부 성공 — 네이버 kin·cafe 항목 · missing 비어 있음 · 유튜브가 죽으면 그 이름만
EC=0; LT_HM_NAVER_CMD="$R/fake-naver.sh" LT_HM_YT_CMD=false bash "$HERE/collect-hook-material.sh" 2026-11-02 --keywords "센 말" --out "$R/m2.json" >"$R/o2.txt" 2>&1 || EC=$?
t "② 네이버 kin·cafe 항목(제목 — 요약 · url · src) · 유튜브만 missing · 종료 0" "$(python3 -c "
import json,sys;m=json.load(open(sys.argv[1]));k=m['sources']['naver_kin'];print(len(k),len(m['sources']['naver_cafe']),k[0]['src'],k[0]['text'],k[0]['url'],m['missing'])" "$R/m2.json") $EC" "1 1 naver_kin 5살 아이가 자꾸 죽어 라고 해요 — 화나면 아빠 죽어 라고 하는데 어떻게 해야 할까요 https://kin.naver.com/q/1 ['youtube_comments'] 0"
# ③ --dry-run 은 파일을 안 쓴다 · 키워드 없음은 종료 2 · 스크립트에 인스타 원천이 없다(ADR-0045 §3 · D5)
EC3=0; bash "$HERE/collect-hook-material.sh" 2026-11-02 --keywords "센 말" --out "$R/m3.json" --dry-run >"$R/o3.txt" 2>&1 || EC3=$?
EC4=0; bash "$HERE/collect-hook-material.sh" 2026-11-02 --out "$R/m4.json" >"$R/o4.txt" 2>&1 || EC4=$?
t "③ dry-run 종료 0 + 파일 없음 · 키워드 없음 종료 2 · instagram.com 0건" "$EC3 $([ -f "$R/m3.json" ] && echo yes || echo no) $EC4 $(grep -c 'instagram.com' "$HERE/collect-hook-material.sh" || true)" "0 no 2 0"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
