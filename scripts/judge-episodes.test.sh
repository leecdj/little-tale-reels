#!/usr/bin/env bash
# judge-episodes.py 짝 시험 — 판정 원장(설계서 §3-9 D2 · P3 Task 3). 네트워크 0 · 임시 루트(사전 등록 증거 시험만 임시 git 레포를 만든다).
#
# 🔴 왜: C12 의 교훈 — 합격선만 적고 «한쪽 표본이 몇이어야 하는가»를 안 적으면 그 합격선은 못 잰다. 그래서
#    ① 분모가 작은 편은 Wilson 구간이 중앙값을 «걸쳐» 모름이 된다 ② 직전 편 5 미만이면 모름 ③ 사전 등록 증거가
#    없으면 null(「증거 없음」)이지 false 가 아니다 ④ 배치에 같은 문서가 두 번 들어가지 않는다 — 넷을 못 박는다.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
TMP="$(mktemp "${TMPDIR:-/tmp}/lt-judge-test-$$-XXXXXX.py")"
R="$(mktemp -d "${TMPDIR:-/tmp}/lt-judge-root-$$-XXXXXX")"
trap 'rm -rf "$TMP" "$R"' EXIT
PASS=0; FAIL=0
t() { if [ "$2" = "$3" ]; then PASS=$((PASS+1)); else FAIL=$((FAIL+1)); echo "❌ $1: 기대 [$3] 실제 [$2]"; fi; }

cat > "$TMP" <<'PYEOF'
import sys, os, json, importlib.util, datetime as dt, subprocess
spec = importlib.util.spec_from_file_location("jg", os.path.join(sys.argv[1], "judge-episodes.py")); jg = importlib.util.module_from_spec(spec); spec.loader.exec_module(jg)
spec2 = importlib.util.spec_from_file_location("exp", os.path.join(sys.argv[1], "export-episodes.py")); exp = importlib.util.module_from_spec(spec2); spec2.loader.exec_module(exp)
R = sys.argv[2]; KST = dt.timezone(dt.timedelta(hours=9)); now = dt.datetime(2026, 10, 19, 15, 0, tzinfo=KST)
lo, hi = jg.wilson(2, 120); print("WILSON", lo < 0.05, hi > 0.001, jg.wilson(0, 0))
print("SMALL_N", jg.judge_rate(1, 60, [0.01] * 5)["verdict"])                       # 하한 0.3% < 1% < 상한 8.9% → 모름 (test_small_n_is_unknown)
print("WIN", jg.judge_rate(30, 1000, [0.005] * 5)["verdict"], "LOSE", jg.judge_rate(0, 1000, [0.01] * 5)["verdict"])
r4 = jg.judge_rate(5, 100, [0.01] * 4); print("PREV4", jg.baseline([1, 2, 3, 4]), r4["verdict"], r4["n_prev"])
print("COUNT", jg.judge_count(1600, [1000] * 5)["verdict"], jg.judge_count(600, [1000] * 5)["verdict"], jg.judge_count(1200, [1000] * 5)["verdict"])
print("GATE", jg.gate_for("hook", None), jg.gate_for("x", "save"), jg.gate_for("ending", None), jg.gate_for(None, None))
# 사전 등록 증거
os.makedirs(os.path.join(R, "output", "drafts", "2026-10-01-x"), exist_ok=True); os.makedirs(os.path.join(R, "data", "insights"), exist_ok=True); os.makedirs(os.path.join(R, "data", "judgments"), exist_ok=True)
e0 = jg.evidence(os.path.join(R, "output", "drafts", "2026-10-01-x"), os.path.join(R, "data", "insights", "nope.json"), "2026-10-01T19:00+09:00")
print("EVIDENCE_NONE", e0["preregistered"], e0["hypothesis_at"])                       # test_evidence_null_when_no_timestamp
json.dump({"meta": {"proposal": {"at": "2026-09-30T07:40:00+09:00"}}, "cuts": []}, open(os.path.join(R, "output", "drafts", "2026-10-01-x", "storyboard.json"), "w"))
e1 = jg.evidence(os.path.join(R, "output", "drafts", "2026-10-01-x"), os.path.join(R, "data", "insights", "nope.json"), "2026-10-01T19:00+09:00")
e2 = jg.evidence(os.path.join(R, "output", "drafts", "2026-10-01-x"), os.path.join(R, "data", "insights", "nope.json"), "2026-09-29T19:00+09:00")
print("EVIDENCE", e1["preregistered"], e1["source"], e2["preregistered"])
# 사전 등록 증거 — pickaxe: 임시 git 레포에 storyboard(가설 포함)를 09-30 에 커밋, 원장은 10-05 에 커밋 → 첫 등장은 storyboard 시각 (원장 첫 커밋이 아니다)
G = os.path.join(R, "g"); os.makedirs(os.path.join(G, "output", "drafts", "s"), exist_ok=True); os.makedirs(os.path.join(G, "data", "insights"), exist_ok=True)
def git(*a, date=None):
    env = dict(os.environ, GIT_AUTHOR_DATE=date or "2026-10-05T10:00:00+09:00", GIT_COMMITTER_DATE=date or "2026-10-05T10:00:00+09:00",
               GIT_AUTHOR_NAME="t", GIT_AUTHOR_EMAIL="t@t", GIT_COMMITTER_NAME="t", GIT_COMMITTER_EMAIL="t@t")
    return subprocess.run(["git", "-c", "commit.gpgsign=false", *a], cwd=G, capture_output=True, text=True, env=env)
