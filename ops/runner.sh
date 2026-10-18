#!/usr/bin/env bash
# 러너 — 조종간의 승인 하나를 공정 하나로 바꾼다. **결정적인 조각만** 든다 (설계서 §3-8 · P2 Task 3 · ADR-0713).
#
#   ./ops/runner.sh script   <슬러그>                 대본 승인 기록(approve-script) → 그림 굽기(gen-scenes) — 이미 있으면 안 굽는다
#   ./ops/runner.sh pictures <슬러그>                 그림 승인 기록(approve-scenes)만 — 굽기는 러너 스킬이 make-reel Phase 5~6 으로
#   ./ops/runner.sh redo-cut <슬러그> --cut N         한 컷만 다시 굽기 · 그림 승인(.approved)은 깨진다
#   ./ops/runner.sh ship     <슬러그>                 ship-check 통과하면 .ship-check.ok 표식
#   ./ops/runner.sh final    <슬러그> [--replace <옛 post_id>]   캡션 → 캡션 자 → 자리 → publish-buffer(--channel · --replace)
#   ./ops/runner.sh skip     <슬러그>                 output/held/ 로 치운다
#   ./ops/runner.sh capture  <슬러그> --follows N --visits N     사장님이 성과판에 적은 숫자를 원장에(log-insight)
#   ./ops/runner.sh state    <슬러그>                 폴더 상태(11단계) 한 낱말
#   공통: --dry-run(부를 명령만 찍는다) · --json(결과 한 줄) · LT_ROOT(편 폴더·원장 루트 · 시험용) · LT_RUNNER_ALLOW_BRANCH=1(시험·개발)
#         LT_RUNNER_FAKE_BRANCH=<이름>(시험 전용 · 본 체크아웃 브랜치를 꾸민다 — 짝 시험이 main 체크아웃에서도 같은 답을 내게 · 리뷰 #3)
#         LT_RUNNER_FAKE_HEAD / LT_RUNNER_FAKE_ORIGIN_MAIN=<sha>(시험 전용 · HEAD == origin/main 판정을 꾸민다 · 2026-10-18)
#
# 🔴 첫 줄에서 본 체크아웃이 main 이 아니면 **아무것도 안 하고** 9 로 끝난다 — 옛 스크립트로 굽거나 없는 스크립트를 부른다
#    (2026-10-16 현재 본 체크아웃은 feat/profile-link-goes-live · 커밋 위생 2 라 러너가 옮기지 않는다).
# 🔴 공장은 안 고친다 — 부르기만 한다. 그 안의 게이트(❌61 · 그림 승인 없이 크레딧 0 · ship-check 하드 · A29~33)가 그대로 돈다.
# 🔴 git 을 쓰지 않는다. 폴더에만 쓴다.
# 종료코드: 0 · 1 공정 실패 · 2 사용법/폴더 없음 · 3 redo-cut 에 --cut 없음 · 4 원장에 없는 편(capture) · 9 main 아님
set -uo pipefail
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ROOT="${LT_ROOT:-$REPO}"
CHANNEL_KR="BUFFER_CHANNEL_IG_KR"

CMD="${1:-}"; SLUG="${2:-}"; shift 2 2>/dev/null || true
DRY=0; JSON=0; CUT=""; REPLACE=""; FOLLOWS=""; VISITS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --dry-run) DRY=1; shift ;;
    --json) JSON=1; shift ;;
    --cut) CUT="${2:-}"; shift 2 ;;
    --replace) REPLACE="${2:-}"; shift 2 ;;
    --follows) FOLLOWS="${2:-}"; shift 2 ;;
    --visits) VISITS="${2:-}"; shift 2 ;;
    *) echo "❌ 모르는 옵션: $1" >&2; exit 2 ;;
  esac
done

FROM=""; TO=""; NOTE=""; ASSETS=""; OK=true
finish() { # finish <exit>
  local rc="$1"
  [ "$rc" -eq 0 ] || OK=false
  if [ "$JSON" -eq 1 ]; then
    python3 - "$SLUG" "$CMD" "$OK" "$FROM" "$TO" "$NOTE" "$rc" "$ASSETS" <<'PY'
import json, sys
slug, cmd, ok, fr, to, note, rc, assets = sys.argv[1:9]
print(json.dumps({"slug": slug, "cmd": cmd, "ok": ok == "true", "from_state": fr or None, "to_state": to or None,
                  "assets": [a for a in assets.split("\n") if a], "note": note, "exit": int(rc)}, ensure_ascii=False))
PY
  fi
  exit "$rc"
}
say() { echo "$*"; }
run() { # run <설명> <명령...>  — dry 면 찍고, 아니면 돌린다
  local what="$1"; shift
  if [ "$DRY" -eq 1 ]; then say "$ $*   # $what"; return 0; fi
  say "▶ $what"; "$@"
}

