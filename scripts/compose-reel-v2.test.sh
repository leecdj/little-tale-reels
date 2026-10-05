#!/usr/bin/env bash
# compose-reel-v2.sh 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 여기서 못 박는 것 둘 — 둘 다 «사는 초 = 쓰는 초» 계약이다 (ADR-0132):
#
#   ① **줄 자리는 한 곳에서만 계산한다.** 합성은 `cuts[].voSec` 을 그대로 쓰고,
#      없을 때만 `fit-to-voice.slot_seconds` 를 부른다. 옛 동작(`dur(mp3)+GAP`)은
#      `.gaps.json` 의 줄별 실측 쉼·MIN_SLOT·squeeze 를 전부 못 봤다.
#   ② **클립이 컷보다 짧으면 하드 실패한다.** 옛 동작은 둘째 줄부터 `-ss` 가 안 잡혀
#      조각이 짧게 나오고, 소리는 정확히 채워지므로 편이 점점 밀리다가 `-shortest` 가
#      착지·CTA 를 잘랐다. `tpad`·정지 프레임으로 메우는 길은 ADR-0032 ③ 이 닫았다.
#
# 픽스처는 그 자리에서 굽는다 — mp3 는 무음, 클립은 testsrc, 프레임은 단색 PNG다.
# 길이만 맞으면 되는 검사라 내용은 상관없다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0
TMP="$(mktemp -d "${TMPDIR:-/tmp}/lt-composev2-$$-XXXXXX")"   # 🔴 고정 이름 금지 (CLAUDE.md §5)
trap 'rm -rf "$TMP"' EXIT

command -v ffmpeg >/dev/null 2>&1 || { echo "❌ ffmpeg 이 없어 이 테스트를 못 돌립니다"; exit 1; }

t()  { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✓ $1"
       else echo "  ✗ $1 — 기대 '/$3/' · 받음:"; printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1; fi; }
tn() { if printf '%s' "$2" | grep -qE "$3"; then echo "  ✗ $1 — '/$3/' 가 나오면 안 됩니다:"
         printf '%s\n' "$2" | sed 's/^/      /'; FAIL=1
       else echo "  ✓ $1"; fi; }

# fix <이름> — storyboard 를 stdin 으로 받아 편 폴더를 굽고 그 경로를 찍는다.
#   컷의 `_mp3`(줄별 초)·`_clip`(클립 초)은 픽스처 전용이라 굽고 나서 지운다.
fix() {
  local d="$TMP/$1"; mkdir -p "$d/voice" "$d/frames" "$d/clips"
  cat > "$d/storyboard.json"
  python3 - "$d" <<'PY'
import json, pathlib, subprocess, sys
d = pathlib.Path(sys.argv[1])
sb = json.loads((d / "storyboard.json").read_text(encoding="utf-8"))
def ff(*a):
    subprocess.run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", *a], check=True)
for c in sb["cuts"]:
    n = c["n"]
    for i, sec in enumerate(c.pop("_mp3", [])):
        ff("-f", "lavfi", "-t", str(sec), "-i", "anullsrc=r=44100:cl=mono",
           "-c:a", "libmp3lame", str(d / "voice" / f"v-{n}-{i}.mp3"))
        # 🔴 프레임은 **실물 크기(1080x1920)** 로 굽는다 (2026-09-23).
        #    108x192 로 줄여 놨더니, 줄마다 프레임을 «잘라 얹는» 새 합성 경로가
        #    `crop=1080:620:0:1300` 에서 죽었다(exit 234 · ffmpeg 메시지만 남고
        #    스크립트는 조용했다). 클립은 어차피 scale 을 타므로 작아도 된다 —
        #    **잘리는 입력만** 실물 크기여야 이 시험이 진짜 경로를 지난다.
        ff("-f", "lavfi", "-i", "color=c=black@0.0:s=1080x1920,format=rgba",
           "-frames:v", "1", str(d / "frames" / f"f-{n}-{i}.png"))
    cl = c.pop("_clip", 0)
    if cl:
        ff("-f", "lavfi", "-t", str(cl), "-i", "testsrc=size=108x192:rate=30",
           "-c:v", "libx264", "-pix_fmt", "yuv420p", str(d / "clips" / f"cut{n}.mp4"))
(d / "storyboard.json").write_text(json.dumps(sb, ensure_ascii=False, indent=1), encoding="utf-8")
PY
  echo "$d"
}
run()  { ./scripts/compose-reel-v2.sh "$1" 2>&1; }
errs() { ./scripts/compose-reel-v2.sh "$1" 2>&1 >/dev/null; }   # stderr 만
code() { ./scripts/compose-reel-v2.sh "$1" >/dev/null 2>&1; echo $?; }

