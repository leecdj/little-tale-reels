#!/usr/bin/env bash
# export-episodes.py 짝 시험 — 임시 레포 루트에 편 폴더 셋을 만들고 상태 계산·접기·한 파일 꼴을 본다.
#
# 🔴 왜 (2026-10-16): Aside(사용자가 쓰는 다른 AI 개발 환경 · 사람이 아님) 와의 계약은 data/episodes.json 하나다(설계서 §3-7). 모르는 값은 null, 상태는 레포가
#    계산한 값 그대로. 🔴 EP 번호가 겹친 편(EP.23 이 셋)이 **합쳐지면** 분석이 두 편을 한 편으로 읽는다 — 그 자리를 못 박는다.
# 🔴 파이썬은 임시 파일로 부른다(bash 3.2). 네트워크 없음 — Buffer 글은 목록으로 넘긴다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-exp-test-$$-XXXXXX.py")"
ROOTT="$(mktemp -d "${TMPDIR:-/tmp}/lt-exp-root-$$-XXXXXX")"
trap 'rm -rf "$TMP" "$ROOTT"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, importlib.util, datetime as dt, json
spec = importlib.util.spec_from_file_location("exp", os.path.join(sys.argv[1], "export-episodes.py"))
exp = importlib.util.module_from_spec(spec); spec.loader.exec_module(exp)
R = sys.argv[2]
KST = dt.timezone(dt.timedelta(hours=9)); now = dt.datetime(2026, 10, 16, 21, 0, tzinfo=KST)
def mk(slug, meta, files=()):
    d = os.path.join(R, "output", "drafts", slug); os.makedirs(d, exist_ok=True)
    json.dump({"meta": meta, "cuts": [{}, {}]}, open(os.path.join(d, "storyboard.json"), "w", encoding="utf-8"))
    for f in files:
        p = os.path.join(d, f); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, "w").write("x")
    return d
mk("2026-11-01-a", {"ep": "EP.23", "title": "a 제목//==속마음=="})
mk("2026-11-02-b", {"ep": "EP.24", "title": "b"}, ["scenes/cut1.png", "scenes/.approved", "clips/cut1.mp4"])
mk("2026-11-03-c", {"ep": "EP.23", "title": "c"}, ["scenes/cut1.png", "scenes/.approved", "clips/cut1.mp4", "reel.mp4"])
os.makedirs(os.path.join(R, "data", "insights"))
json.dump({"slug": "2026-11-03-c", "status": "live?", "posted_at": "2026-09-25T20:24+09:00", "views": 43806, "reach": 38740,
           "saves": 82, "sends": 199, "follows": None, "profile_visits": None, "shortcode": "SC3",
           "url": "https://www.instagram.com/reel/SC3/", "measured_at": "2026-10-16T07:00+09:00"},
          open(os.path.join(R, "data", "insights", "2026-11-03-c.json"), "w", encoding="utf-8"))
json.dump({"slug": "2026-11-04-d", "status": "gone", "posted_at": "2026-09-01T20:00+09:00", "views": 10, "reach": 9},
          open(os.path.join(R, "data", "insights", "2026-11-04-d.json"), "w", encoding="utf-8"))
mk("2026-11-04-d", {"ep": "EP.25", "title": "d"}, ["reel.mp4"])
mk("2026-11-05-e", {"ep": "EP.26", "title": "e"}, ["scenes/cut1.png", "scenes/.approved", "clips/cut1.mp4"])   # Buffer 글 없음 → 제작 중
os.makedirs(os.path.join(R, "output"), exist_ok=True)
open(os.path.join(R, "output", "queued.log"), "w", encoding="utf-8").write(
    "2026-09-25\t2026-11-03-c\treel\tB3\t2026-09-25T11:00:00.000Z\n2026-10-16\t2026-11-02-b\treel\tB2\t2026-10-19T10:00:00.000Z\n")
posts = [{"id": "B3", "status": "sent", "dueAt": "2026-09-25T11:00:00.000Z", "sentAt": "2026-09-25T11:24:00.000Z", "externalLink": "https://www.instagram.com/reel/SC3/", "assets": []},
         {"id": "B2", "status": "scheduled", "dueAt": "2026-10-19T10:00:00.000Z", "sentAt": None, "externalLink": None, "assets": []}]