# ── 0) 안전 — 돌리는 코드가 origin/main 인가 ──────────────────────────────
# 🔴 2026-10-18: 판정은 브랜치 **이름**이 아니라 **HEAD == origin/main** 이다. 러너는 자기 워크트리(.claude/worktrees/cockpit-main ·
#    브랜치 runner-main · 매 실행 ff-only 로 맞춘다)에서 돌고, 본 체크아웃이 남의 브랜치여도 상관없다 — 이틀간 본 체크아웃이
#    feat/… 에 서 있어 러너가 48번 첫 줄에서 멈췄다(0 데이터). `main` 이라는 이름은 그대로 통과(본 체크아웃이 main 일 때).
BR="${LT_RUNNER_FAKE_BRANCH:-$(git -C "$REPO" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "?")}"
if [ "$BR" != "main" ] && [ -z "${LT_RUNNER_ALLOW_BRANCH:-}" ]; then
  HEAD_SHA="${LT_RUNNER_FAKE_HEAD:-$(git -C "$REPO" rev-parse HEAD 2>/dev/null || echo "?")}"
  MAIN_SHA="${LT_RUNNER_FAKE_ORIGIN_MAIN:-$(git -C "$REPO" rev-parse origin/main 2>/dev/null || echo "-")}"
  if [ "$HEAD_SHA" != "$MAIN_SHA" ]; then
    echo "🔴 돌리는 코드가 origin/main 이 아니에요($BR · HEAD ${HEAD_SHA:0:7} ≠ origin/main ${MAIN_SHA:0:7}) — 러너를 멈춥니다. 옛 스크립트로 굽거나 없는 스크립트를 부르게 돼요. 러너 워크트리를 먼저 맞추세요: git fetch origin && git merge --ff-only origin/main" >&2
    NOTE="$BR · HEAD ≠ origin/main"; finish 9
  fi
fi
case "$CMD" in script|pictures|redo-cut|ship|final|skip|capture|state) ;; *) echo "❌ 사용법: $(sed -n 4,12p "$0" | sed 's/^# *//')" >&2; exit 2 ;; esac
[ -n "$SLUG" ] || { echo "❌ 슬러그가 필요합니다" >&2; exit 2; }

# ── 1) 편 폴더 — drafts → held ─────────────────────────────────────────────
D=""
for base in "$ROOT/output/drafts" "$ROOT/output/held"; do [ -d "$base/$SLUG" ] && { D="$base/$SLUG"; break; }; done
[ -n "$D" ] || { echo "❌ 편 폴더가 없어요: output/drafts/$SLUG (held 에도 없음)" >&2; NOTE="폴더 없음"; finish 2; }
state_of() { python3 - "$REPO/scripts/export-episodes.py" "$1" <<'PY'
import importlib.util, sys
spec = importlib.util.spec_from_file_location("exp", sys.argv[1]); exp = importlib.util.module_from_spec(spec); spec.loader.exec_module(exp)
print(exp.folder_state(sys.argv[2]))
PY
}
FROM="$(state_of "$D")"
pngs() { ls "$D"/scenes/cut*.png 2>/dev/null | sed "s#^$ROOT/##" || true; }