echo "▶ ② 클립이 컷보다 짧으면 하드 실패 (ADR-0032 ③ — 정지로 안 때운다)"

D="$(fix short <<'JSON'
{ "meta": { "title": "짧은클립" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 3.0, "voSec": [1.5, 1.5],
              "vo": ["첫 줄이에요", "둘째 줄이에요"], "_mp3": [1.4, 1.4], "_clip": 1.0 } ] }
JSON
)"
O="$(run "$D")"
t  "컷 번호·클립 길이·필요 초·부족분을 다 찍는다" "$O" '컷0: 클립 1\.0[0-9]초 < 필요 3\.0[0-9]초 \(부족 2\.0[0-9]초'
t  "몇 줄이 이어 붙는지 말한다"                   "$O" '2줄이 이어 붙는다'
t  "고칠 곳을 적는다 — 자막을 줄이거나 클립을 다시 굽는다" "$O" 'plan-clips\.py'
t  "정지 프레임으로 메우지 않는다고 못 박는다"    "$O" 'ADR-0032'
t  "메시지가 stderr 로 나간다"                     "$(errs "$D")" '컷0: 클립 1\.0[0-9]초'
t  "exit 1 로 죽는다"                             "$(code "$D")" '^1$'
tn "굽기 전에 죽는다 (조각을 하나도 안 만든다)"   "$O" '^  00 scene'
# 🔴 옛 동작은 여기까지 갔다 — 조각을 굽고 나서 «조각 0 길이가 어긋납니다»로 죽었다.
#    같은 exit 1 이라도 그 메시지로는 «클립이 모자라다»를 알 수 없다(자막 밀림처럼 읽힌다).
tn "조각 길이 게이트까지 안 간다 (옛 동작은 거기서 죽었다)" "$O" '조각 [0-9]+ 길이가 어긋납니다'
tn "reel.mp4 를 안 남긴다"                        "$(ls "$D")" 'reel\.mp4'

echo "▶ ② 클립이 충분하면 그대로 지나간다"

D="$(fix enough <<'JSON'
{ "meta": { "title": "충분한클립" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 3.0, "voSec": [1.5, 1.5],
              "vo": ["첫 줄이에요", "둘째 줄이에요"], "_mp3": [1.4, 1.4], "_clip": 4.0 } ] }
JSON
)"
O="$(run "$D")"
tn "짧다고 안 죽는다"        "$O" '클립이 컷보다 짧습니다'
t  "끝까지 합성한다"         "$O" 'reel\.mp4'
t  "exit 0"                  "$(code "$D")" '^0$'

echo "▶ ② 되감기 흐름(lineClip:tail)은 «가장 긴 줄»로 잰다"

D="$(fix tailflow <<'JSON'
{ "meta": { "title": "되감기", "lineClip": "tail" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 3.0, "voSec": [1.5, 1.5],
              "vo": ["첫 줄이에요", "둘째 줄이에요"], "_mp3": [1.4, 1.4], "_clip": 2.0 } ] }
JSON
)"
O="$(run "$D")"
tn "줄 합(3.0)이 아니라 가장 긴 줄(1.5)로 재므로 안 죽는다" "$O" '클립이 컷보다 짧습니다'

echo "▶ ② clipTail 은 «꼬리 길이»로 잰다"

D="$(fix tailshort <<'JSON'
{ "meta": { "title": "꼬리부족" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.5, "voSec": [1.5], "clipTail": 3.0,
              "vo": ["한 줄이에요"], "_mp3": [1.4], "_clip": 2.0 } ] }
JSON
)"
O="$(run "$D")"
t "꼬리가 클립보다 길면 죽는다" "$O" '컷0: 클립 2\.0[0-9]초 < 필요 3\.0[0-9]초.*clipTail 3초'

