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
#   --no-voice  바뀐 줄의 TTS 를 다시 굽지 않는다 (voice/ 는 있는 그대로 쓴다)
#   --keep      texts.edit.txt 를 되박지 않고 storyboard.json 그대로 다시 굽는다
#
# 🔴 **합성은 «만들 때와 같은 체인»이다** (2026-08-29 · ADR-0138):
#       ./scripts/compose-reel-v2.sh  →  ./scripts/prepend-cover.sh
#    make-reel Phase 5 와 **같은 두 줄**이다. 2026-08-29 까지 이 자리는 v1(`compose-reel.sh`)
#    을 부르고 커버는 아예 안 붙였다. v1 은 `cuts[].clipTail` 을 모른다 — 또읽어줘 컷9 가
#    그 필드로 «옷이 바뀌는 구간»을 피하는데, 재합성을 돌리면 v1 이 필드를 무시해서
#    빨간 장화 구간이 다시 화면에 나왔다. **스크립트는 성공으로 끝나고 아무도 안 터진다**
#    (CLAUDE.md §9). 이제 v1 은 `scripts/_archive/` 로 갔고, 두 자리의 체인이 갈리면
#    `python3 scripts/check-harness.py` ⑤ 가 잡는다.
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
NO_VOICE=0; KEEP=0; PREVIEW=0
for a in "$@"; do
  case "$a" in
    --no-voice) NO_VOICE=1 ;;
    --keep)     KEEP=1 ;;
    --preview)  PREVIEW=1 ;;     # 🔴 클립 전 애니매틱 (ADR-0377) — preview.mp4 만 낸다
    *) echo "❌ 모르는 옵션: $a"; exit 2 ;;
  esac
done
[ -f "$DIR/storyboard.json" ] || { echo "❌ storyboard.json 없음: $DIR"; exit 1; }

# 🔴 **무음 편은 이 경로가 아니다** (2026-08-29 · ADR-0138). 지금 합성기(v2)는 줄마다
#    `voice/v-{컷}-{줄}.mp3` 를 **요구**한다. 옛 v1 은 목소리가 없어도 굽던 시절의 분기
#    (「voice/ 없음 — 무음 편으로 간다」)를 이 파일이 갖고 있었는데, v2 로 갈아탄 지금
#    그 말은 거짓이다 — 합성기가 조각 목록을 만들다 「조각 없음」으로 죽는다.
#    여기서 먼저 멈추고 **무엇을 하라고까지** 말한다.
if [ ! -d "$DIR/voice" ]; then
  echo "❌ $DIR/voice 가 없습니다 — 지금 합성기는 줄마다 voice/v-{컷}-{줄}.mp3 를 요구합니다"
  echo "   · 목소리가 있어야 하는 편이면:  ./scripts/gen-voice.sh $DIR"
  echo "   · 무자막·무음 편이면 이 경로가 아닙니다 — cuts.json + ./scripts/compose-silent-reel.sh"
  exit 1
fi

echo "▶ 텍스트 재합성 · $DIR"

# ① 시트 되박기 — 바뀐 항목을 화면에 찍는다(무엇이 바뀌어 다시 굽는지 남아야 한다)
if [ "$KEEP" = "0" ]; then
  python3 scripts/edit-texts.py --apply "$DIR"
fi
# 🔴 **대사 수정은 클립 «전»에 끝낸다** (2026-09-13 · ADR-0377). 클립을 산 뒤의 한 줄 수정은
#    그 화자 테이크 전체 리롤이라 목소리가 통째로 바뀌고, 새 길이가 산 클립에 안 맞을 수 있다.
#    --preview 는 클립 없이 목소리·자막·타이밍만 굽는다(0원) — 여기서 고치고 승인하면
#    그 뒤는 그림·클립만 남는다. 클립이 이미 있는 편에서 --preview 없이 부르면 아래에서
#    «어느 화자가 다시 굽히는지»를 먼저 말한다 — 조용히 리롤하지 않는다.
if [ "$PREVIEW" = "1" ]; then
  _pv=(); [ "$NO_VOICE" = "1" ] && _pv=(--no-voice)
  exec ./scripts/preview-reel.sh "$DIR" ${_pv[@]+"${_pv[@]}"}
fi
if [ "$NO_VOICE" = "0" ] && ls "$DIR"/clips/cut*.mp4 >/dev/null 2>&1; then
  python3 - "$DIR" <<'PY'
