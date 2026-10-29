#!/usr/bin/env bash
# collect-hook-material.sh — 월요일 첫마디 «재료» 수집 (ADR-0755 D5 · P5 Task 3 · 2026-10-29)
#
# 왜: 첫마디 후보(`mkt_hooks`)는 부모가 실제로 듣는 말에서 나와야 한다. 재료는 공식 경로 셋 —
#   네이버 검색 오픈 API(지식iN·카페 **스니펫**) · YouTube 댓글 API · Reddit(트랙 C · trend-scout 가 따로 받아 `--merge`).
# 🔴 인스타 댓글 본문 원천은 **없다** — ADR-0045 §3(받을 수 있어도 담지 않는다) + 토큰 부재(USER-TASKS P5). 넣으려면 ADR 이 먼저다.
# 🔴 원천 하나가 죽어도 종료 0 — `missing` 에 이름을 적고 나머지로 간다(스펙 E9). 네이버 키 만료(2027-06-30)가 월요 아침을 멈추면 안 된다.
# 🔴 스니펫·질문만 담는다. 본문 크롤링은 없다(절대룰 4). 항목 text 는 200자에서 자른다.
#
# 사용법:
#   ./scripts/collect-hook-material.sh <week(월요일)> --keywords "센 말,동생,안아 줘" [--out data/hook-material/<week>.json] [--merge reddit.json] [--display 30] [--top 20] [--dry-run]
# 산출: {week, collected_at, keywords[], sources:{naver_kin[], naver_cafe[], youtube_comments[], reddit[]}, missing[]}
#   항목 = {src, text≤200, url?, at?}
# 시험 이음새: LT_HM_NAVER_CMD · LT_HM_YT_CMD 로 수집기를 갈아끼운다(같은 인자 꼴 · `false` 면 죽은 원천).
# 종료: 0 · 2 사용법(week 꼴 · 키워드 없음)
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WEEK="${1:-}"; shift || true
case "$WEEK" in [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) : ;; *) echo "❌ 첫 인자는 그 주 월요일 YYYY-MM-DD 예요 (받음: ${WEEK:-없음})" >&2; exit 2 ;; esac
OUT="$ROOT/data/hook-material/$WEEK.json"; KW=""; MERGE=""; DISPLAY=30; TOP=20; DRY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --keywords) KW="$2"; shift 2;;
    --out) OUT="$2"; shift 2;;
    --merge) MERGE="$2"; shift 2;;
    --display) DISPLAY="$2"; shift 2;;
    --top) TOP="$2"; shift 2;;
    --dry-run) DRY=1; shift;;
    *) echo "❌ 모르는 옵션: $1" >&2; exit 2;;
  esac
done
KWS=()
IFS=',' read -r -a _parts <<<"$KW"
for p in "${_parts[@]+"${_parts[@]}"}"; do p="$(printf '%s' "$p" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"; [ -n "$p" ] && KWS+=("$p"); done
[ "${#KWS[@]}" -gt 0 ] || { echo "❌ --keywords \"k1,k2,…\" 가 필요해요 — 주제 축의 명사(performance-planner 3~4안)에서 와요" >&2; exit 2; }

NAVER_CMD="${LT_HM_NAVER_CMD:-$ROOT/scripts/collect-naver.sh}"
YT_CMD="${LT_HM_YT_CMD:-$ROOT/scripts/collect-comments.sh}"
if [ "$DRY" -eq 1 ]; then
  echo "dry-run: week $WEEK · 키워드 ${#KWS[@]}개(${KWS[*]}) · 네이버 kin·cafe ×${DISPLAY} · YouTube 댓글 top ${TOP} · reddit ${MERGE:-없음} → $OUT"; exit 0
fi

