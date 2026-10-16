#!/usr/bin/env bash
# 머지 자격 판정기를 검사한다 (2026-09-02 신설 · ADR-0170).
#
# 🔴 여기서 재는 것은 «규칙»이 아니라 **그 규칙이 헛돌지 않는가**다.
#   이 게이트의 앞선 판(`branch-finish.sh` §③)은 규칙이 옳았는데 **한 줄도 안 걸렸다** —
#   한글 경로 때문에 grep 이 못 잡았고, 실패가 아니라 「통과」로 보였다. 그래서 이 시험의
#   1·2번은 «그 병이 실재한다»를 고정해 둔다. 고쳐 놓고 다시 깨지면 여기서 잡힌다.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 1

PASS=0; FAIL=0
t() { # t <이름> <실제> <기대정규식>
  if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"; PASS=$((PASS+1))
  else echo "  ✗ $1"; echo "      기대: $3"; echo "      실제: $2"; FAIL=$((FAIL+1)); fi
}

echo "▶ 한글 경로 회귀 — 이 레포는 편 폴더가 전부 한글이다"
# 🔴 git 은 **비ASCII 경로만** 따옴표로 감싼다. 그래서 옛 방식(`--name-only` + grep)은
#    ASCII 이름 하나(README.md)만 잡고 나머지를 통째로 놓쳤다 — 실측 654개 중 1개.
#    「0건이 나온다」가 아니라 **「ASCII 만 남는다」**가 정확한 진술이다.
OLD="$(git ls-files output/drafts/ 2>/dev/null | grep -c '^output/drafts/' || true)"
NEW="$(git ls-files -z output/drafts/ 2>/dev/null | tr '\0' '\n' | grep -c '^output/drafts/' || true)"
MISSED=$((NEW - OLD))
echo "     실측: 전체 $NEW · 옛 grep 이 잡은 것 $OLD · 놓친 것 $MISSED"
t "-z + NUL 분리가 전부 잡는다"                    "$NEW"    '^[1-9][0-9]*$'
t "옛 grep 은 대부분을 놓친다 (병이 실재한다)"      "$MISSED" '^[1-9][0-9]*$'
t "놓친 쪽이 잡은 쪽보다 많다"                     "$([ "$MISSED" -gt "$OLD" ] && echo yes)" '^yes$'

echo "▶ 명령 치환은 NUL 을 먹는다 — -z 를 쓰고도 틀리는 자리"
# `$(...)` 에 담으면 NUL 이 사라져 전부 한 덩어리가 된다. 초안이 이 버그를 갖고 있었다.
SUBST="$(git ls-files -z output/drafts/ 2>/dev/null)"
NUL_LEFT="$(printf '%s' "$SUBST" | tr -dc '\0' | wc -c | tr -d ' ')"
t "명령 치환 뒤에 NUL 이 남지 않는다 (그래서 쓰면 안 된다)" "$NUL_LEFT" '^0$'
t "premerge-check 는 명령 치환에 -z 를 담지 않는다" \
  "$(grep -c 'CHANGED=\"\$(git diff --name-only -z' scripts/premerge-check.sh || true)" '^0$'
t "premerge-check 는 read -r -d '' 로 받는다" \
  "$(grep -c "while IFS= read -r -d ''" scripts/premerge-check.sh || true)" '^[1-9]'

echo "▶ bash 3.2 (macOS 기본) 에서 돈다"
# 🔴 주석은 빼고 «실제로 쓰는지»만 본다 — 머리말이 「안 쓴다」고 적어 둔 것까지 세면
#    설명을 쓸수록 시험이 빨개진다(첫 판이 그랬다).
CODE="$(grep -v '^[[:space:]]*#' scripts/premerge-check.sh)"
t "mapfile -d 를 안 쓴다"  "$(printf '%s' "$CODE" | grep -c 'mapfile -d' || true)" '^0$'
t "declare -A 를 안 쓴다"  "$(printf '%s' "$CODE" | grep -c 'declare -A'  || true)" '^0$'
t "문법이 통과한다"        "$(bash -n scripts/premerge-check.sh 2>&1; echo rc=$?)" 'rc=0'

