#!/usr/bin/env bash
# 🔴 **클립을 태우기 전에 반드시 통과해야 하는 관문.** 한 명령으로 전부 검사한다.
#
# 왜 생겼나 (2026-08-18):
# 검사가 스크립트 넷에 흩어져 있어서 **순서를 어기기 쉬웠다.** 실제로 두 번 어겼다 —
#   ① 1호: 컷0 클립을 규격만 보고 「통과」라고 보고 → 사용자가 보자마자 「화면이 비었다」
#   ② F3 1호: 층 2 검수를 건너뛰고 그림 4장을 먼저 보냄 (4장 다 미달이었다)
# 지시가 문서에 있었지만 **한 명령으로 묶여 있지 않으면 사람도 AI도 건너뛴다.**
#
# 🔴 왜 «클립 앞»인가 — 되돌리기 비용이 여기서 100배 뛴다:
#     그림 1장 $X  ·  클립 1개 7.5크레딧 $X  ·  8컷 재생성 $X
#   그림 단계에서 잡으면 몇 센트, 클립 뒤에 잡으면 편 전체를 다시 태운다.
#
# 검사 (번호는 실행 순서다 — 4-5·6 은 몽타주·짝 검사라 목록에 없다):
#   1. 계약        check-storyboard.py   대본이 문법을 지켰나 (S1~S28)
#   2. 프레임 렌더  render-reel-frames.sh 자막·제목·판·카드가 실제로 그려지나
#   3. 픽셀 게이트  check-render.py --reel 규격대로 그려졌나 (R11-1~9)
#   4. 층 2 검수    check-layer2.py       **컷마다 눈으로 본 판정이 기록됐나**
#   5. 짝-움직임    check-pair-motion.py  **자막이 약속한 움직임이 두 그림에 담겼나**
#
# 사용법: gate-clips.sh output/drafts/{슬러그}
# 종료 코드: 0 = 클립 태워도 된다 · 1 = 아직 안 된다
set -uo pipefail

# 🔴 실행 중 편집 방어 (2026-08-19 · 발행 세션 실측: 내가 이 파일을 고치는 사이 그쪽
#    실행이 「line 46: 를: command not found」로 죽었다 — bash 는 스크립트를 통째로 읽지
#    않고 **바이트 오프셋으로 이어 읽어서**, 실행 중에 내용이 바뀌면 옛 오프셋이 새 내용의
#    글자 중간을 가리킨다. 더 나쁜 건 exit 0 으로 «반쯤 된 채» 끝난다는 것 — 프레임은
#    새것인데 mp4 는 옛것이었다. 그래서 시작하자마자 **자기를 임시본으로 복사해 exec** 한다.
#    사본은 스크립트 위치가 다르므로 LT_ROOT 로 레포 루트를 물려준다 (CLAUDE.md ④ 의 변종:
#    포트·임시파일만이 아니라 **스크립트 파일 자체**도 세션 간 공유 자원이다).
if [ -z "${LT_SELF:-}" ]; then
  LT_ROOT="${LT_ROOT:-$(cd "${LT_ROOT:-$(dirname "$0")/..}" && pwd)}"
  _self="$(mktemp "${TMPDIR:-/tmp}/lt-self.$$.XXXXXX")"
  cp "$0" "$_self"
  LT_SELF=1 LT_ROOT="$LT_ROOT" exec bash "$_self" "$@"
fi
rm -f "$0" 2>/dev/null || true   # 사본은 fd 로 이미 열려 있어 지워도 끝까지 돈다
unset LT_SELF                    # 🔴 자식 스크립트도 자기 가드를 타야 한다 — 물려주면 자식은 무방비다
DIR="${1:?폴더 경로가 필요합니다}"
ROOT="${LT_ROOT:?}"; cd "$ROOT"   # 가드가 항상 물려준다 — 사본 위치로 파생하면 깨진다
FAIL=0

step() { # step <번호> <이름> <명령...>
  local n="$1" name="$2"; shift 2
  printf '\n▶ %s. %s\n' "$n" "$name"
  if "$@"; then :; else FAIL=1; fi
}