git("init", "-q"); 
json.dump({"meta": {"hypothesis": "가장 센 말로 여는 편"}, "cuts": []}, open(os.path.join(G, "output", "drafts", "s", "storyboard.json"), "w"), ensure_ascii=False)
git("add", "output/drafts/s/storyboard.json"); git("commit", "-q", "-m", "sb", date="2026-09-30T10:00:00+09:00")
json.dump({"slug": "s", "hypothesis": "가장 센 말로 여는 편"}, open(os.path.join(G, "data", "insights", "s.json"), "w"), ensure_ascii=False)
git("add", "data/insights/s.json"); git("commit", "-q", "-m", "ledger", date="2026-10-05T10:00:00+09:00")
eg = jg.evidence(os.path.join(G, "output", "drafts", "s"), os.path.join(G, "data", "insights", "s.json"), "2026-10-01T19:00+09:00", hypothesis="가장 센 말로 여는 편", root=G)
print("EVIDENCE_GIT", eg["source"], eg["hypothesis_at"][:10], eg["preregistered"])
# judge_episode — 7일 미만은 None · 가설 없으면 None · 10일 지난 편은 판정
def led(slug, posted, follows, reach, hyp="h", tv="ending"):
    d = {"slug": slug, "status": "live", "posted_at": posted, "follows": follows, "reach": reach, "views": reach + 100, "sends": 3, "saves": 4}
    if hyp: d["hypothesis"] = hyp; d["test_variable"] = tv
    json.dump(d, open(os.path.join(R, "data", "insights", slug + ".json"), "w")); return d
prev = [led(f"2026-09-{10+i:02d}-p{i}", f"2026-09-{10+i:02d}T19:00+09:00", 5, 1000, hyp=None) for i in range(5)]
fresh = led("2026-10-17-f", "2026-10-17T19:00+09:00", 30, 1000)
old = led("2026-10-01-x", "2026-10-01T19:00+09:00", 30, 1000)
nohyp = led("2026-10-02-n", "2026-10-02T19:00+09:00", 30, 1000, hyp=None)
print("JE", jg.judge_episode(fresh, prev, os.path.join(R, "output", "drafts", "2026-10-17-f"), "", now), jg.judge_episode(nohyp, prev, "", "", now))
j = jg.judge_episode(old, prev, os.path.join(R, "output", "drafts", "2026-10-01-x"), os.path.join(R, "data", "insights", "2026-10-01-x.json"), now)
print("JE_OLD", j["verdict"], j["gate"], j["n_prev"], round(j["value"], 3), j["evidence"]["preregistered"], j["slug"])
# 리뷰 C2 — status gone 인 편은 «직전 5편»에서 빠지고 판정도 안 받는다 (실물: 22/69 gone · 도달 중앙 181 vs N)
gone = led("2026-09-16-gone", "2026-09-16T19:00+09:00", 5, 10); gone["status"] = "gone"; json.dump(gone, open(os.path.join(R, "data", "insights", "2026-09-16-gone.json"), "w"))
gone2 = led("2026-09-30-gonehyp", "2026-09-30T19:00+09:00", 30, 1000); gone2["status"] = "gone"; json.dump(gone2, open(os.path.join(R, "data", "insights", "2026-09-30-gonehyp.json"), "w"))
# CLI — data/judgments/<slug>.json 을 쓴다 · 요약 한 줄
out = subprocess.run([sys.executable, os.path.join(sys.argv[1], "judge-episodes.py"), "--root", R, "--now", "2026-10-19T15:00+09:00"], capture_output=True, text=True)
files = sorted(os.listdir(os.path.join(R, "data", "judgments")))
print("CLI", out.returncode, "판정" in out.stdout, files)
# export — judgments 가 episodes.json 에 실리고 배치에 judgments/{id16} 가 하나씩 · 같은 doc 두 번 없음 (test_batch_has_no_duplicate_docs)
o = exp.build(R, [], now)
bs = exp.db_batches(o["episodes"], {}, account=o.get("account"), judgments=o.get("judgments")); flat = [w for b in bs for w in b]
ids = [(w["collection"], w["doc_id"]) for w in flat]
print("EXPORT_J", len(o["judgments"]), sum(1 for w in flat if w["collection"] == "judgments"), len(ids) == len(set(ids)),
      {e["slug"]: (e.get("judgment") or {}).get("verdict") for e in o["episodes"]}.get("2026-10-01-x"))