case "$CMD" in
  state)
    TO="$FROM"; say "$SLUG · $FROM"; finish 0 ;;

  script)
    run "대본 승인 기록" "$REPO/scripts/approve-script.sh" "$D" || { NOTE="approve-script 실패"; finish 1; }
    if [ -n "$(pngs)" ]; then
      NOTE="그림이 이미 있다 — 다시 안 굽는다(멱등)"; say "· $NOTE"
    else
      run "컷 그림 굽기 (Gemini · 편당 약 \$X · 재생성률 포함 더 들 수 있다)" "$REPO/scripts/gen-scenes.sh" "$D" || { NOTE="gen-scenes 실패"; finish 1; }
    fi
    ASSETS="$(pngs)"; TO="pictured"; finish 0 ;;

  pictures)
    run "그림 승인 기록 (해시)" "$REPO/scripts/approve-scenes.sh" "$D" || { NOTE="approve-scenes 실패"; finish 1; }
    NOTE="굽기(클립·음성·합성·재검수·ship-check)는 러너 스킬이 make-reel Phase 5~6 으로 — 끝나면 runner.sh ship"
    TO="pictures-approved"; finish 0 ;;

  redo-cut)
    [ -n "$CUT" ] || { echo "❌ redo-cut 에는 --cut N 이 필요합니다" >&2; NOTE="--cut 없음"; finish 3; }
    say "· 그림 승인(scenes/.approved)이 깨진다 — 한 장이 바뀌면 해시가 달라진다(CLAUDE.md)"
    if [ "$DRY" -eq 1 ]; then say "$ rm -f -- $D/scenes/.approved"; else rm -f -- "$D/scenes/.approved"; fi
    run "컷 $CUT 만 다시 굽기" "$REPO/scripts/gen-scenes.sh" "$D" --cut "$CUT" || { NOTE="gen-scenes --cut $CUT 실패"; finish 1; }
    ASSETS="$(pngs)"; TO="pictured"; NOTE="컷 $CUT 다시 구움 · 그림 승인 다시 필요"; finish 0 ;;

  ship)
    say "· 통과하면 $D/.ship-check.ok 표식을 쓴다 (export-episodes 가 ship-checked 로 읽는다)"
    if run "게시 전 점검 (하드)" "$REPO/scripts/ship-check.sh" "$D"; then
      [ "$DRY" -eq 1 ] || date '+%Y-%m-%dT%H:%M%z' > "$D/.ship-check.ok"
      [ -f "$D/reel.mp4" ] && ASSETS="output/${D#$ROOT/output/}/reel.mp4"
      TO="ship-checked"; finish 0
    else NOTE="ship-check 실패 — 완성본을 못 올린다"; finish 1; fi ;;

  final)
    run "캡션 v7 이야기형" python3 "$REPO/scripts/make-caption.py" "$D" || { NOTE="make-caption 실패"; finish 1; }
    run "캡션 자 A29~A33" python3 "$REPO/scripts/check-comment.py" "$D" || { NOTE="check-comment 반려"; finish 1; }
    if [ "$DRY" -eq 1 ]; then AT="<next-slot>"; say "$ python3 $REPO/scripts/next-slot.py --kind reel --from-buffer   # 자리"
    else AT="$(python3 "$REPO/scripts/next-slot.py" --kind reel --from-buffer 2>/dev/null)" || true
      [ -n "$AT" ] || { NOTE="next-slot 이 자리를 못 골랐다"; finish 1; }; fi
    run "Buffer 적재 (= 승인 · ADR-0186)" "$REPO/scripts/publish-buffer.sh" "$D" --at "$AT" --channel "$CHANNEL_KR" ${REPLACE:+--replace "$REPLACE"} \
      || { NOTE="publish-buffer 실패"; finish 1; }
    TO="queued"; NOTE="적재 $AT${REPLACE:+ · 옛 글 $REPLACE 삭제 요청}"; finish 0 ;;

  skip)
    mkdir -p "$ROOT/output/held"
    if [ "$DRY" -eq 1 ]; then say "$ mv $D $ROOT/output/held/"; else mv "$D" "$ROOT/output/held/" || { NOTE="mv 실패"; finish 1; }; fi
    TO="held"; NOTE="output/held/ 로 치움"; finish 0 ;;

  capture)
    [ -n "$FOLLOWS$VISITS" ] || { echo "❌ capture 에는 --follows 나 --visits 가 필요합니다" >&2; finish 2; }
    [ -f "$ROOT/data/insights/$SLUG.json" ] || { echo "❌ 원장에 없는 편이에요 — data/insights/$SLUG.json 이 없어요. 수집기가 먼저 매핑해야 적을 수 있어요." >&2; NOTE="원장에 없는 편"; finish 4; }
    run "손 실측을 원장에 (같은 시각 짝)" python3 "$REPO/scripts/log-insight.py" "$SLUG" ${FOLLOWS:+--follows "$FOLLOWS"} ${VISITS:+--visits "$VISITS"} \
      || { NOTE="log-insight 실패"; finish 1; }
    TO="$FROM"; NOTE="follows=${FOLLOWS:-—} visits=${VISITS:-—}"; finish 0 ;;
esac