echo "══ 클립 관문 — $DIR"
step 1 "계약 (대본이 문법을 지켰나)"        python3 scripts/check-storyboard.py "$DIR"
# 🔴 2 는 «장면을 떼고 자막만 읽는» 자리다 (2026-08-18 사용자 판정으로 신설).
#    계약을 다 통과한 대본이 «무슨 상황인지 모르겠다»로 반려됐다 — 우리는 항상 장면을
#    이미 알고 읽기 때문에 대사만으로 안 읽히는 걸 못 느낀다. 크레딧 태우기 전에 둔다.
step 2 "원고 심판 (자막만 읽고 판정했나)"   python3 scripts/reel-manuscript.py "$DIR"
step 3 "프레임 렌더"                        ./scripts/render-reel-frames.sh "$DIR"
step 4 "픽셀 게이트 (규격대로 그려졌나)"     python3 scripts/check-render.py --reel "$DIR"
# 배우 대조 몽타주 — 드리프트는 컷 하나에선 안 보이고 나란히 놓아야 보인다 (2026-08-19)
step 4-5 "배우 대조 몽타주 (cast-check.png)"  python3 scripts/cast-sheet.py "$DIR"
# 🔴 4-6 — **짝 대조표를 여기서 굽는다** (2026-09-02 · K75·K78).
#    Kling 은 시작·끝 두 프레임을 잇는 일을 한다. 그래서 클립의 운명은 프롬프트가 아니라
#    **어떤 두 장을 주느냐**가 정한다. 짝을 나란히 놓으면 0.5초에 보이는 것이 셋 있다:
#      · 너무 닮았나 → 클립이 정지가 된다 (K73)
#      · 한쪽에만 있는 물건이 있나 → 5초 안에 **증발한다** (K75 — 이불이 사라졌다)
#      · 안 움직여야 할 사람이 움직였나 → 사건이 **거꾸로** 일어난다 (K78 — 엄마가 미리 돌아봤다)
#    🔴 이 셋은 전부 **클립을 굽고 나서** 알았던 것들이고 각각 4.5크레딧이었다.
#    실측(2026-09-02 미워): 이 표가 컷3·4 의 사고를 **굽기 전에** 잡아 9크레딧을 막았다.
#    🔴 그런데 그날 이 도구는 어느 게이트에도 안 걸려 있었다 — 내가 기억해서 불렀을 뿐이라
#    다음 세션은 안 부른다. 「확인하라」로 적힌 규칙은 이 레포에서 두 번 안 지켜졌다
#    (규칙 ⑨ face-sheet · ⑯ board). **파일을 손에 쥐여줘야 본다.**
step 4-6 "짝 대조표 (pairs/ — 시작|끝을 나란히)"  ./scripts/pair-sheet.sh "$DIR"
step 5 "층 2 검수 (눈으로 본 판정)"          python3 scripts/check-layer2.py "$DIR"
# 🔴 6 — 시작·끝 프레임 화풍 짝 (2026-08-28 · ADR-0129). 짝이 다른 화풍이면 Kling 이
#    그 사이를 보간해 **클립이 화풍 모핑**이 된다(안가면안돼 실측 — 컷0 이 3D→플랫).
#    기존 4단계는 전부 구도·자막 검사라 이걸 못 봤다. 클립 앞이 100배 싼 자리다.
# 🔴 **의상도 같이 본다** (2026-08-28 추가). 또읽어줘 컷9 는 시작이 «낮 우비+빨간 장화»,
#    끝이 «밤 잠옷»이었고 Kling 이 5초 안에 갈아입혔다 — 사용자가 완성본에서 잡았다.
#    같은 호출에 얹으므로 추가 비용은 0 이다.
step 6 "그림 짝 (화풍·의상이 같은가)"        python3 scripts/check-style-pair.py "$DIR"
# 🔴 7 — 짝이 **대본이 시킨 움직임을 담고 있나** (2026-08-29 · ADR-0148). 6 이 「두 그림이
#    같은 옷·같은 화풍인가」를 본다면 여기는 그 반대편, 「**달라야 할 것이 달라졌나**」다.
#    실측: 부부싸움 컷2 자막은 「엄마가 내 방 문을 조용히 닫고 갔어」인데 시작·끝 그림의
#    문이 같은 자리였다 — Kling 은 두 그림을 잇는 일을 하므로 이을 것이 없었고, 완성본에서
#    문틈이 ±0.3% 흔들리기만 했다(6크레딧). 클립을 다시 구워도 안 고쳐진다.
#    이 검사는 **자막이 약속한 컷만** 본다 — 얼굴·어깨 컷(컷1)은 프롬프트가 직접 몰기
#    때문에 재지도 않는다(그 컷을 막는 규칙은 틀린 규칙이다).
step 7 "짝-움직임 (시킨 움직임이 담겼나)"    python3 scripts/check-pair-motion.py "$DIR"

echo
if [ "$FAIL" -eq 0 ]; then
  N="$(python3 -c "
import json
# 🔴 연구 컷은 클립이 없다 (compose-reel-v2.sh:9 — 카드가 화면을 채운다). 견적에서 뺀다.
print(sum(1 for c in json.load(open('$DIR/storyboard.json',encoding='utf-8'))['cuts'] if not c.get('rcard')))" 2>/dev/null || echo '?')"
  echo "✅ 관문 통과 — 클립을 태워도 됩니다 (컷 ${N}개)"
  # 🔴 «고정 5초·8크레딧» 시절 어림값을 마지막 화면(돈 나가기 직전)에서 안 보여준다
  #    (2026-08-29 · smaller ones). `plan-clips.py` 가 이미 실측 초에서 견적을
  #    냈으면(clips/.clip-plan.json) 그 값을 그대로 읽는다 — 계획이 없을 때만
  #    옛 어림 문구로 떨어진다(신설일 이전 재고편 등).
  PLAN="$DIR/clips/.clip-plan.json"
  EST="$(python3 -c "
import json
t = json.load(open('$PLAN', encoding='utf-8')).get('totals') or {}
print(f\"{t['estCr']}|{t['actualCr']}\")" 2>/dev/null || true)"
  if [ -n "$EST" ]; then
    EST_CR="${EST%%|*}"; ACT_CR="${EST##*|}"
    echo "   ≈ ${EST_CR}크레딧 견적 (실청구 ≈${ACT_CR}) — plan-clips.py 실측(ADR-0132)"
  else
    echo "   ≈ $((${N:-0} * 8)) 크레딧 견적 (계획 없음 — 고정 5초 시절 어림값)"
    echo "   🔴 견적은 실청구보다 17% 높게 나옵니다 (실측 2회: 8.75 견적 → 7.5 청구)"
  fi
  echo "   🔴 **컷 하나만 먼저** 뽑아 방향을 확인하세요 (삽질 방지 규칙 ④)"
else
  echo "❌ 관문 실패 — 클립을 태우지 마세요. 위 실패를 먼저 고칩니다."
  echo "   층 2 표가 없으면:  python3 scripts/check-layer2.py $DIR --init"
  echo "   원고 심판이 없으면: python3 scripts/reel-manuscript.py $DIR --init"
  exit 1
fi
