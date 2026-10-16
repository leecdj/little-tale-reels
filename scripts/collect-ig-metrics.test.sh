#!/usr/bin/env bash
# collect-ig-metrics.py 짝 시험 — 네트워크 없이 매핑·병합·생존 판정만 본다.
#
# 🔴 파이썬을 `$(python3 - <<EOF ...)` 로 부르지 않는다 — macOS 기본 **bash 3.2** 는
#    명령 치환 안의 히어독을 제대로 못 읽고 「syntax error near unexpected token `(`」로
#    죽는다(2026-09-14 실측 · CLAUDE.md §11 「bash 3.2 에서 돈다」). 임시 파일로 낸다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-cim-test-$$-XXXXXX.py")"
trap 'rm -f "$TMP"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, importlib.util, datetime as dt
spec = importlib.util.spec_from_file_location("cim", os.path.join(sys.argv[1], "collect-ig-metrics.py"))
cim = importlib.util.module_from_spec(spec); spec.loader.exec_module(cim)
now = dt.datetime(2026, 9, 14, 12, 0, tzinfo=cim.KST)

def node(i, sc, sent, upd, src=None, text="x", **m):
    return {"id": i, "externalLink": "https://www.instagram.com/reel/%s/" % sc,
            "sentAt": sent, "metricsUpdatedAt": upd, "text": text,
            "assets": [{"type": "video", "source": src}] if src else [],
            "metrics": [{"type": k, "value": v} for k, v in m.items()]}

q = {"P1": "2026-09-02-자라고하면"}
# 🔴 키는 «공백 제거한 첫 줄 24자»다 — 마침표도 한 글자로 센다(folder_captions 와 같은 규칙).
caps = {"어제저녁에만아이한테왜냐는말을스무번쯤들었어요.": "2026-08-25-잘크는신호"}

print("MAP1", cim.map_slug(node("P1", "A", "2026-09-08T12:00:00Z", None), q, caps)[0])
n2 = node("P2", "B", "2026-09-05T05:00:00Z", None, src="https://pub-x.r2.dev/2026-09-02-%EB%82%B4%EA%B0%80/reel.mp4")
print("MAP2", cim.map_slug(n2, q, caps)[1])
print("MAP3", cim.map_slug(node("P3", "DcS8mHsD-3O", "2026-08-21T08:50:00Z", None), q, caps)[1])
print("MAP4", cim.map_slug(node("P4", "C", "2026-08-28T10:38:00Z", None,
      text="어제 저녁에만 아이한테 왜냐는 말을 스무 번쯤 들었어요.\n둘째 줄"), q, caps)[1])
print("MAP5", cim.map_slug(node("P5", "D", "2026-08-28T10:38:00Z", None, text="전혀 다른 캡션"), q, caps)[1])

a_live = cim.attempt_of(node("P6", "E", "2026-08-26T13:42:00Z", "2026-09-13T17:28:00Z",
                             views=5756, reach=5175, reactions=7, shares=4, saves=20, follows=0), now)
a_gone = cim.attempt_of(node("P7", "F", "2026-08-23T02:46:00Z", "2026-09-01T15:25:00Z",
                             views=1795, reach=1705), now)
print("LIVE", a_live["status"], "GONE", a_gone["status"])
print("FOLLOWSRAW", a_live["views"], "NOFOLLOWKEY", "follows" not in a_live)

old = {"slug": "2026-08-16-미워", "kind": "reel",
       "measure_source": "릴스 인사이트 스크린샷 (사용자 제공, 2026-08-25)",
       "measured_at": "2026-08-25T15:45+09:00", "reach": 920, "views": 1054, "avg_watch_sec": 6,
       "likes": 3, "sends": 2, "saves": 3, "follows": 2, "density_kind": None,
       "format": "F1", "speaker": "child", "duration_sec": 15.8}
gone_first = cim.attempt_of(node("P8", "G", "2026-08-18T08:18:00Z", "2026-08-19T05:23:00Z",
                                 views=254, reach=235), now)
rec = cim.merge(old, "2026-08-16-미워", [gone_first, a_live], now)
print("MERGE", rec["follows"], rec["views"], rec["hand"]["avg_watch_sec"], rec["avg_watch_sec"],
      len(rec["attempts"]), rec["shortcode"], rec["format"], rec["duration_sec"], rec["status"])

# 8) 라벨은 대본이 이기고, 대본에 없는 칸은 원장의 옛 값이 산다
lab = {"format": "F2", "speaker": "parent", "hook_formula": "pov-scene", "cuts": 9, "landing": None}
rec2 = cim.merge(old, "2026-08-16-미워", [a_live], now, lab)
print("LABEL", rec2["format"], rec2["speaker"], rec2["hook_formula"], rec2["cuts"], rec2["landing"])
# 대본이 없으면(라벨 None) 원장 값이 그대로
rec3 = cim.merge(old, "2026-08-16-미워", [a_live], now, None)
print("NOLABEL", rec3["format"], rec3["speaker"])