out = exp.build(R, posts, now)
eps = {e["slug"]: e for e in out["episodes"]}
print("N", len(out["episodes"]), sorted(eps))
print("STATUS", eps["2026-11-01-a"]["status"], eps["2026-11-02-b"]["status"], eps["2026-11-03-c"]["status"], eps["2026-11-04-d"]["status"], eps["2026-11-05-e"]["status"])
print("EP", eps["2026-11-01-a"]["ep"], eps["2026-11-03-c"]["ep"], eps["2026-11-01-a"]["band"])
c = eps["2026-11-03-c"]
print("C", c["metrics"]["follows"], c["metrics"]["views"], c["permalink"], c["posted_at"], c["buffer"]["post_id"], c["buffer"]["status"], c["cover"])
b = eps["2026-11-02-b"]
print("B", b["planned_at"], b["buffer"]["status"], b["metrics"]["views"])
print("GEN", out["generated_at"][:10], out["generated_at"].endswith("+09:00"))
# 🔴 로그에 없는 글도 부른 쪽이 준 slug_of(수집기의 MANUAL_MAP·캡션 매핑)로 편에 붙는다 — 손 업로드 판(안아줘다시 09-30)이 그 자리
posts2 = posts + [{"id": "B9", "status": "sent", "dueAt": "2026-09-30T11:00:00.000Z", "sentAt": "2026-09-30T11:01:00.000Z", "externalLink": "https://www.instagram.com/reel/SC9/", "assets": []}]
out2 = exp.build(R, posts2, now, slug_of=lambda p: {"B9": "2026-11-05-e"}.get(p["id"]))
e2 = {e["slug"]: e for e in out2["episodes"]}["2026-11-05-e"]
print("INJECT", e2["status"], e2["buffer"]["post_id"], e2["posted_at"])
# 🔴 리뷰 C1 — 올렸다 지운 편을 다시 큐에 넣으면(--replace 경로) 원장 gone 보다 Buffer scheduled 가 이긴다.
#    안 그러면 계약 파일이 「삭제」라 말하고 사람이 또 올린다 — EP.34 재현.
mk("2026-11-06-f", {"ep": "EP.27", "title": "f"}, ["reel.mp4"])
json.dump({"slug": "2026-11-06-f", "status": "gone", "posted_at": "2026-09-01T20:00+09:00", "url": "https://www.instagram.com/reel/OLD/", "views": 10, "reach": 9},
          open(os.path.join(R, "data", "insights", "2026-11-06-f.json"), "w", encoding="utf-8"))
