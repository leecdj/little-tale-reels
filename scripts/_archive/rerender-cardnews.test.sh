#!/usr/bin/env bash
# 9:16 자막 계획 배선(②-b)이 **제 조건에서만** 도는지 본다 (2026-08-27 신설).
#
# 왜 있나: 2026-08-27 까지 `plan-scene-subtitle.py` 를 **부르는 데가 한 곳도 없었다.**
#   조리법(`make-reel/SKILL.md`)에도 이 스크립트에도 없어서, 9:16 을 조리법대로 구우면
#   자막 자리·색·크기를 아무도 안 정했다 — 연한 지면에 흰 글자가 그대로 나갔다
#   (실측 1.69:1 · 1.41:1 · 큰 글자 기준 3:1). **실패가 아니라 조용히 옛 규격이었다.**
#   재고 두 편에 계획 파일이 있던 건 사람이 손으로 돌려서다. 근거 = ADR-0105.
#   🔴 이 시험이 지키는 것 셋:
#     ① 배선이 **사라지면** 빨개진다 (블록 자체를 원문에서 찾는다)
#     ② 조건이 **틀어지면** 빨개진다 (4:5·a4 에 걸리거나, 9:16 에서 안 도는 것)
#     ③ `--only` 경고가 **늘 뜨거나 아예 안 뜨면** 빨개진다 (늘 뜨는 경고는 안 읽힌다)
#
# 🔴 렌더·서버·브라우저를 안 띄운다. 이 스크립트는 Chrome 과 서버를 잡는데, 세션이 여럿인
#    레포에서 시험이 그걸 잡으면 남의 렌더를 깬다 (CLAUDE.md §커밋 위생 4).
#    그래서 **②-b 블록만 원문에서 떼어** 스텁으로 돌린다 — 복사본이 아니라 진짜 코드다.
set -uo pipefail
cd "$(dirname "$0")/.."
PASS=0; FAIL=0
ok(){ echo "  ✓ $1"; PASS=$((PASS+1)); }
ng(){ echo "  ✗ $1"; FAIL=$((FAIL+1)); }

REALPY="$(command -v python3)"
BLOCK="$(sed -n '/^# ── 2-b\./,/^fi$/p' scripts/rerender-cardnews.sh)"
if [ -z "$BLOCK" ] || ! printf '%s' "$BLOCK" | grep -q "plan-scene-subtitle.py"; then
  ng "②-b 자막 계획 배선이 rerender-cardnews.sh 에 없습니다 — 9:16 자막이 옛 규격으로 나갑니다"
  echo "── $PASS 통과 · $FAIL 실패"; exit 1
fi
ok "②-b 배선이 rerender-cardnews.sh 에 있다"

plan(){   # $1=파일 $2=1장의 칸 — 두 장짜리 계획을 만든다
  cat > "$1" <<JSON
{"slots":{},"rows":[{"i":0,"at":"t","ground":"light","px":62},
                    {"i":1,"at":"$2","ground":"dark","px":70}]}
JSON
}

# 한 판: $1=RATIO $2=ONLY $3=옛 1장 칸("" 면 계획 없음) $4=새 1장 칸 → "호출:경고"
run(){
  local ratio="$1" only="$2" was="$3" now="$4"
  local d; d="$(mktemp -d)"
  [ -n "$was" ] && plan "$d/.subtitle-plan.json" "$was"
  plan "$d/.newplan" "$now"
  (
    RATIO="$ratio"; ONLY="$only"; FOLDER="$d"; PY="$REALPY"
    # 계획기는 안 부른다 — 부른 사실만 적고, 계획 파일이 갱신된 것처럼 꾸민다
    python3(){ echo CALLED >> "$d/.calls"; cp "$d/.newplan" "$d/.subtitle-plan.json"; return 0; }
    eval "$BLOCK" > "$d/.out" 2>&1
  )
  local called=no warned=no
  [ -f "$d/.calls" ] && called=yes
  grep -q "🔺" "$d/.out" 2>/dev/null && warned=yes
  echo "$called:$warned"
  rm -rf "$d"
}

expect(){ [ "$3" = "$2" ] && ok "$1" || ng "$1 — 기대 $2 / 실제 $3"; }