D="$(fix tailok <<'JSON'
{ "meta": { "title": "꼬리충분" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 3.0, "voSec": [3.0], "clipTail": 1.0,
              "vo": ["한 줄이에요"], "_mp3": [1.4], "_clip": 2.0 } ] }
JSON
)"
O="$(run "$D")"
tn "줄이 클립보다 길어도 꼬리만 쓰면 안 죽는다" "$O" '클립이 컷보다 짧습니다'

echo "▶ ② 연구 컷(rcard)은 클립을 안 쓰므로 «짧다»로 안 죽는다"

D="$(fix rcard <<'JSON'
{ "meta": { "title": "연구컷" },
  "cuts": [ { "n": 0, "kind": "scene", "rcard": true, "sec": 3.0, "voSec": [1.5, 1.5],
              "vo": ["첫 줄이에요", "둘째 줄이에요"], "_mp3": [1.4, 1.4], "_clip": 1.0 } ] }
JSON
)"
O="$(run "$D")"
tn "카드 판을 세우는 컷은 클립 길이를 안 본다" "$O" '클립이 컷보다 짧습니다'

echo "▶ ① 줄 자리는 voSec 이 정한다 (dur(mp3)+GAP 로 다시 안 잰다)"

D="$(fix usevosec <<'JSON'
{ "meta": { "title": "voSec우선" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.2, "voSec": [1.2],
              "vo": ["한 줄이에요"], "_mp3": [2.0], "_clip": 4.0 } ] }
JSON
)"
O="$(run "$D")"
t  "mp3 가 2.0초여도 voSec 1.2 를 쓴다 (옛 동작이면 2.1초다)" "$O" '조각 1개 · 총 1\.2초'
tn "voSec 이 있으면 다시 재지 않는다"                          "$O" '다시 쟀습니다'

echo "▶ ① squeeze 가 살아남는다 — 옛 동작이면 클립을 넘겼다"
# mp3 1.4 × 2 → 옛 계산은 (1.4+0.12)×2 ≈ 3.05초로 3.0초 클립을 넘긴다.
# fit-to-voice 가 숨을 줄여 적어 둔 voSec(1.4×2 = 2.8)을 쓰면 딱 들어간다.

D="$(fix squeeze <<'JSON'
{ "meta": { "title": "숨줄임" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 2.8, "voSec": [1.4, 1.4],
              "vo": ["첫 줄이에요", "둘째 줄이에요"], "_mp3": [1.4, 1.4], "_clip": 3.0 } ] }
JSON
)"
O="$(run "$D")"
t  "squeeze 된 2.8초를 그대로 쓴다" "$O" '조각 2개 · 총 2\.8초'
tn "그래서 클립 3.0초 안에 들어간다" "$O" '클립이 컷보다 짧습니다'

echo "▶ ① voSec 이 없거나 줄 수가 안 맞으면 fit-to-voice.slot_seconds 로 잰다"
# mp3 0.30초 → 옛 동작은 0.42초. slot_seconds 는 MIN_SLOT(0.9)이 이겨 0.9초다.

D="$(fix novosec <<'JSON'
{ "meta": { "title": "voSec없음" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 0.9,
              "vo": ["짧아요"], "_mp3": [0.30], "_clip": 4.0 } ] }
JSON
)"
O="$(run "$D")"
t "MIN_SLOT 이 걸려 0.9초다 (옛 동작이면 0.4초다)" "$O" '조각 1개 · 총 0\.9초'
t "다시 쟀다고 말한다"                              "$O" '컷 0 은 음성을 다시 쟀습니다'

D="$(fix badvosec <<'JSON'
{ "meta": { "title": "voSec줄수틀림" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.8, "voSec": [1.8],
              "vo": ["짧아요", "이것도 짧아요"], "_mp3": [0.30, 0.30], "_clip": 4.0 } ] }
JSON
)"
O="$(run "$D")"
t "줄 수가 안 맞는 voSec 은 안 믿는다 (0.9 × 2 = 1.8초)" "$O" '조각 2개 · 총 1\.8초'
t "다시 쟀다고 말한다"                                    "$O" '컷 0 은 음성을 다시 쟀습니다'