posts3 = posts + [{"id": "B6", "status": "scheduled", "dueAt": "2026-10-20T10:00:00.000Z", "sentAt": None, "externalLink": None, "assets": []}]
out3 = exp.build(R, posts3, now, slug_of=lambda p: {"B6": "2026-11-06-f"}.get(p["id"]))
f6 = {e["slug"]: e for e in out3["episodes"]}["2026-11-06-f"]
print("REQUEUED", f6["status"], f6["posted_at"], f6["permalink"], f6["planned_at"])
print("FOLD2", exp.fold_status("queued", "gone"), exp.fold_status("sent", "gone"))
# P2 Task 4 — db 거울용 배치: 기존 문서는 update+if_version(병합 · 러너 필드 보존) · 새 문서는 set · 50개씩 · doc_id 는 sha1(slug)[:16]
eps51 = [{"slug": f"2026-12-{i:02d}-편{i}", "status": "계획", "state": "scripted", "buffer": None, "metrics": {"views": None}} for i in range(1, 52)]
existing = {"2026-12-03-편3": 3, "2026-12-07-편7": 7}
bs = exp.db_batches(eps51, existing)
flat = [w for b in bs for w in b]
print("BATCH", [len(b) for b in bs], len(flat))
w3 = next(w for w in flat if w["data"]["slug"] == "2026-12-03-편3"); w1 = next(w for w in flat if w["data"]["slug"] == "2026-12-01-편1")
print("OPS", w3["op"], w3.get("if_version"), w1["op"], "if_version" in w1, w3["collection"])
import re as _re
print("DOCID", all(_re.fullmatch(r"[0-9a-f]{16}", w["doc_id"]) for w in flat), exp.id16("2026-12-03-편3") == w3["doc_id"], len({w["doc_id"] for w in flat}))
# listing 폴더(ArtifactData list --out_dir 꼴) → {slug: version}
L = os.path.join(R, "listing", "episodes"); os.makedirs(L)
json.dump({"slug": "2026-12-03-편3", "version": 3, "status": "계획"}, open(os.path.join(L, exp.id16("2026-12-03-편3") + ".json"), "w"))
json.dump({"data": {"slug": "2026-12-07-편7"}, "version": 7}, open(os.path.join(L, exp.id16("2026-12-07-편7") + ".json"), "w"))
print("EXISTING", exp.read_existing(os.path.join(R, "listing")) == existing)
# 리뷰 #1 (2026-10-16) — ArtifactData list --out_dir 는 **본문만** 저장한다(version 은 결과 글에만 뜬다) → 러너가 {doc_id: version} 지도를 파일로 넘긴다
json.dump({exp.id16("2026-12-03-편3"): 3, exp.id16("2026-12-07-편7"): 7}, open(os.path.join(R, "versions.json"), "w"))
ex2 = exp.read_existing(os.path.join(R, "versions.json"))
bs2 = exp.db_batches(eps51, ex2); flat2 = [w for b in bs2 for w in b]
w3b = next(w for w in flat2 if w["data"]["slug"] == "2026-12-03-편3")
print("VERSIONS_MAP", w3b["op"], w3b.get("if_version"), sum(1 for w in flat2 if w["op"] == "update"))
# 리뷰 #2 — Buffer 를 못 읽은 거울은 기존 문서의 state·status·buffer·planned_at·posted_at·permalink 를 건드리지 않는다
#    (안 그러면 queued 편이 폴더 상태 ship-checked 로 되돌아가 «적재» 버튼이 다시 서고 --replace 없이 올라간다 — EP.34 류 중복)
bs3 = exp.db_batches(eps51, ex2, buffer_ok=False); flat3 = [w for b in bs3 for w in b]
w3c = next(w for w in flat3 if w["data"]["slug"] == "2026-12-03-편3"); w1c = next(w for w in flat3 if w["data"]["slug"] == "2026-12-01-편1")
print("NO_BUFFER_UPDATE", "status" in w3c["data"], "state" in w3c["data"], "buffer" in w3c["data"], "status" in w1c["data"])
# 리뷰 #4 — output/held 의 편은 held(접으면 계획) — 거울이 넘긴 편을 scripted 로 되살리면 진행판에 다시 뜬다
os.makedirs(os.path.join(R, "output", "held", "2026-11-09-i")); json.dump({"meta": {"ep": "EP.30", "title": "i"}, "cuts": []}, open(os.path.join(R, "output", "held", "2026-11-09-i", "storyboard.json"), "w"))
print("HELD", exp.folder_state(os.path.join(R, "output", "held", "2026-11-09-i")), exp.fold_status("held", None), {e["slug"]: e["state"] for e in exp.build(R, [], now)["episodes"]}.get("2026-11-09-i"))
# P3 Task 2 (2026-10-19 · 설계서 §3-9 D4) — 계정 문서: _account.json 이 있으면 build() 에 account 블록, 배치에 account/snapshots 문서 하나
json.dump({"snapshots": [{"period": "30d", "followers": 47, "profile_visits": 130, "measured_at": "2026-09-15T00:32+09:00"}], "follow_attribution": {"known": "x"}},
          open(os.path.join(R, "data", "insights", "_account.json"), "w", encoding="utf-8"))