expect "4:5 에는 자막 계획을 안 건다 (계획기는 1080×1920 고정)" \
       "no:no"   "$(run ""     ""  ""  b)"
expect "a4 에도 안 건다" \
       "no:no"   "$(run "a4"   ""  ""  b)"
expect "9:16 전장이면 자막 계획을 돌린다" \
       "yes:no"  "$(run "9x16" ""  ""  b)"
expect "9:16 --only 여도 돌린다 (건너뛰면 그 한 장이 옛 계획으로 구워진다)" \
       "yes:no"  "$(run "9x16" "0" b   b)"
expect "🔴 --only 인데 «안 굽는 장»의 계획이 갈리면 알린다" \
       "yes:yes" "$(run "9x16" "0" b   tr)"
expect "🔴 갈린 게 «굽는 장» 뿐이면 안 알린다 (늘 뜨는 경고는 안 읽힌다)" \
       "yes:no"  "$(run "9x16" "1" b   tr)"

# ── ⑥-b 자막 대비 게이트 ────────────────────────────────────────────
B6="$(sed -n '/^# ── 6-b\./,/^fi$/p' scripts/rerender-cardnews.sh)"
if [ -z "$B6" ] || ! printf '%s' "$B6" | grep -q "check-scene-subtitle.py"; then
  ng "⑥-b 자막 대비 게이트가 rerender-cardnews.sh 에 없습니다 — 대비 결함이 그냥 나갑니다"
else
  ok "⑥-b 게이트가 rerender-cardnews.sh 에 있다"
  # $1=RATIO $2=검사기 종료코드 → "호출됐나:RENDER_OK"
  run6(){
    local d; d="$(mktemp -d)"; echo "$2" > "$d/.rc"
    local got
    got=$( (
      RATIO="$1"; FOLDER="$d"; RENDER_OK=0
      python3(){ echo CALLED >> "$d/.calls"; return "$(cat "$d/.rc")"; }
      eval "$B6" >/dev/null 2>&1
      echo "$RENDER_OK"
    ) )
    local called=no; [ -f "$d/.calls" ] && called=yes
    echo "$called:$got"; rm -rf "$d"
  }
  expect "4:5 에는 자막 대비를 안 건다" \
         "no:0"  "$(run6 ""     1)"
  expect "9:16 이면 자막 대비를 건다" \
         "yes:0" "$(run6 "9x16" 0)"
  expect "🔴 자막 대비가 떨어지면 **종료코드에 실린다** (화면에만 찍히면 아무도 안 본다)" \
         "yes:1" "$(run6 "9x16" 1)"
fi

# ── 요약 블록에 도달하는가 ──────────────────────────────────────────
# 🔴 2026-08-27 까지 `exit $RENDER_OK` 가 요약 블록 **위**에 있어서 그 아래가 통째로
#    도달 못 했다. 거기서 읽던 `TEXT_OK` 는 아무 데도 안 쓰이는 값이었다.
#    같은 병이 재발하면(누가 exit 을 위로 올리면) 여기서 빨개진다.
_sum=$(grep -n '재렌더 완료' scripts/rerender-cardnews.sh | head -1 | cut -d: -f1)
_ex=$(grep -n '^exit \$RENDER_OK' scripts/rerender-cardnews.sh | head -1 | cut -d: -f1)
if [ -n "$_sum" ] && [ -n "$_ex" ] && [ "$_ex" -gt "$_sum" ]; then
  ok "요약 블록이 exit 보다 위에 있다 (도달한다)"
else
  ng "요약 블록이 exit 뒤에 있습니다 — 도달 못 합니다 (요약 ${_sum:-없음} · exit ${_ex:-없음})"
fi
# 🔴 주석은 빼고 «코드»만 본다 — 위 주석이 TEXT_OK 를 «설명»하고 있어서, 그냥 grep 하면
#    설명글이 자기를 신고한다(첫 판이 그랬다).
grep -v '^[[:space:]]*#' scripts/rerender-cardnews.sh | grep -q 'TEXT_OK' \
  && ng "TEXT_OK 가 되살아났습니다 — ② 결과는 종료코드에 안 싣기로 했습니다(사용자 확정)" \
  || ok "TEXT_OK 가 코드에 없다 (② 는 보고만 한다)"

echo "── $PASS 통과 · $FAIL 실패"
[ "$FAIL" -eq 0 ]