echo "▶ 편 산출물은 «막지 않고 적는다» · 품질은 ship-check 가 하드로 본다 (ADR-0177)"
t "output/drafts 를 본다"            "$(grep -c 'output/drafts/\*' scripts/premerge-check.sh || true)" '^[1-9]'
# 🔴 되돌림 방지 — 2026-09-02 아침에 여기에 «편이 걸리면 머지 안 함»이 있었고 같은 날
#    오후에 걷었다(ADR-0177). 되살아나면 사용자 지시(「머지도 시스템이 해야해」)가
#    조용히 뒤집힌다. **없는 것을 재는 단언**이라 지우면 이 시험이 통째로 무력해진다.
t "편이 걸렸다고 막지 않는다"        "$(printf '%s' "$CODE" | grep -c 'fail "편 산출물' || true)" '^0$'
t "무엇이 실려 가는지는 적는다"      "$(grep -c '이 머지가 싣고 가는 편' scripts/premerge-check.sh || true)" '^[1-9]'
# 🔴 ship-check 에 «승인했으니 봐준다» 탈출구가 다시 생기면 안 된다. 자동 머지가 열린
#    지금은 알릴 사람이 없어서, 경고로 두면 그냥 안 걸리는 것과 같다.
t "ship-check 에 MERGE_CONTENT 탈출구가 없다" \
  "$(printf '%s' "$CODE" | grep -c 'MERGE_CONTENT.*=.*"1"' || true)" '^0$'
t "ship-check 실패는 fail 로 센다"   "$(printf '%s' "$CODE" | grep -c 'fail "ship-check 실패' || true)" '^[1-9]'
# 🔴 «모르는 인자»로 죽이지 않는다 — 문서·기억에 남은 --merge-content 가 갑자기 실패하면
#    사람은 생짜 git 으로 돌아간다(CLAUDE.md §커밋 위생 8).
t "--merge-content 를 여전히 받는다" "$(printf '%s' "$CODE" | grep -c '\-\-merge-content)' || true)" '^[1-9]'

echo "▶ 합친 상태에서 잰다 — 이 스크립트의 존재 이유"
t "base 가 조상인지 본다" "$(grep -c 'merge-base --is-ancestor' scripts/premerge-check.sh || true)" '^[1-9]'

echo "▶ 판정 로직을 복사하지 않는다 — 기존 검사기를 부르기만 한다"
t "check-harness.py 를 부른다"       "$(grep -c 'python3 scripts/check-harness.py' scripts/premerge-check.sh || true)" '^[1-9]'
t "ship-check.sh 를 부른다"          "$(grep -c 'ship-check.sh' scripts/premerge-check.sh || true)" '^[1-9]'
t "짝 시험 규칙이 있다(.test.sh)"    "$(grep -c '\.test\.sh' scripts/premerge-check.sh || true)" '^[1-9]'

echo "▶ ⓕ 짝 시험은 scripts/ 밖도 본다 — ops/*.py · ops/*.sh · ops/*/*.html (2026-10-16)"
# 🔴 왜: 2026-10-16 부터 ops/ 에 짝 시험이 생겼다(ops/room.test.sh · ops/install-schedule.test.sh ·
#    ops/runner.test.sh · ops/cockpit/index.test.sh). ⓕ 는 `scripts/*` 만 봐서 그것들이 머지 때
#    **한 번도 안 돌았다** — 실패가 아니라 «무성한 통과»다(CLAUDE.md §세션이 여럿이다 8).
# 🔴 규칙을 grep 으로 베끼지 않고 **진짜 게이트를 임시 레포에 놓고 돌린다** — «돌았나»를 잰다.
#    가짜 짝 시험 각각이 자기 이름을 ran.log 에 적는다. 게이트는 check-harness 가 없어 exit 1 로
#    끝나지만 ⓕ 는 그 앞에서 돈다(구조 게이트 ⓑ·ⓒ 만 통과하면 된다).
#    LT_IN_PREMERGE 는 **비운다** — 임시 레포엔 premerge-check.test.sh 가 없어 재귀가 없고,
#    비우지 않으면 게이트 «안»에서 불렸을 때 사본이 재진입 가드로 바로 빠져 이 시험이 헛돈다.
_ROOT="$PWD"
_PT="$(mktemp -d)"
_PT_OUT="$(
  cd "$_PT" && git init -q -b base . && git config user.email t@t.t && git config user.name t \
  && mkdir -p scripts/_archive ops/cockpit && cp "$_ROOT/scripts/premerge-check.sh" scripts/ \
  && git add scripts && git commit -qm base && git switch -qc feat \
  && for f in scripts/x.sh ops/y.sh ops/z.py ops/cockpit/index.html scripts/_archive/w.sh; do
       printf '#\n' > "$f"
       printf 'echo "$0" >> ran.log\n' > "${f%.*}.test.sh"
     done \
  && printf 'echo "$0" >> ran.log\n' > ops/v.test.sh \
  && git add scripts ops && git commit -qm feat \
  && LT_IN_PREMERGE= bash scripts/premerge-check.sh --base base 2>&1
)"
_RAN="$(cat "$_PT/ran.log" 2>/dev/null || true)"
t "임시 게이트가 ⓕ 까지 간다 (구조 게이트 통과)"            "$_PT_OUT" '▶ scripts/x\.test\.sh'
t "scripts/x.sh → scripts/x.test.sh (기존 규칙이 그대로 산다)"  "$_RAN" 'scripts/x\.test\.sh'
t "ops/y.sh → ops/y.test.sh"                                   "$_RAN" 'ops/y\.test\.sh'
t "ops/z.py → ops/z.test.sh"                                   "$_RAN" 'ops/z\.test\.sh'
t "ops/cockpit/index.html → ops/cockpit/index.test.sh"         "$_RAN" 'ops/cockpit/index\.test\.sh'
t "ops/v.test.sh 자신을 고치면 그것을 돈다"                     "$_RAN" 'ops/v\.test\.sh'
t "scripts/_archive/ 는 여전히 뺀다"  "$(printf '%s' "$_RAN" | grep -c '_archive' || true)" '^0$'
rm -rf "$_PT"