outA = exp.build(R, [], now)
print("ACCOUNT", outA["account"]["snapshots"][0]["followers"], outA["account"]["follow_attribution"]["known"], "updated_at" in outA["account"])
bsA = exp.db_batches(eps51, {"account/snapshots": 4}, account=outA["account"]); flatA = [w for b in bsA for w in b]
acc = [w for w in flatA if w["collection"] == "account"]
print("ACCOUNT_BATCH", len(acc), acc[0]["op"], acc[0]["doc_id"], acc[0].get("if_version"), acc[0]["data"]["snapshots"][0]["followers"], "episodes" if all(w["collection"]=="episodes" for w in flatA if w not in acc) else "?")
bsB = exp.db_batches(eps51, {}, account=outA["account"]); accB = [w for b in bsB for w in b if w["collection"] == "account"]
print("ACCOUNT_SET", accB[0]["op"], "if_version" in accB[0])
os.remove(os.path.join(R, "data", "insights", "_account.json"))
outN = exp.build(R, [], now); bsN = exp.db_batches(eps51, {}, account=outN.get("account"))
print("ACCOUNT_NONE", outN.get("account"), sum(1 for b in bsN for w in b if w["collection"] == "account"))
# 조종간이 레일·변수 칸을 그리려면 11단계 state 와 라벨(tv·hyp·ending·place)도 문서에 있어야 한다 (Aside 는 모르는 칸을 무시한다)
mk("2026-11-08-h", {"ep": "EP.29", "title": "h", "test_variable": "hook", "ending": "punch", "place": "밤 거실", "hypothesis": "hh", "hook_id": "11111111-1111-4111-8111-111111111111"}, ["scenes/cut1.png"])
h = {e["slug"]: e for e in exp.build(R, [], now)["episodes"]}["2026-11-08-h"]
# ADR-0753 D2 — 러너가 폴더에 적는 공개 URL 셋을 문서로: scenes/.r2-urls.json → pictures(https 목록) · .r2-video.json → video · .runner-note → note · cover 는 pictures[0]
os.makedirs(os.path.join(R, "output", "drafts", "2026-11-08-h", "scenes"), exist_ok=True)
json.dump({"cut1.png": "https://r2.test/x/cut1-aaa.png", "cut2.png": "https://r2.test/x/cut2-bbb.png"}, open(os.path.join(R, "output", "drafts", "2026-11-08-h", "scenes", ".r2-urls.json"), "w"))
json.dump({"reel.mp4": "https://r2.test/x/reel-ccc.mp4"}, open(os.path.join(R, "output", "drafts", "2026-11-08-h", ".r2-video.json"), "w"))
open(os.path.join(R, "output", "drafts", "2026-11-08-h", ".runner-note"), "w").write("그림 2장 · 승인 대기\n")
hh = {e["slug"]: e for e in exp.build(R, [], now)["episodes"]}
print("HOOK_ID", hh["2026-11-08-h"]["hook_id"], hh["2026-11-01-a"]["hook_id"])
print("R2", hh["2026-11-08-h"].get("pictures"), hh["2026-11-08-h"].get("video"), hh["2026-11-08-h"].get("note"), hh["2026-11-08-h"]["cover"], hh["2026-11-01-a"].get("pictures"), hh["2026-11-01-a"].get("video"))
print("STATE_FIELD", h["state"], h["tv"], h["ending"], h["place"], h["hyp"])
# CLI --db-batch: writes 는 file_path 로 가리키고 문서 파일이 따로 있다 (대화에 50편을 안 붙여 넣기 위해)
import subprocess
# 러너 실측 2026-10-19 15:58 — judgments 문서의 doc_id 가 episodes 와 같은 id16 이라 <prefix>-docs/<id>.json 이 **충돌**했다(판정 문서가 편 본문을 가리킴)
os.makedirs(os.path.join(R, "data", "judgments"), exist_ok=True)
json.dump({"slug": "2026-11-08-h", "verdict": "모름", "gate": "follow"}, open(os.path.join(R, "data", "judgments", "2026-11-08-h.json"), "w"))
subprocess.run([sys.executable, os.path.join(sys.argv[1], "export-episodes.py"), "--root", R, "--no-buffer", "--out", os.path.join(R, "e.json"),
                "--db-batch", os.path.join(R, "listing"), os.path.join(R, "batch")], check=True, capture_output=True)