# 🔴 합성이 천장을 지키나 (2026-09-03 · ADR-0252)
#    `amix ... normalize=0` 은 **더하기**다. 마스터가 −0.6dB 인 편에 전환음이 얹히면
#    합이 풀스케일을 친다 — 실측으로 `.reel.pre-cover` 가 0.0dB 였고 ship-check ③-6 이
#    반려했다. 전에는 음성이 MP3 3세대를 거치며 피크가 깎여 안 드러났다(ADR-0248 이
#    무손실로 바꾸자 진짜 피크가 합에 들어왔다). 천장은 **더하는 자리**에서 지킨다.
echo "▶ 합성이 풀스케일을 안 넘기나 (ADR-0252)"
if grep -q 'amix=inputs=.*normalize=0,alimiter=limit=-1\.5dB' "scripts/compose-reel-v2.sh"; then
  echo "  ✓ amix 뒤에 리미터가 있다"
else
  echo "  ✗ amix 뒤에 리미터가 없다 — 전환음이 얹히면 합이 0dB 를 친다"; FAIL=1
fi
# 🔴 **기능으로도 잰다** — 문자열만 보면 필터가 실제로 무슨 일을 하는지는 모른다.
_peak() { ffmpeg -v error -i "$1" -af "astats=metadata=1:reset=0,ametadata=print:key=lavfi.astats.Overall.Peak_level:file=-" -f null - 2>/dev/null | tail -1 | sed 's/.*=//'; }
_TW="$(mktemp -d)"
ffmpeg -v error -y -f lavfi -i "sine=f=440:d=1" -af "volume=18dB" -c:a pcm_s16le "$_TW/hot.wav"
ffmpeg -v error -y -i "$_TW/hot.wav" -af "alimiter=limit=-1.5dB:level=disabled" -c:a pcm_s16le "$_TW/lim.wav"
_P="$(_peak "$_TW/lim.wav")"
if python3 -c "import sys; sys.exit(0 if float('$_P') <= -1.4 else 1)"; then
  echo "  ✓ 풀스케일 신호가 천장 아래로 눌린다 ($_P dB)"
else
  echo "  ✗ 안 눌렸다 ($_P dB)"; FAIL=1
fi
# 🔴 **반대 방향** — 천장 아래 신호는 안 건드려야 한다. 리미터가 전 편의 소리를
#    바꾸면 그건 «천장 지키기»가 아니라 «음색 바꾸기»다. 지연 5ms(기본 attack)만 생기고
#    내용은 그대로여야 한다 — 실측 잔차 0.0(16비트 스케일).
ffmpeg -v error -y -f lavfi -i "sine=f=440:d=1" -af "volume=6dB" -c:a pcm_s16le "$_TW/soft.wav"
ffmpeg -v error -y -i "$_TW/soft.wav" -af "alimiter=limit=-1.5dB:level=disabled" -c:a pcm_s16le "$_TW/soft-lim.wav"
_A="$(_peak "$_TW/soft.wav")"; _B="$(_peak "$_TW/soft-lim.wav")"
if python3 -c "import sys; sys.exit(0 if abs(float('$_A')-float('$_B')) < 0.05 else 1)"; then
  echo "  ✓ 천장 아래 신호는 레벨이 안 바뀐다 ($_A → $_B dB)"
else
  echo "  ✗ 천장 아래인데 레벨이 바뀌었다 ($_A → $_B dB)"; FAIL=1
fi
rm -rf "$_TW"


echo "▶ 판 없는 흉상 컷은 직전 장면 그림을 깐다 (ADR-0343 D5)"
# 🔴 흉상 컷의 프레임은 투명 오버레이라, 판을 세우던 옛 경로로 가면 **검은 판 위의 선생님**이
#    된다 — 게이트도 ship-check 도 초록인 «조용히 틀린» 산출물이다. 그래서 픽셀로 잰다:
#    완성본의 흉상 구간 한가운데가 배경 그림(빨강)이지 패드색(0x14161B)이 아니어야 한다.
_px() { ffmpeg -v error -ss "$2" -i "$1" -frames:v 1 -f rawvideo -pix_fmt rgb24 - 2>/dev/null \
        | python3 -c "import sys; b=sys.stdin.buffer.read(); w,h=1080,1920; i=((h//2)*w+w//2)*3; print(*b[i:i+3])"; }