PYEOF

OUT="$(python3 "$TMP" "$HERE" "$R" 2>&1)" || { echo "❌ 실행 실패:"; echo "$OUT" | tail -5; exit 1; }
g() { printf '%s\n' "$OUT" | grep "^$1 " | cut -d' ' -f2-; }
t "Wilson — 2/120 의 구간이 0.1%~5% 를 품는다 · n=0 은 None" "$(g WILSON)" "True True None"
t "작은 분모(1/60)는 모름 (test_small_n_is_unknown)" "$(g SMALL_N)" "모름"
t "하한 > 중앙값 이김 · 상한 < 중앙값 짐" "$(g WIN)" "이김 LOSE 짐"
t "직전 편 4 → 기준선 None · 모름 · n_prev 4" "$(g PREV4)" "None 모름 4"
t "수(도달)는 중앙값 배수 — 1.6배 이김 · 0.6배 짐 · 1.2배 모름" "$(g COUNT)" "이김 짐 모름"
t "관문 고르기 — hook→reach · meta 우선 · ending→follow · 없음→follow" "$(g GATE)" "reach save follow follow"
t "증거가 하나도 없으면 preregistered None (test_evidence_null_when_no_timestamp)" "$(g EVIDENCE_NONE)" "None None"
t "proposal.at < sent → True(source proposal) · > sent → False" "$(g EVIDENCE)" "True proposal False"
t "pickaxe — 가설 문장의 첫 등장(storyboard 09-30) · 원장 첫 커밋(10-05)이 아니다 · sent 10-01 보다 앞 → True" "$(g EVIDENCE_GIT)" "git 2026-09-30 True"
t "7일 미만 · 가설 없음 → None" "$(g JE)" "None None"
t "10일 지난 편 — 팔로우 3% vs 0.5% → 이김 · follow · n_prev 5 · value 0.03 · 사전 등록 True" "$(g JE_OLD)" "이김 follow 5 0.03 True 2026-10-01-x"
t "CLI — 종료 0 · 요약에 «판정» · 판정 파일 하나(2026-10-01-x · 10-02 는 가설 없음 · 10-17 은 아직 · gone 편은 판정 안 함)" "$(g CLI)" "0 True ['2026-10-01-x.json']"
t "리뷰 C2 — gone 편(팔로우 5/10)이 끼어도 10-01-x 의 기준선은 live 5편 그대로 → 이김" "$(python3 -c "import json;j=json.load(open('$R/data/judgments/2026-10-01-x.json'));print(j['verdict'], j['n_prev'], round(j['baseline'],4))")" "이김 5 0.005"
t "export — judgments 1 · 배치에 judgments 문서 1 · 중복 없음 · episode 에 verdict (test_batch_has_no_duplicate_docs)" "$(g EXPORT_J)" "1 1 True 이김"
echo "PASS $PASS FAIL $FAIL"
[ "$FAIL" -eq 0 ]