T="$(mktemp -d "${TMPDIR:-/tmp}/lt-hm-$$-XXXXXX")"
trap 'rm -rf "$T"' EXIT
MISSING=()
for type in kin cafe; do
  mkdir -p "$T/naver-$type"
  if ! "$NAVER_CMD" --type "$type" --display "$DISPLAY" --out "$T/naver-$type" --keywords "${KWS[@]}" >"$T/naver-$type.log" 2>&1 \
     || ! ls "$T/naver-$type"/*.json >/dev/null 2>&1; then
    echo "  🔺 naver_$type 못 받음 — $(tail -1 "$T/naver-$type.log" 2>/dev/null | head -c 120)" >&2; MISSING+=("naver_$type")
  fi
done
mkdir -p "$T/comments"
if ! "$YT_CMD" --from-db --top "$TOP" --out "$T/comments" >"$T/yt.log" 2>&1 || ! ls "$T/comments"/*.json >/dev/null 2>&1; then
  echo "  🔺 youtube_comments 못 받음 — $(tail -1 "$T/yt.log" 2>/dev/null | head -c 120)" >&2; MISSING+=("youtube_comments")
fi
if [ -n "$MERGE" ] && [ ! -f "$MERGE" ]; then
  echo "  🔺 reddit 파일이 없어요: $MERGE" >&2; MISSING+=("reddit"); MERGE=""
fi

mkdir -p "$(dirname "$OUT")"
MISS_CSV="$(IFS=,; echo "${MISSING[*]+"${MISSING[*]}"}")"
KW_CSV="$(IFS='|'; echo "${KWS[*]}")"
python3 - "$T" "$WEEK" "$T/material.json" "$MISS_CSV" "$KW_CSV" "$MERGE" <<'PY'
import datetime as dt, glob, json, os, sys
T, week, out, miss, kws, merge = sys.argv[1:7]
KST = dt.timezone(dt.timedelta(hours=9)); MAXC = 200
def cut(s): return " ".join(str(s or "").split())[:MAXC]
def naver(typ):
    items = []
    for p in sorted(glob.glob(os.path.join(T, f"naver-{typ}", "*.json"))):
        try: rows = json.load(open(p, encoding="utf-8"))
        except (OSError, json.JSONDecodeError): continue
        for r in rows if isinstance(rows, list) else []:
            text = cut(" — ".join(x for x in (r.get("title"), r.get("description")) if x))
            if text: items.append({"src": f"naver_{typ}", "text": text, "url": r.get("link"), "at": r.get("postdate")})
    return items
def youtube():
    items = []
    for p in sorted(glob.glob(os.path.join(T, "comments", "*.json"))):
        try: d = json.load(open(p, encoding="utf-8"))
        except (OSError, json.JSONDecodeError): continue
        vid = d.get("video_id"); cs = sorted(d.get("comments") or [], key=lambda c: -(c.get("likes") or 0))
        for c in cs[:20]:
            text = cut(c.get("text"))
            if text: items.append({"src": "youtube_comments", "text": text, "url": f"https://youtu.be/{vid}" if vid else None, "at": c.get("published")})
    return items
reddit = []
if merge:
    try:
        d = json.load(open(merge, encoding="utf-8")); d = d.get("items") if isinstance(d, dict) else d
        reddit = [{"src": "reddit", "text": cut(r.get("text") or r.get("title")), "url": r.get("url"), "at": r.get("at")} for r in (d or []) if isinstance(r, dict)]
    except (OSError, json.JSONDecodeError):
        reddit = []
doc = {"week": week, "collected_at": dt.datetime.now(KST).isoformat(timespec="minutes"), "keywords": kws.split("|") if kws else [],
       "sources": {"naver_kin": naver("kin"), "naver_cafe": naver("cafe"), "youtube_comments": youtube(), "reddit": reddit},
       "missing": [m for m in miss.split(",") if m]}
with open(out, "w", encoding="utf-8") as f:
    f.write(json.dumps(doc, ensure_ascii=False, indent=1) + "\n")
n = {k: len(v) for k, v in doc["sources"].items()}
print("✓ 재료 — " + " · ".join(f"{k} {v}" for k, v in n.items()) + (f" · 🔺 missing {', '.join(doc['missing'])}" if doc["missing"] else ""))
PY
mv "$T/material.json" "$OUT"      # 다 쓴 뒤 한 번에 자리에 — 반쯤 쓴 파일을 제안자가 읽지 않게
echo "  → $OUT"
exit 0