D="$(fix bust <<'JSON'
{ "meta": { "title": "흉상컷" },
  "cuts": [ { "n": 0, "kind": "scene", "img": "cut0.png", "sec": 1.0, "voSec": [1.0],
              "vo": ["한 줄이에요"], "_mp3": [0.9], "_clip": 3.0 },
            { "n": 1, "kind": "scene", "rcard": true, "sec": 1.0, "voSec": [1.0],
              "vo": ["정리해요"], "_mp3": [0.9] } ] }
JSON
)"
mkdir -p "$D/scenes"
ffmpeg -y -hide_banner -loglevel error -f lavfi -i "color=c=red:s=108x192" -frames:v 1 "$D/scenes/cut0.png"
O="$(run "$D")"
t  "흉상 컷이 든 편이 합성된다" "$O" '조각 2개'
P="$(_px "$D/reel.mp4" 1.5)"
t  "흉상 구간 한가운데가 배경 그림(빨강)이다 — 패드색이 아니다" "$P" '^2[0-9][0-9] [0-9]{1,2} [0-9]{1,2}$'
rm -f "$D/scenes/cut0.png"
O="$(errs "$D")"
t  "배경 그림이 없으면 죽는다 — 검은 판 위의 선생님을 안 낸다" "$O" '배경 그림이 없다'
# 🔴 `meta.research` 가 있으면 옛 경로 그대로다 — 카드가 판이라 그림을 안 깐다(재고 불변).
#    픽스처 프레임은 투명이라 판 위에 아무것도 없다 → 화면은 검정(0 0 0)이지 빨강이 아니다.
D="$(fix rcstill <<'JSON'
{ "meta": { "title": "연구컷", "research": { "q": "x" } },
  "cuts": [ { "n": 0, "kind": "scene", "img": "cut0.png", "sec": 1.0, "voSec": [1.0],
              "vo": ["한 줄이에요"], "_mp3": [0.9], "_clip": 3.0 },
            { "n": 1, "kind": "scene", "rcard": true, "sec": 1.0, "voSec": [1.0],
              "vo": ["정리해요"], "_mp3": [0.9] } ] }
JSON
)"
O="$(run "$D")"
P="$(_px "$D/reel.mp4" 1.5)"
t  "연구 편의 카드 컷은 그림을 안 깐다 (검정)" "$P" '^0 0 0$'

echo "▶ 무대사 컷도 완성본에 실린다 (ADR-0331)"
# 🔴 실측으로 태어난 시험이다. 무대사 오프닝(ADR-0314 §A-4)은 `vo` 가 비어서 이 스크립트가
#    «자막 줄»을 도는 동안 조각을 **하나도** 안 만들었다. 프레임도 클립도 멀쩡하고 픽셀
#    게이트도 ship-check 도 초록인데 완성본에서만 사라졌다 — 「속마음 극장」 두 편이
#    실제로 그렇게 나갔다. «실패»가 아니라 «무성한 통과»다.
D="$(fix silent <<'JSON'
{ "meta": { "title": "무대사오프닝" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.0, "vo": [], "_clip": 3.0 },
            { "n": 1, "kind": "scene", "sec": 1.5, "voSec": [1.5],
              "vo": ["둘째 컷이에요"], "_mp3": [1.4], "_clip": 3.0 } ] }
JSON
)"
# 🔴 프레임은 `_mp3` 가 있는 줄에만 구워진다 — 무대사 컷의 f-0-0 은 손으로 만든다
ffmpeg -y -hide_banner -loglevel error -f lavfi \
  -i "color=c=black@0.0:s=108x192,format=rgba" -frames:v 1 "$D/frames/f-0-0.png"
O="$(run "$D")"
t  "무대사 컷이 조각이 된다 (조각 2개)"        "$O" '조각 2개'
t  "그 조각이 대본의 길이를 쓴다"              "$O" '00 scene 1\.0'
t  "완성본이 두 컷을 다 담는다 (2.5초)"        "$O" '2\.5초'
t  "reel.mp4 가 나온다"                        "$(ls "$D")" 'reel\.mp4'

