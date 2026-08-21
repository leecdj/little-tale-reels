#!/usr/bin/env bash
# 텍스트만 고쳐서 릴스를 다시 굽는다 — **클립은 손대지 않는다** (2026-08-18 신설).
#
# 왜 생겼나 (사용자 요청):
#   F1 1호를 다 만든 뒤 사용자가 자막 여섯 줄·착지·CTA 를 전부 고쳤다. 그 왕복을 손으로 하면
#   매번 오타·누락이 생기고, 어느 단계를 빼먹었는지도 모른다. 그래서 한 명령으로 굳혔다.
#
# 🔴 **비용이 거의 0이라 이 순서가 성립한다.** Kling 클립(크레딧)을 그대로 두고
#    자막 프레임만 다시 굽는다: 렌더 0원 · 합성 0원 · **바뀐 줄의 TTS 만** 소액.
#    그래서 「글자만 보고 승인」보다 「영상을 보고 고치기」가 낫다 —
#    사람은 mp4 를 보고서야 무엇이 안 읽히는지 안다 (삽질 방지 규칙 ⑦).
#
# 사용법:
#   ./scripts/edit-texts.py --export output/drafts/{슬러그}   # ① 시트를 뽑는다
#   (사용자가 texts.edit.txt 를 고친다)                        # ②
#   ./scripts/recompose-reel.sh output/drafts/{슬러그}         # ③ 여기부터 전자동
#
#   --no-voice  나레이션을 만들지 않는다(무음 편 · ADR-0006 원안)
#   --keep      texts.edit.txt 를 되박지 않고 storyboard.json 그대로 다시 굽는다
set -euo pipefail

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
ROOT="${LT_ROOT:?}"; cd "$ROOT"   # 가드가 항상 물려준다 — 사본 위치로 파생하면 깨진다
DIR="${1:?폴더 경로가 필요합니다}"
shift || true
NO_VOICE=0; KEEP=0
for a in "$@"; do
  case "$a" in
    --no-voice) NO_VOICE=1 ;;
    --keep)     KEEP=1 ;;
    *) echo "❌ 모르는 옵션: $a"; exit 2 ;;
  esac
done
[ -f "$DIR/storyboard.json" ] || { echo "❌ storyboard.json 없음: $DIR"; exit 1; }

echo "▶ 텍스트 재합성 · $DIR"

# ① 시트 되박기 — 바뀐 항목을 화면에 찍는다(무엇이 바뀌어 다시 굽는지 남아야 한다)
if [ "$KEEP" = "0" ]; then
  python3 scripts/edit-texts.py --apply "$DIR"
fi

# ② 계약 1차 — 고친 «글자»가 규격을 깨지 않았나 (폭·자수·해요체·상대 명시 S28).
#    🔴 여기서는 글자만 본다 — 타이밍(S38·S40·S47)은 음성이 자리를 다시 잰 **뒤**의
#    2차가 권위다. 1차를 없애면 잘못된 글자에 TTS 돈을 먼저 쓰게 되고, 2차를 없애면
#    아래 사고가 돌아온다.
python3 scripts/check-storyboard.py "$DIR"

# ⑤ 나레이션 — voice/ 가 없는 편은 건드리지 않는다(무음 편)
#    🔴 원테이크 편(원장이 ONETAKE · ADR-0039)은 «바뀐 줄만»이 없다 — 하나라도 바뀌면
#       편 전체를 다시 굽는다(연속성이 목적). 안 바뀌었으면 스크립트가 알아서 건너뛴다.
if [ "$NO_VOICE" = "0" ] && [ -d "$DIR/voice" ] && grep -q '"ONETAKE|' "$DIR/voice/.lines.json" 2>/dev/null; then
  python3 scripts/gen-voice-onetake.py "$DIR"
elif [ "$NO_VOICE" = "0" ] && [ -d "$DIR/voice" ]; then
  ./scripts/gen-voice.sh "$DIR" --changed
elif [ "$NO_VOICE" = "0" ]; then
  echo "· voice/ 없음 — 무음 편으로 간다 (나레이션이 필요하면 ./scripts/gen-voice.sh $DIR)"
fi

# ⑤-1 🔴 음성이 다시 구워졌으면 **자리를 다시 잰다** (2026-08-18 · 병행 세션 지적).
#      음성 길이가 바뀌었는데 cuts[].voSec 이 옛 값이면 make-srt·compose 가 낡은 자리를 써서
#      «자막과 말이 어긋난다»가 그대로 돌아온다. 프레임은 글자만 담으므로 다시 안 굽는다.
[ -f scripts/fit-to-voice.py ] && python3 scripts/fit-to-voice.py "$DIR" | tail -2

# ② 계약 2차 — **확정된 타이밍**으로 다시 본다 (2026-08-19 · 발행 세션 신고로 순서 정정).
#    옛 순서는 계약이 fit-to-voice **앞**이라, 음성을 짧게 다시 구워도 cuts[].sec 이
#    옛 값인 채 검사에 들어가 «고쳐진 뒤인데도 옛 숫자로 막혔다» (깜깜한방 컷3 실측:
#    음성 5.98→3.57초로 고쳤는데 S38 이 6.13초라며 반려 → fit 을 손으로 돌리니 통과).
#    재합성이 자기가 방금 만든 값을 못 읽는 구조였다.
python3 scripts/check-storyboard.py "$DIR"

# ③ 자막 프레임 재렌더 → ④ 픽셀 게이트
./scripts/render-reel-frames.sh "$DIR" | tail -3
python3 scripts/check-render.py --reel "$DIR"

# ⑥ 편집 팩 — SRT·캡션도 같이 갈아준다. 안 하면 CapCut 자막이 옛 문장으로 남는다
python3 scripts/make-srt.py     "$DIR" | head -1
python3 scripts/make-caption.py "$DIR" | head -1

# ⑥-1 🔴 BGM — 길이가 바뀌었으면 다시 만든다. 무드·길이는 **대본에서 파생**한다
#      (마지막 컷 감정 → warm·tense·bright). 사람이 매번 고르지 않는다.
[ -f scripts/gen-bgm.py ] && [ -f "$DIR/bgm.mp3" ] && python3 scripts/gen-bgm.py "$DIR/bgm.mp3" --from "$DIR" | tail -1

# ⑦ 합성
./scripts/compose-reel.sh "$DIR" | tail -3

# ⑧ 시트를 새 값으로 다시 뽑는다 — 다음 수정 때 폭·자수가 갱신돼 있어야 한다
python3 scripts/edit-texts.py --export "$DIR" --quiet
echo "🔁 $DIR/texts.edit.txt 갱신 (다음 수정용)"
echo "👤 reel.mp4 · cover.png 를 보고 판정하세요 — 또 고칠 게 있으면 시트를 다시 고치면 됩니다"