import json, os, sys
d = sys.argv[1]
try:
    old = json.load(open(os.path.join(d, "voice", ".lines.json"), encoding="utf-8"))
except Exception:
    old = {}
sb = json.load(open(os.path.join(d, "storyboard.json"), encoding="utf-8"))
meta = sb.get("meta") or {}
base = meta.get("speaker") or "child"
changed = {}
for c in sb.get("cuts", []):
    vo = c.get("vo") or []
    if isinstance(vo, str):
        vo = [vo]
    who = c.get("voWho") or []
    for i, t in enumerate(vo):
        lid = f"{c['n']}-{i}"
        text = (t if isinstance(t, str) else (t.get("text") or "")).replace("«", "").replace("»", "")
        sp = (who[i] if i < len(who) and who[i] else None) or (c.get("speaker") or base)
        entry = str(old.get(lid, ""))
        if not entry:
            changed.setdefault(sp, []).append(lid + "(새 줄)")
        elif entry.split("|")[-1] != text:
            changed.setdefault(sp, []).append(lid)
if changed:
    print("🔴 클립이 이미 있는 편에서 대사가 바뀌었습니다 — 이 화자의 **모든 줄**이 새 테이크로 다시 굽힙니다 (목소리·간격이 통째로 바뀝니다):")
    for sp, ls in changed.items():
        print(f"   · {sp}: 바뀐 줄 {', '.join(ls)}")
    print("   다음 편부터는 클립 전에  ./scripts/recompose-reel.sh <폴더> --preview  로 듣고 고치세요 (ADR-0377)")
PY
fi

# ② 계약 1차 — 고친 «글자»가 규격을 깨지 않았나 (폭·자수·해요체·상대 명시 S28).
#    🔴 여기서는 글자만 본다 — 타이밍(S38·S40·S47)은 음성이 자리를 다시 잰 **뒤**의
#    2차가 권위다. 1차를 없애면 잘못된 글자에 TTS 돈을 먼저 쓰게 되고, 2차를 없애면
#    아래 사고가 돌아온다.
python3 scripts/check-storyboard.py "$DIR"

# ⑤ 나레이션 — voice/ 는 위에서 이미 확인했다(없으면 여기 못 온다)
#    🔴 원테이크 편(원장이 ONETAKE · ADR-0039)은 «바뀐 줄만»이 없다 — 하나라도 바뀌면
#       편 전체를 다시 굽는다(연속성이 목적). 안 바뀌었으면 스크립트가 알아서 건너뛴다.
if [ "$NO_VOICE" = "0" ] && grep -q '"ONETAKE|' "$DIR/voice/.lines.json" 2>/dev/null; then
  python3 scripts/gen-voice-onetake.py "$DIR"
elif [ "$NO_VOICE" = "0" ]; then
  ./scripts/gen-voice.sh "$DIR" --changed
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

# ⑦ 합성 — **make-reel Phase 5 와 같은 체인이다** (ADR-0138). 여기서 다른 합성기를
#    부르면 «만들 때»와 «고칠 때»의 산출물이 갈린다. 두 자리는 check-harness.py ⑤ 가 대조한다.
./scripts/compose-reel-v2.sh "$DIR" | tail -3

# ⑧ 커버 0.4초 — **건너뛰는 단계가 아니다** (make-reel Phase 5 · ADR-0097).
#    커버가 곧 그리드 썸네일이다. 2026-08-29 까지 재합성에는 이 단계가 아예 없었고,
#    합성기는 reel.mp4 를 통째로 새로 쓰므로 **글자를 한 번 고칠 때마다 커버가 사라졌다.**
if [ -f "$DIR/cover.png" ]; then
  ./scripts/prepend-cover.sh "$DIR" | tail -1
else
  echo "❌ $DIR/cover.png 가 없습니다 — 커버 없이 내보내지 않습니다"
  echo "   커버는 render-reel-frames.sh 가 meta.title 이 있을 때 f-cover.png 로 굽습니다"
  exit 1
fi

# ⑨ 시트를 새 값으로 다시 뽑는다 — 다음 수정 때 폭·자수가 갱신돼 있어야 한다
python3 scripts/edit-texts.py --export "$DIR" --quiet
echo "🔁 $DIR/texts.edit.txt 갱신 (다음 수정용)"
echo "👤 reel.mp4 · cover.png 를 보고 판정하세요 — 또 고칠 게 있으면 시트를 다시 고치면 됩니다"
