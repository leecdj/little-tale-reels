#!/usr/bin/env bash
# runner.sh 짝 시험 — 전부 --dry-run 또는 임시 루트(LT_ROOT)의 가짜 폴더. 네트워크·크레딧 0.
#
# 🔴 왜 (2026-10-16 · P2 Task 3): 러너는 사장님 승인 하나를 공정 하나로 바꾼다. 틀리면 크레딧이 나가거나(그림·클립)
#    밖으로 나간다(적재). 그래서 ① main 이 아니면 멈추는가 ② 이미 구운 그림을 또 굽지 않는가(멱등) ③ 적재 명령이
#    --replace·--channel 을 그대로 다는가 ④ 원장 없는 편의 캡처를 조용히 버리지 않는가 — 넷을 못 박는다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
T="$(mktemp -d "${TMPDIR:-/tmp}/lt-runner-test-$$-XXXXXX")"; trap 'rm -rf "$T"' EXIT
# 🔴 패턴이 `--cut 2` 처럼 대시로 시작한다 — `grep -F -- "$3"` 의 `--` 가 없으면 grep 이 그걸 옵션으로 읽는다(실측).
t()  { if echo "$2" | grep -qF -- "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 없음: '$3' (받음: $(echo "$2" | head -3 | tr '\n' '|'))"; FAIL=1; fi; }
tn() { if echo "$2" | grep -qF -- "$3"; then echo "  ✗ $1 — 있으면 안 됨: '$3'"; FAIL=1; else echo "  ✓ $1"; fi; }
te() { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 종료코드 기대 $3 실제 $2"; FAIL=1; fi; }

mkdir -p "$T/output/drafts/2026-11-10-시험편" "$T/output/held" "$T/data/insights"
printf '{"meta":{"ep":"EP.40","title":"t"},"cuts":[{"vo":["a"]}]}' > "$T/output/drafts/2026-11-10-시험편/storyboard.json"

# ① 브랜치 판정 — 🔴 이 워크트리가 main 이든 아니든 같은 결과여야 한다(리뷰 #3 · main 체크아웃에서 돌면 옛 시험은 깨졌다)
#    → LT_RUNNER_FAKE_BRANCH 로 «본 체크아웃의 브랜치»를 꾸민다. 시험 전용 변수다.
#    🔴 HEAD·origin/main 도 꾸민다 — 막 딴 브랜치는 HEAD 가 origin/main 과 같아서(그건 «같은 코드»라 통과가 맞다) 이름만 꾸미면 0 이 나온다.
OUT="$(LT_ROOT="$T" LT_RUNNER_FAKE_BRANCH=feat/x LT_RUNNER_FAKE_HEAD=aaa111 LT_RUNNER_FAKE_ORIGIN_MAIN=bbb222 ./ops/runner.sh state 2026-11-10-시험편 2>&1)"; RC=$?
te "main 도 아니고 HEAD ≠ origin/main 이면 종료 9 (test_refuses_off_main)" "$RC" "9"
t  "이유를 말한다" "$OUT" "main 이 아니에요"
OUT="$(LT_ROOT="$T" LT_RUNNER_FAKE_BRANCH=main ./ops/runner.sh state 2026-11-10-시험편 2>&1)"; RC=$?
te "main 이면 허용 변수 없이도 돈다" "$RC" "0"
# ①-b 러너 전용 워크트리(브랜치 runner-main · 2026-10-18): 판정은 브랜치 **이름**이 아니라 **HEAD == origin/main** 이다.
#    본 체크아웃이 이틀간 남의 브랜치에 서 있어 러너가 48번 멈췄다 — 러너는 자기 워크트리에서 돌고, 돌리는 코드가 origin/main 인지만 본다.
OUT="$(LT_ROOT="$T" LT_RUNNER_FAKE_BRANCH=runner-main LT_RUNNER_FAKE_HEAD=abc123 LT_RUNNER_FAKE_ORIGIN_MAIN=abc123 ./ops/runner.sh state 2026-11-10-시험편 2>&1)"; RC=$?
te "HEAD == origin/main 이면 브랜치 이름이 달라도 돈다" "$RC" "0"
OUT="$(LT_ROOT="$T" LT_RUNNER_FAKE_BRANCH=runner-main LT_RUNNER_FAKE_HEAD=abc123 LT_RUNNER_FAKE_ORIGIN_MAIN=def456 ./ops/runner.sh state 2026-11-10-시험편 2>&1)"; RC=$?
te "HEAD ≠ origin/main 이면 9" "$RC" "9"
t  "낡았다고 말한다" "$OUT" "origin/main"
export LT_RUNNER_ALLOW_BRANCH=1
export LT_RUNNER_DRY_R2=1 R2_PUBLIC_BASE=https://r2.test   # 시험: R2 에 안 올리고 URL 만 계산한다 (upload-r2.py --dry-run)

# ② script — dry-run 은 순서대로 두 명령
OUT="$(LT_ROOT="$T" ./ops/runner.sh script 2026-11-10-시험편 --dry-run 2>&1)"; RC=$?
te "script dry-run 종료 0" "$RC" "0"
t  "approve-script.sh 를 부른다" "$OUT" "approve-script.sh"
t  "gen-scenes.sh 를 부른다" "$OUT" "gen-scenes.sh"
t  "ADR-0753 — 그림을 R2 로 올린다(upload-r2.py · --json)" "$OUT" "upload-r2.py"
A="$(echo "$OUT" | grep -n approve-script.sh | head -1 | cut -d: -f1)"; G="$(echo "$OUT" | grep -n gen-scenes.sh | head -1 | cut -d: -f1)"
[ -n "$A" ] && [ -n "$G" ] && [ "$A" -lt "$G" ] && echo "  ✓ 승인 기록이 굽기보다 먼저" || { echo "  ✗ 순서 — approve($A) gen($G)"; FAIL=1; }

# ③ 멱등 — 그림이 이미 있으면 gen-scenes 를 안 부른다 (실행 · 임시 루트 · approve-script 는 진짜 기록)
mkdir -p "$T/output/drafts/2026-11-10-시험편/scenes"; printf 'png' > "$T/output/drafts/2026-11-10-시험편/scenes/cut1.png"
OUT="$(LT_ROOT="$T" ./ops/runner.sh script 2026-11-10-시험편 --json 2>&1)"; RC=$?
te "이미 구운 편 — 종료 0" "$RC" "0"
t  "note 에 «이미»" "$OUT" "이미"
tn "gen-scenes 를 안 부른다 (test_script_step_is_idempotent)" "$OUT" "gen-scenes.sh output"
t  "to_state pictured" "$OUT" '"to_state": "pictured"'
t  "assets 에 그림" "$OUT" "scenes/cut1.png"
# R2 업로드는 시험에서 --dry-run(LT_RUNNER_DRY_R2=1 · 네트워크 0 · R2_PUBLIC_BASE 만 있으면 URL 을 계산한다) → scenes/.r2-urls.json 에 공개 URL 목록
[ -f "$T/output/drafts/2026-11-10-시험편/scenes/.r2-urls.json" ] && echo "  ✓ scenes/.r2-urls.json 을 쓴다 (ADR-0753 D2)" || { echo "  ✗ scenes/.r2-urls.json 없음"; FAIL=1; }
t  "URL 목록은 https 다" "$(cat "$T/output/drafts/2026-11-10-시험편/scenes/.r2-urls.json" 2>/dev/null)" "https://r2.test/"
[ -f "$T/output/drafts/2026-11-10-시험편/.approved-script" ] && echo "  ✓ 대본 승인 기록이 남는다" || { echo "  ✗ .approved-script 없음"; FAIL=1; }

# ④ redo-cut — --cut 필수 · dry-run 은 어느 컷을 다시 굽고 승인을 깨뜨릴지 말한다
OUT="$(LT_ROOT="$T" ./ops/runner.sh redo-cut 2026-11-10-시험편 --dry-run 2>&1)"; RC=$?
te "--cut 없으면 종료 3" "$RC" "3"
OUT="$(LT_ROOT="$T" ./ops/runner.sh redo-cut 2026-11-10-시험편 --cut 2 --dry-run 2>&1)"; RC=$?
t  "gen-scenes --cut 2" "$OUT" "--cut 2"
t  "그림 승인(.approved)을 깨뜨린다고 말한다" "$OUT" "scenes/.approved"

# ⑤ ship · final — dry-run 명령 꼴
OUT="$(LT_ROOT="$T" ./ops/runner.sh ship 2026-11-10-시험편 --dry-run 2>&1)"
t  "ship-check.sh 를 부른다" "$OUT" "ship-check.sh"
t  "통과하면 표식을 쓴다고 말한다" "$OUT" ".ship-check.ok"
t  "ADR-0753 — 완성본도 R2 로(upload-r2.py reel.mp4 → .r2-video.json)" "$OUT" ".r2-video.json"
OUT="$(LT_ROOT="$T" ./ops/runner.sh final 2026-11-10-시험편 --dry-run --replace OLD123 2>&1)"; RC=$?
te "final dry-run 종료 0" "$RC" "0"
t  "캡션" "$OUT" "make-caption.py"
t  "캡션 자" "$OUT" "check-comment.py"
t  "자리" "$OUT" "next-slot.py"
t  "적재 — 채널 명시" "$OUT" "--channel BUFFER_CHANNEL_IG_KR"
t  "적재 — 옛 글 삭제" "$OUT" "--replace OLD123"

# ⑥ capture — 원장에 없는 편은 소리내어 실패 (test_capture_missing_ledger_fails_loud)
OUT="$(LT_ROOT="$T" ./ops/runner.sh capture 2026-11-10-시험편 --follows 3 --visits 4 2>&1)"; RC=$?
te "원장 없음 → 종료 4" "$RC" "4"
t  "이유 — 원장에 없는 편" "$OUT" "원장에 없는 편"
printf '{"slug":"2026-11-10-시험편","reach":100}' > "$T/data/insights/2026-11-10-시험편.json"
OUT="$(LT_ROOT="$T" ./ops/runner.sh capture 2026-11-10-시험편 --follows 3 --visits 4 --dry-run 2>&1)"; RC=$?
te "원장 있음 · dry-run 종료 0" "$RC" "0"
t  "log-insight 를 같은 시각 짝으로 부른다" "$OUT" "log-insight.py 2026-11-10-시험편 --follows 3 --visits 4"

# ⑦ skip — held 로 옮긴다 (실행 · 임시 루트)
OUT="$(LT_ROOT="$T" ./ops/runner.sh skip 2026-11-10-시험편 --json 2>&1)"; RC=$?
te "skip 종료 0" "$RC" "0"
[ -d "$T/output/held/2026-11-10-시험편" ] && [ ! -d "$T/output/drafts/2026-11-10-시험편" ] && echo "  ✓ held 로 옮겨졌다" || { echo "  ✗ 폴더가 안 옮겨졌다"; FAIL=1; }
t  "to_state held" "$OUT" '"to_state": "held"'

# ⑧ state · 모르는 서브커맨드 · 없는 폴더
OUT="$(LT_ROOT="$T" ./ops/runner.sh state 2026-11-10-시험편 --json 2>&1)"
t  "held 에서도 찾는다 · state 가 JSON 으로" "$OUT" '"slug": "2026-11-10-시험편"'
./ops/runner.sh bogus x >/dev/null 2>&1; RC=$?; te "모르는 서브커맨드 2" "$RC" "2"
LT_ROOT="$T" ./ops/runner.sh state 없는편 >/dev/null 2>&1; RC=$?; te "없는 폴더 2" "$RC" "2"

[ "$FAIL" -eq 0 ] && echo "PASS" || { echo "FAIL"; exit 1; }