# 9) 🔴 **살아 있는 판이 둘이면 «나중 판»이 그 편의 성적이다** (ADR-0439 기계 3).
#    옛 판은 `next(...)` 로 첫 live 를 잡아, 그말이안나와가 낡은 274 를 최상위에 세웠다.
old_live = cim.attempt_of(node("old", "SCold", "2026-09-14T00:02:00Z", "2026-09-19T06:30:00Z", views=274, reach=252), now)
new_live = cim.attempt_of(node("new", "SCnew", "2026-09-19T00:13:00Z", "2026-09-19T06:30:00Z", views=599, reach=505), now)
old_live["status"] = new_live["status"] = "live"
rec4 = cim.merge(None, "ep", [old_live, new_live], now, None)
print("TWOLIVE", rec4["views"], rec4["shortcode"])
rec5 = cim.merge(None, "ep", [new_live, old_live], now, None)     # 순서가 뒤집혀도 같아야
print("TWOLIVE2", rec5["views"])

# 10) 🔴 stance 는 대본에서 원장으로 넘어온다 (ADR-0439 D5)
rec6 = cim.merge(None, "ep", [new_live], now, {"stance": "defend-child"})
print("STANCE", rec6["stance"])

# 11) 🔴 변수 라벨 넷(test_variable·role·hypothesis·ending)이 대본에서 원장으로 (2026-10-16 · Content OS G5).
#    대본엔 있는데 원장엔 0/63 이라 「어느 변수가 움직였나」를 원리적으로 못 물었다(설계서 §2-4).
import tempfile, json as _json
_root = tempfile.mkdtemp(); _d = os.path.join(_root, "output", "drafts", "2026-10-30-변수편"); os.makedirs(_d)
_json.dump({"meta": {"test_variable": "hook", "ending": "punch", "role": "save", "hypothesis": "h1", "title": "t"}, "cuts": [{}]},
           open(os.path.join(_d, "storyboard.json"), "w", encoding="utf-8"))
_save = cim.ROOT; cim.ROOT = _root
lab2 = cim.storyboard_labels()["2026-10-30-변수편"]; cim.ROOT = _save
print("LAB", lab2.get("test_variable"), lab2.get("ending"), lab2.get("role"), lab2.get("hypothesis"))
rec7 = cim.merge(None, "ep", [new_live], now, lab2)
print("TV", rec7.get("test_variable"), rec7.get("ending"), rec7.get("role"), rec7.get("hypothesis"))
# 12) 🔴 ig_api 블록·출처 칸은 다음 수집에서 안 지워진다 (collect-ig-insights.py 가 쓰는 칸)
rec8 = cim.merge({"ig_api": {"views": 1}, "follows": 7, "follows_source": "hand", "skip_rate": 61.2, "profile_visits_source": "ig-api"},
                 "ep", [new_live], now, None)
print("KEEP", rec8.get("ig_api"), rec8["follows"], rec8.get("follows_source"), rec8.get("skip_rate"), rec8.get("profile_visits_source"))
PYEOF

OUT="$(python3 "$TMP" "$HERE")"

t "queued.log 가 첫 근거"        "$(echo "$OUT" | grep '^MAP1' | cut -d' ' -f2)" "queued.log"
t "R2 키에서 슬러그를 푼다"      "$(echo "$OUT" | grep '^MAP2' | cut -d' ' -f2)" "2026-09-02-내가"
t "수동표(S3 판)"                "$(echo "$OUT" | grep '^MAP3' | cut -d' ' -f2)" "2026-08-16-미워"
t "캡션 첫 줄 매칭"              "$(echo "$OUT" | grep '^MAP4' | cut -d' ' -f2)" "2026-08-25-잘크는신호"
t "못 잇으면 None"               "$(echo "$OUT" | grep '^MAP5' | cut -d' ' -f2)" "None"
t "생존 휴리스틱 (갱신 3일)"     "$(echo "$OUT" | grep '^LIVE')" "LIVE live? GONE gone"
t "Buffer follows 를 안 싣는다"  "$(echo "$OUT" | grep '^NOFOLLOWKEY' | cut -d' ' -f3)" ""
t "병합 — 손 follows 보존·대표값은 산 판" "$(echo "$OUT" | grep '^MERGE')" "MERGE 2 5756 6 6 2 E F1 15.8 live?"
t "라벨은 대본이 이긴다"         "$(echo "$OUT" | grep '^LABEL')" "LABEL F2 parent pov-scene 9 None"
t "대본이 없으면 원장 값이 산다"  "$(echo "$OUT" | grep '^NOLABEL')" "NOLABEL F1 child"
t "산 판이 둘이면 나중 판"       "$(echo "$OUT" | grep '^TWOLIVE ')" "TWOLIVE 599 SCnew"
t "입력 순서가 바뀌어도 같다"    "$(echo "$OUT" | grep '^TWOLIVE2')" "TWOLIVE2 599"
t "stance 가 원장으로 넘어온다"  "$(echo "$OUT" | grep '^STANCE')" "STANCE defend-child"
t "변수 라벨 넷을 대본에서 읽는다"   "$(echo "$OUT" | grep '^LAB ')" "LAB hook punch save h1"
t "변수 라벨 넷이 원장으로 넘어온다" "$(echo "$OUT" | grep '^TV ')" "TV hook punch save h1"
t "ig_api·출처 칸을 다음 수집이 안 지운다" "$(echo "$OUT" | grep '^KEEP')" "KEEP {'views': 1} 7 hand 61.2 ig-api"

echo "collect-ig-metrics.test.sh — 통과 $PASS · 실패 $FAIL"
[ "$FAIL" = 0 ]