b1 = json.load(open(os.path.join(R, "batch-1.json")))
w0 = b1["writes"][0]
print("CLI_BATCH", "file_path" in w0, "data" in w0, os.path.exists(w0["file_path"]), json.load(open(w0["file_path"]))["slug"] == b1["writes"][0]["file_path"].split("/")[-1][:0] + json.load(open(w0["file_path"]))["slug"])
allw = [w for f_ in sorted(os.listdir(R)) if f_.startswith("batch-") and f_.endswith(".json") for w in json.load(open(os.path.join(R, f_)))["writes"]]
we = next(w for w in allw if w["collection"] == "episodes" and w["doc_id"] == exp.id16("2026-11-08-h")); wj = next(w for w in allw if w["collection"] == "judgments" and w["doc_id"] == exp.id16("2026-11-08-h"))
print("DOCS_COLLIDE", we["file_path"] != wj["file_path"], json.load(open(we["file_path"])).get("status") is not None, json.load(open(wj["file_path"])).get("verdict"))
print("FOLD", exp.fold_status("queued", None), exp.fold_status("baked", None), exp.fold_status("scripted", None), exp.fold_status("sent", "gone"), exp.fold_status("measured", "live"))
print("STATE", exp.folder_state(os.path.join(R, "output", "drafts", "2026-11-02-b")), exp.folder_state(os.path.join(R, "output", "drafts", "2026-11-01-a")))
# P2 Task 2 — 대본 승인 기록(.approved-script)만 있고 그림이 없으면 script-approved (접힌 상태는 계획)
mk("2026-11-07-g", {"ep": "EP.28", "title": "g"}, [".approved-script"])
print("SCRIPT_APPROVED", exp.folder_state(os.path.join(R, "output", "drafts", "2026-11-07-g")), exp.fold_status("script-approved", None))
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$ROOTT" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT"; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "편 다섯이 전부 나간다 (EP 겹쳐도 합치지 않는다)" "$(g N)" "5 ['2026-11-01-a', '2026-11-02-b', '2026-11-03-c', '2026-11-04-d', '2026-11-05-e']"
t "상태 다섯 낱말로 접힌다 (Buffer scheduled 가 폴더 상태를 이긴다)" "$(g STATUS)" "계획 예약 발행 삭제 제작 중"
t "ep 는 정수 · band 는 제목 원문" "$(g EP)" "23 23 a 제목//==속마음=="
t "발행 편 — 모르는 값 null · 원장·Buffer 값이 실린다" "$(g C)" "None 43806 https://www.instagram.com/reel/SC3/ 2026-09-25T20:24+09:00 B3 sent output/drafts/2026-11-03-c/scenes/cut1.png"
t "예약 편 — planned_at 은 Buffer dueAt(KST) · 지표 null" "$(g B)" "2026-10-19T19:00:00+09:00 scheduled None"
t "generated_at 은 KST" "$(g GEN)" "2026-10-16 True"
t "slug_of 주입 — 로그 밖 글도 편에 붙는다" "$(g INJECT)" "발행 B9 2026-09-30T20:01:00+09:00"
t "C1 — 원장 gone + Buffer scheduled → 예약 · 옛 판 링크·게시일은 비운다" "$(g REQUEUED)" "예약 None None 2026-10-20T19:00:00+09:00"
t "C1 — queued 는 gone 을 이기고, sent 는 gone(공개 조회로 지워짐)에 진다" "$(g FOLD2)" "예약 삭제"
t "db 배치 — 50개씩 · 전부 51" "$(g BATCH)" "[50, 1] 51"
t "db 배치 — 기존은 update+if_version · 새것은 set · collection episodes" "$(g OPS)" "update 3 set False episodes"
t "db 배치 — doc_id 16자 hex · 유일" "$(g DOCID)" "True True 51"
t "listing 폴더 → {slug: version} (두 꼴 다)" "$(g EXISTING)" "True"
t "리뷰 #1 — versions.json {doc_id: version} 지도로도 기존 문서를 찾는다" "$(g VERSIONS_MAP)" "update 3 2"
t "리뷰 #2 — Buffer 없는 거울은 기존 문서의 상태 칸을 안 건드린다 (새 문서는 그대로)" "$(g NO_BUFFER_UPDATE)" "False False False True"
t "리뷰 #4 — held 폴더는 held · 접으면 계획 · build 도 held" "$(g HELD)" "held 계획 held"
t "P3 — _account.json → build().account (스냅샷 · 귀속 · updated_at)" "$(g ACCOUNT)" "47 x True"
t "P3 — 배치에 account/snapshots 하나 · 기존이면 update+if_version · 나머지는 episodes" "$(g ACCOUNT_BATCH)" "1 update snapshots 4 47 episodes"
t "P3 — 없던 문서면 set · if_version 없음" "$(g ACCOUNT_SET)" "set False"
t "P3 — _account.json 없으면 account None · 배치에 account 항목 0" "$(g ACCOUNT_NONE)" "None 0"
t "ADR-0753 — pictures·video·note 는 폴더 파일에서 · cover 는 첫 그림 https · 없으면 [] 과 None" "$(g R2)" "['https://r2.test/x/cut1-aaa.png', 'https://r2.test/x/cut2-bbb.png'] https://r2.test/x/reel-ccc.mp4 그림 2장 · 승인 대기 https://r2.test/x/cut1-aaa.png [] None"
t "P5 (ADR-0755) — doc.hook_id 는 storyboard meta.hook_id · 없으면 None" "$(g HOOK_ID)" "11111111-1111-4111-8111-111111111111 None"
t "문서에 11단계 state 와 라벨 넷" "$(g STATE_FIELD)" "pictured hook punch 밤 거실 hh"
t "CLI --db-batch 는 file_path 로 (inline data 없음 · 파일 존재)" "$(g CLI_BATCH)" "True False True True"
t "러너 실측 — 같은 id16 의 episodes·judgments 문서 파일이 갈린다(편 본문 ≠ 판정)" "$(g DOCS_COLLIDE)" "True True 모름"
t "접기 규칙" "$(g FOLD)" "예약 제작 중 계획 삭제 발행"
t "폴더 상태" "$(g STATE)" "clipping scripted"
t "대본 승인 기록만 → script-approved · 접으면 계획" "$(g SCRIPT_APPROVED)" "script-approved 계획"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