echo "▶ 재진입 가드 — 자기 자신을 돌리면 안 끝나던 자리"
t "premerge-check 에 재진입 가드가 있다" \
  "$(grep -c 'LT_IN_PREMERGE' scripts/premerge-check.sh || true)" '^[1-9]'
t "짝 시험에 표식을 넘긴다" \
  "$(grep -c 'LT_IN_PREMERGE=1 bash' scripts/premerge-check.sh || true)" '^[1-9]'
t "재진입하면 즉시 빠진다" \
  "$(LT_IN_PREMERGE=1 ./scripts/premerge-check.sh 2>&1; echo rc=$?)" 'rc=0'

echo "▶ branch-finish 와의 배선"
t "branch-finish 가 premerge-check 를 부른다" \
  "$(grep -c 'premerge-check.sh' scripts/branch-finish.sh || true)" '^[1-9]'
t "branch-finish 는 ship-check 를 직접 안 부른다 (premerge 로 옮겼다)" \
  "$(grep -c '^\s*if ! ./scripts/ship-check.sh' scripts/branch-finish.sh || true)" '^0$'
t "--no-merge 가 있다"       "$(grep -c '\-\-no-merge' scripts/branch-finish.sh || true)" '^[1-9]'
t "머지 뒤 도달을 실측한다"  "$(grep -c 'is-ancestor HEAD origin/main' scripts/branch-finish.sh || true)" '^[1-9]'
t "draft 는 머지하지 않는다" "$(grep -c 'draft PR 입니다 — 머지하지 않습니다' scripts/branch-finish.sh || true)" '^[1-9]'
# 🔴 `--delete-branch` 는 로컬을 main 으로 옮긴다 — 워크트리를 쓰는 이 레포에선 머지가
#    통째로 죽는다(2026-09-02 실측: "fatal: 'main' is already used by worktree").
t "gh pr merge 에 --delete-branch 를 안 쓴다" \
  "$(grep -c 'pr merge .*--delete-branch' scripts/branch-finish.sh || true)" '^0$'
t "원격 브랜치는 따로 지운다" \
  "$(grep -c 'push origin --delete' scripts/branch-finish.sh || true)" '^[1-9]'
# 🔴 gh 가 «실패»라고 해도 상태를 재고 말한다 — 틀린 실패 보고는 틀린 성공 보고만큼 비싸다.
t "머지 실패 보고 전에 상태를 잰다" \
  "$(grep -c 'gh 는 실패라고 했지만' scripts/branch-finish.sh || true)" '^[1-9]'