echo "▶ 컷이 조각 없이 사라지면 굽기 전에 죽는다 (ADR-0331)"
# 🔴 갈래를 넣어도 다음 사람이 조각 만드는 자리를 손대면 또 사라질 수 있다.
#    그때 터지는 곳이 없으면 «짧아진 완성본»을 아무도 못 본다 — 그래서 세어 본다.
#    `sec` 이 0 인 무대사 컷이 그 상태를 그대로 만든다(fit-to-voice 가 지우던 값이다).
D2="$(fix lost <<'JSON'
{ "meta": { "title": "사라진컷" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 0, "vo": [], "_clip": 3.0 },
            { "n": 1, "kind": "scene", "sec": 1.5, "voSec": [1.5],
              "vo": ["둘째 컷이에요"], "_mp3": [1.4], "_clip": 3.0 } ] }
JSON
)"
ffmpeg -y -hide_banner -loglevel error -f lavfi \
  -i "color=c=black@0.0:s=108x192,format=rgba" -frames:v 1 "$D2/frames/f-0-0.png"
t  "길이가 0 이면 이유를 말하고 죽는다"        "$(errs "$D2")" 'cuts\[\]\.sec'
t  "exit 1 로 죽는다"                          "$(code "$D2")" '^1$'
tn "reel.mp4 를 안 남긴다"                     "$(ls "$D2")" 'reel\.mp4'

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }

# ══ 닫는 커튼 0초는 «안 그린다» ══════════════════════════════════════════════
# 🔴 2026-09-22 실측 — 합성이 **끝나지도 죽지도 않고 38분을 매달렸다.**
#    커튼 필터는 `t/$CURTAIN_CLOSE` 로 진행도를 재는데 값이 0 이면 **0으로 나눈다**.
#    `-loop 1 -t 0.0` 과 겹쳐 ffmpeg 이 영원히 돈다 — 로그도 종료 코드도 안 남는
#    **정지**라 실패보다 나쁘다.
#    🔴 가드는 있었다: `[ "${CURTAIN_CLOSE:-0}" != "0" ]`. 그런데 **문자열 비교**라
#    `0.0` 이 «0이 아니다»로 통과했다. 안전한 척하는 가드다(CLAUDE.md §8).
#    🔴 어쩌다 0 이 되나: 길이 폴백이 `curtainCloseSec` 이 없으면 **여는 커튼값**을
#    물려받는데(`m.get('curtainCloseSec', m.get('curtainSec', 0.6))`), 새 머리 규격은
#    여는 커튼을 0 으로 끈다. 날짜 없는 폴더(시트콤)에서 그걸 대본에 적는 순간 둘 다 0 이다.
echo "▶ 닫는 커튼 길이 0 은 숫자로 걸러진다"
_cc() { python3 -c "
import json,sys,subprocess,re
m=json.loads(sys.argv[1])
v=max(0.0, float(m.get('curtainCloseSec', m.get('curtainSec', 0.6))))
# 본체와 같은 셈: awk 로 0.01 이하면 0 으로 눕힌다
r=subprocess.run(['awk','-v','v=%s'%v,'BEGIN{exit (v+0 > 0.01)?1:0}'])
print('0' if r.returncode==0 else '%g'%v)" "$1"; }
for pair in '{"curtainSec":0}:0' '{"curtainSec":0.0}:0' '{"curtainCloseSec":0}:0' \
            '{"curtainSec":0,"curtainCloseSec":0.6}:0.6' '{}:0.6'; do
  _in="${pair%:*}"; _want="${pair##*:}"; _got="$(_cc "$_in")"
  if [ "$_got" = "$_want" ]; then echo "  ✓ $_in → $_got"
  else echo "  ✗ $_in → $_got (기대 $_want)"; FAIL=1; fi
done
# 🔴 **여기가 본체와 묶인 유일한 줄이다.** 위 다섯 줄(`_cc`)은 셈법의 «뜻»을 적어 둔
#    문서에 가깝다 — 같은 계산을 다시 쓴 것이라 본체를 지워도 초록이다. 이 grep 이
#    빠지면 시험 전체가 헛돈다(실측: 본체를 main 판으로 되돌리면 **이 줄만** 빨개진다).
# 🔴 본체가 실제로 «숫자로» 거르는지 — 문자열 비교로 되돌아가면 여기서 잡힌다
if grep -q "awk -v v=\"\${CURTAIN_CLOSE:-0}\"" scripts/compose-reel-v2.sh; then
  echo "  ✓ 본체가 숫자 비교로 눕힌다"
else
  echo "  ✗ 본체에 숫자 비교가 없다 — 0.0 이 다시 새어 나간다"; FAIL=1
fi
[ "${FAIL:-0}" = 0 ] && echo "✅ 닫는 커튼 가드 통과" || { echo "❌ 닫는 커튼 가드 실패"; exit 1; }

# ══ 🔴 B 펀치 엔딩의 «여운 정지» ═══════════════════════════════════════════════
# 🔴 사장님 B 엔딩 규격(2026-10-05 · ADR-0626): 커튼·착지 카드·CTA 엔드카드·엔딩곡이
#    **한 덩어리로 없고** 「컷5 펀치 클로즈업 **0.5초 정지** 후 바로 끝」이다.
#    커튼도 카드도 없으니 영상이 대사 끝에서 **뚝** 끊긴다 — 그 0.5초가 «끝났다»는
#    신호 **전부**다. 그래서 길이를 **실물에서** 잰다(문자열 grep 으로는 못 본다).
# 🔴 반대 방향도 같이 잰다 — `full` 편에 0.5초가 붙으면 재고 편의 길이가 조용히 늘어난다.
echo "▶ 펀치 엔딩은 마지막 프레임을 0.5초 들고 끝낸다 (ADR-0626)"

D="$(fix punchhold <<'JSON'
{ "meta": { "title": "펀치엔딩", "ending": "punch", "curtainCloseSec": 0, "tailHoldSec": 0.5 },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.5, "voSec": [1.5],
              "vo": ["확인하고 싶단 말이야"], "_mp3": [1.4], "_clip": 3.0 } ] }
JSON
)"
O="$(run "$D")"
t  "여운을 붙였다고 말한다"                     "$O" '펀치 여운 0\.500초'
t  "🔴 실물 길이가 1.5 + 0.5 = 2.0초다"          "$O" '· 2\.0초'
t  "exit 0"                                      "$(code "$D")" '^0$'
# 🔴 커튼·카드가 없는지도 실물로 — 조각이 **컷 하나뿐**이어야 한다
t  "조각이 컷 하나뿐이다 (착지·CTA 카드가 없다)" "$O" '조각 1개'

# 🔴 바닥이 펀치에만 열렸나 — `full` 편은 한 프레임도 안 바뀐다
D="$(fix fullnohold <<'JSON'
{ "meta": { "title": "기본엔딩" },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.5, "voSec": [1.5],
              "vo": ["확인하고 싶단 말이야"], "_mp3": [1.4], "_clip": 3.0 } ] }
JSON
)"
O="$(run "$D")"
tn "🔴 ending 을 안 적은 편엔 여운이 안 붙는다" "$O" '펀치 여운'
t  "그 편 길이는 1.5초 그대로다"                 "$O" '· 1\.5초'

# 🔴 `tailHoldSec: 0` 은 «0초짜리를 붙이는 것»이 아니라 «안 붙이는 것»이다 —
#    닫는 커튼이 같은 자리에서 38분 매달린 적이 있다(위 §닫는 커튼 가드). 같은 병을
#    새 손잡이로 만들지 않는다: `awk` 로 0.01 이하면 갈래를 아예 안 탄다.
D="$(fix punchzero <<'JSON'
{ "meta": { "title": "여운0", "ending": "punch", "curtainCloseSec": 0, "tailHoldSec": 0 },
  "cuts": [ { "n": 0, "kind": "scene", "sec": 1.5, "voSec": [1.5],
              "vo": ["확인하고 싶단 말이야"], "_mp3": [1.4], "_clip": 3.0 } ] }
JSON
)"
O="$(run "$D")"
tn "tailHoldSec 0 이면 ffmpeg 을 아예 안 부른다" "$O" '펀치 여운'
t  "그래서 매달리지 않고 1.5초로 끝난다"          "$O" '· 1\.5초'
t  "exit 0"                                       "$(code "$D")" '^0$'

[ "${FAIL:-0}" = 0 ] && echo "✅ 펀치 여운 통과" || { echo "❌ 펀치 여운 실패"; exit 1; }