echo "▶ 실제 실행 — 지금 브랜치에서 판정이 돈다"
# 🔴 게이트 «안»에서 불렸으면 이 절을 건너뛴다 — 안 그러면 서로를 부르며 안 끝난다.
if [ -n "${LT_IN_PREMERGE:-}" ]; then
  echo "  ⏭ premerge-check 안에서 도는 중이라 건너뜁니다 (재귀 방지)"
else
OUT="$(./scripts/premerge-check.sh 2>&1)"; RC=$?
t "판정이 끝까지 돈다"       "$OUT" '머지 자격'
t "바뀐 파일 수를 센다"      "$OUT" '바뀐 파일 [0-9]+개'
t "exit 가 0 또는 1 이다"    "$RC"  '^[01]$'
fi

echo
if [ "$FAIL" -gt 0 ]; then echo "❌ $FAIL 건 실패 · $PASS 건 통과"; exit 1; fi

echo "▶ ship-check 는 «빌드»를 지킨다 (ADR-0472)"
# 🔴 왜 있나 (2026-09-21 실측): 예약된 9편의 **캡션만** 고치는 브랜치가 ship-check 에
#   막혔다. 실패 내용은 전부 캡션과 무관한 **기존 결함**이었고(잘그렸네 14건 · 저리가
#   5건 — 산출물을 다 채운 뒤에도), 통과시키려면 **이미 승인되고 예약된 영상을 다시
#   구워야** 했다. ship-check 가 보는 것은 «A 를 고쳤는데 파생 B 가 낡았나»인데
#   `caption.txt` 에는 파생이 하나도 없다.
# 🔴 **ADR-0177 을 뒤집지 않는다** — 빌드 입력이 하나라도 바뀌면 여기는 그대로 하드다.
#   아래 ②·③·④ 가 그 자리를 못 박는다. 특히 ④(모르면 켠다)가 빠지면 이 완화는 구멍이 된다.
_SBQ="scripts/_sb_build_diff.py"
_TMPSB="$(mktemp -d)"; trap 'rm -rf "$_TMPSB"' EXIT
_cls() { if python3 "$_SBQ" "$1" "$2" >/dev/null 2>&1; then echo skip; else echo gate; fi; }

_EP="$(git ls-files -z 'output/drafts/*/storyboard.json' | tr '\0' '\n' | head -1)"
if [ -n "$_EP" ]; then
  cp "$_EP" "$_TMPSB/keep.json"
  t "안 바뀐 대본은 건너뛴다"                "$(_cls HEAD "$_EP")" '^skip$'
  python3 - "$_EP" <<'PYA'
import json, io, sys
p = sys.argv[1]; d = json.load(open(p, encoding="utf-8"))
d.setdefault("meta", {})["captionResearch"] = {"cite": "X et al., J, 2020"}
io.open(p, "w", encoding="utf-8").write(json.dumps(d, ensure_ascii=False, indent=1))
PYA
  # rcard 컷이 있는 편이면 연구 메타도 화면이 되므로 gate 가 맞다 — 둘 다 허용한다
  t "연구 메타만 바뀌면 건너뛰거나(rcard 없음) 켠다(rcard 있음)" "$(_cls HEAD "$_EP")" '^(skip|gate)$'
  python3 - "$_EP" <<'PYB'
import json, io, sys
p = sys.argv[1]; d = json.load(open(p, encoding="utf-8"))
if d.get("cuts"): d["cuts"][0]["sec"] = 99
io.open(p, "w", encoding="utf-8").write(json.dumps(d, ensure_ascii=False, indent=1))
PYB
  t "cuts 타이밍이 바뀌면 **게이트를 켠다**"  "$(_cls HEAD "$_EP")" '^gate$'
  cp "$_TMPSB/keep.json" "$_EP"
fi
t "못 읽는 대본은 **게이트를 켠다** (fail-closed)" "$(_cls HEAD 'output/drafts/없는편/storyboard.json')" '^gate$'
# 🔴 판정기가 실제로 배선돼 있나 — 상수만 있고 안 쓰이면 조용히 헛돈다
t "premerge 가 BUILD_EPS 로 ship-check 를 돈다" \
  "$(grep -c 'BUILD_EPS.*tr' scripts/premerge-check.sh)" '^[1-9]'
t "건너뛴 편을 ⓘ 로 말한다"                   \
  "$(grep -c 'ship-check 를 건너뜁니다' scripts/premerge-check.sh)" '^[1-9]'

echo "✅ 전부 통과 ($PASS 건)"
