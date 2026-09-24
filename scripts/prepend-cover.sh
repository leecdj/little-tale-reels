#!/usr/bin/env bash
# prepend-cover.sh — 릴스 머리에 커버 0.4초를 붙인다 (그리드 썸네일용)
#
# 왜 있나 (2026-08-26 사용자 확정 「영상 머리에 커버 0.4초」):
#   프로필 그리드는 9:16 커버의 가운데 3:4 만 보여주는데, Buffer 는 커스텀 커버 이미지를
#   거절한다 — 스키마에 VideoAssetInput.thumbnailUrl 이 있어도 createPost 가
#   「social networks do not accept custom video thumbnail images」로 반려한다(실측
#   2026-08-26 · publish-buffer.sh 주석). 커버는 «영상 속 프레임»만 가능하다.
#   그래서 f-cover(제목 세로 중앙 · R11-8 그리드 1:1 안)를 머리 0.4초로 굽고,
#   publish-buffer 를 BUFFER_THUMBNAIL_MS=200(커버 한가운데)으로 부른다.
#   0.4초인 이유: 1프레임(42ms · 옛 covov)은 인스타 재인코딩이 놓친다 — 오늘 아침
#   «친구가안놀아준대» 그리드 잘림의 원인이 그것이었다. 0.4초면 오프셋 스냅이 못 놓친다.
#
# 사용법: ./scripts/prepend-cover.sh output/drafts/{슬러그} [커버.png]
#   기본 커버 = {폴더}/cover.png. 산출 = {폴더}/reel.mp4 (제자리 교체 · 원본은 .pre-cover 백업)
#
# 🔴 **길이는 `meta.coverSec` 이 정한다** (2026-08-27 사용자 「0.6초로 지정해서 넣는 게
#    규칙으로 되어야 한다」). 전에는 0.4 가 이 파일에 박혀 있어서, 대본에 `coverSec` 을
#    적어도 **아무 일도 안 일어났다** — 읽는 쪽이 없는 필드였다(CLAUDE.md §9 계약 구멍).
#    지금은 대본이 진실이고 필드가 없으면 0.4(옛 기본값)로 간다.
#    🔴 하한 0.4 — 그 밑은 인스타 재인코딩이 오프셋을 놓친다(아래 실측).
set -euo pipefail
D="${1:?폴더 경로가 필요합니다}"
COVER="${2:-$D/cover.png}"
V="$D/reel.mp4"
# 🔴 **머리 구조가 바뀌었다 — 커튼 «뒤» 썸네일은 없앤다** (2026-09-14 사장님 지시 ·
#    「커튼 전에 훅섬네일 0.2초 두고 커튼이 나오고 그다음에는 훅섬네일을 없애자」).
#    새 순서:  훅썸네일 $LEAD → 커튼 $OPEN → **바로 본편**.
#    왜: 커튼 뒤 썸네일 0.45초는 Buffer 그리드용이었는데, 그 일을 **앞 썸네일**이 대신한다
#    (publish-buffer 가 thumbnailOffset 을 앞 썸네일 한가운데로 잡는다). 뒤에 한 번 더
#    세우면 훅이 그만큼 늦고 같은 그림을 두 번 보여 주는 셈이다.
#    🔴 대신 **제목이 갈 자리가 없어진다** — 그래서 같은 지시로 본편 좌상단 표지 둘째 줄이
#    «LITTLE TALE» 에서 **편 제목**으로 바뀌었다(brand/reel-frame.css `.bug .chan`). 한 몸이다.
#    🔴 **소급하지 않는다** — 폴더 날짜가 이 날 이전인 편은 옛 기본값(0.4 · 앞 썸네일 없음)
#    그대로다. 재고를 다시 합성해도 한 프레임도 안 바뀐다(이 레포의 DIRECT_SINCE 규율).
HEAD_SPEC_SINCE="2026-09-14"
SEC="$(python3 -c "
import json,sys,re,os
d=sys.argv[1]
try: m=json.load(open(d+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
fd=re.match(r'(\d{4}-\d{2}-\d{2})', os.path.basename(d.rstrip('/')))
new = bool(fd and fd.group(1) >= sys.argv[2]) and bool(str(m.get('series') or '').strip())
v = m.get('coverSec')
if new:
    # 새 규격 — 커튼 뒤 썸네일 없음(0). 대본이 값을 적었으면 그 값을 존중한다.
    print(0.0 if v is None else max(0.0, float(v)))
else:
    # 🔴 **대본이 명시적으로 0 을 적었으면 존중한다** (2026-09-15). 옛 판은 \`v or 0.4\` 라
    #    0 과 «안 적음»이 구분이 안 됐다 — 재고 편을 새 머리 규격(앞 썸네일 · 커튼 뒤
    #    썸네일 없음)으로 올리려고 대본에 0 을 적어도 조용히 0.45 가 나왔다. 하한 0.4 는
    #    «안 적은 편»을 지키는 값이지 «0 이라고 적은 편»을 되돌리는 값이 아니다.
    print(0.4 if v is None else (0.0 if float(v) == 0 else max(0.4, float(v))))" "$D" "$HEAD_SPEC_SINCE")"
[ -f "$V" ] || { echo "❌ $V 없음"; exit 1; }
[ -f "$COVER" ] || { echo "❌ 커버 없음: $COVER"; exit 1; }

# 🔴 **커튼** — 「닫힌 커튼 → 열림 → 썸네일 1초 → 본편」 (2026-09-11 사용자 확정 · ADR-0362).
#    사용자가 순서를 글자 그대로 지정했다: 「섬네일 -> 커튼 -> 썸네일 1초 -> 실제 영상」
#    (커튼은 **열린다** · 사용자 택1). 그래서 머리 길이 = 커튼 $OPEN + 썸네일 $SEC 다.
#    🔴 **훅이 그만큼 늦는다** — 인스타 첫 1초가 이탈 구간이라 이건 공짜가 아니다
#    (`docs/VIDEO-TOOLING.md` §4). 0 으로 두면 커튼이 통째로 꺼진다.
#    🔴 속마음극장 편에만 건다(`meta.series`) — 재고 편은 한 프레임도 안 바뀐다.
CURT_DIR="$(cd "$(dirname "$0")/.." && pwd)/brand/assets/curtain"
# 🔴 **여는 커튼은 2026-09-18 부터 기본이 «없음»이다** (사장님 지시 「커튼 다 없애자 ·
#    바로 썸네일 0.2초 나오고 바로 영상으로 · **참고로 여는 커튼만** 없애는 거야」).
#    왜: 여는 커튼 0.45초는 **첫 1초 이탈 구간을 통째로 먹는다.** 2026-09-18 실측에서
#    머리가 `앞 썸네일 0.2 + 커튼 0.45` 라 본편이 0.65초에야 시작했다.
#    🔴 **닫는 커튼은 그대로다** — 그건 `compose-reel-v2.sh` 의 `curtainCloseSec` 이고
#    이 값과 **더는 한 손잡이가 아니다**(그 파일의 같은 날 주석을 보라).
#    🔴 소급 안 한다 — 신설일 이전 편은 옛 기본(0.6)이고, 대본이 값을 적으면 그 값이 이긴다
#    (되돌리려면 `meta.curtainSec` 에 초를 적으면 된다).
CURTAIN_OPEN_OFF_SINCE="2026-09-18"
OPEN="$(python3 -c "
import json,sys,re,os
d=sys.argv[1]
try: m=json.load(open(d+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
if not str(m.get('series') or '').strip(): print(0); raise SystemExit
fd=re.match(r'(\d{4}-\d{2}-\d{2})', os.path.basename(d.rstrip('/')))
# 🔴 **날짜가 없으면 «새 편»이다** (2026-09-22 수정 · 시트콤 레인 제보).
#    🔴 이 블록 안에 **역따옴표를 쓰지 마라** — «python3 -c "…"» 안이라 셸이 명령으로
#       실행한다(2026-09-23 실측: 매 합성마다 «command not found» 두 줄이 찍히고 있었다).
#    «check-storyboard» S107 은 날짜가 없으면 **새 편**으로 보는데 여기는 **옛 편**으로 봤다 —
#    같은 질문에 기계 둘이 반대로 답하고 있었다. 그래서 날짜 없는 폴더(시트콤 «밀리는못말려-1화-…»
#    · 비교용 폴더)가 **규격과 정반대인 머리**로 나갔고, 아무것도 실패하지 않았다.
#    실측(2026-09-22): 자막 3안 비교본 세 편이 전부 여는 커튼 0.6초를 달고 나왔다.
#    👉 «없으면 어느 쪽인가»를 한쪽으로 모은다 — 새 편이다.
off = (not fd) or fd.group(1) >= sys.argv[2]
v = m.get('curtainSec')
print(max(0.0, float(v)) if v is not None else (0.0 if off else 0.6))" "$D" "$CURTAIN_OPEN_OFF_SINCE")"
if [ "$OPEN" != "0" ] && [ "$OPEN" != "0.0" ]; then
  if [ -f "$CURT_DIR/halfL.png" ] || python3 scripts/gen-curtain.py >/dev/null 2>&1; then :; fi
  [ -f "$CURT_DIR/halfL.png" ] || { echo "🔺 커튼 에셋이 없어 커튼을 건너뜁니다 (python3 scripts/gen-curtain.py)" >&2; OPEN=0; }
fi
# 🔴 **앞 썸네일(LEAD)** — 커튼 «앞에» 커버를 먼저 세운다 (2026-09-13 사용자 「버퍼상 섬네일은 커튼이 아니라 제목 있는 게
#    등록되어야 하는데」). ADR-0362 §4 의 사용자 원문은 「섬네일 → 커튼 → 썸네일 1초 → 실제 영상」이었는데 구현이 앞의
#    «섬네일»을 빠뜨려 첫 프레임이 닫힌 커튼이었다 — 인스타·Buffer 의 기본 썸네일은 **첫 프레임**이라 그리드가 커튼이 됐다.
#    🔴 21:32 사용자 택: **앞 커버 없이** «커튼 → 커버 → 본편» + Buffer thumbnailOffset 을 커튼 뒤 커버 한가운데로 (번쩍임 회피).
#    그래서 기본은 0 이고 `meta.coverLeadSec` 을 적은 편만 앞 커버가 선다(0.4 이상 — 1프레임은 인스타 재인코딩이 놓친다).
#    🔴 **2026-09-14 — 앞 썸네일이 기본이 됐다.** 사장님 택: 0.2초 (「커튼 프레임으로 안
#    잡힐수있다면」). 실측 안전선은 0.4초이고(인스타 재인코딩이 더 짧은 머리를 놓쳐 그리드가
#    커튼으로 잡힌 사고가 있었다), 0.2초는 그 절반이라 **발행 뒤 그리드를 눈으로 확인해야 한다.**
#    하한 0.2 — 그 밑은 24fps 에서 다섯 프레임 미만이라 오프셋이 미끄러진다.
LEAD="$(python3 -c "
import json,sys,re,os
d=sys.argv[1]
try: m=json.load(open(d+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
# 🔴 **여는 커튼이 꺼져도 앞 썸네일은 선다** (2026-09-18 실측 · c69245e1 의 놓친 자리).
#    옛 판은 여기서 \`OPEN == 0 → LEAD = 0\` 으로 끊었다. 그 조건이 기댄 가정은
#    «커튼 없음 = 옛 편 = 앞 썸네일도 없음» 인데, c69245e1 이 **새 편의 여는 커튼을 0 으로
#    바꾸면서** 그 가정이 깨졌다 — 같은 커밋이 \`publish-buffer.sh\` ③ 에서 똑같은 가정을
#    고쳐 놓고 이 파일은 지나쳤다. 그래서 \`SEC=0 · OPEN=0 · LEAD=0\` → **머리가 0초**가 되고
#    커버 세그먼트에 스트림이 하나도 안 생겨 concat 이 「Output file does not contain any
#    stream」으로 죽었다. 커밋 메시지는 「머리 0.2초」라고 적었지만 산출물로 확인된 적이 없다
#    (원격엔 이진 산출물이 없어 굽지 못했다 · LESSONS §2).
#    👉 이제 날짜(new)와 대본 값만 본다. OPEN 은 앞 썸네일과 무관하다.
fd=re.match(r'(\d{4}-\d{2}-\d{2})', os.path.basename(d.rstrip('/')))
new = bool(fd and fd.group(1) >= sys.argv[3])
v = m.get('coverLeadSec')
if v is None:
    print(0.2 if new else 0.0)
else:
    print(max(0.0, float(v)))" "$D" "$OPEN" "$HEAD_SPEC_SINCE")"
HEAD="$(python3 -c "print(f'{$SEC + $OPEN + $LEAD:.3f}')")"

# 🔴 **머리가 0 이면 아무 일도 안 하고 끝낸다** (2026-09-24 · ADR-0520).
#    진단 §6-1 ①: EP.17~ 는 **커버를 영상 앞에 안 붙인다** — 0초부터 이미 움직이는 장면이
#    나와야 한다(앱 유지 그래프: 2초에 41~53% 이탈). 그래서 `meta.coverLeadSec: 0` 이다.
#    🔴 그런데 옛 코드는 여기서 **죽었다.** `-loop 1 -t 0` 은 프레임을 하나도 안 내므로
#       커버 세그먼트에 스트림이 없고, concat 이 「Output file does not contain any stream」
#       으로 끝난다 — 이 파일 안의 c69245e1 주석이 적어 둔 바로 그 사고다. 그때는 «앞
#       썸네일이 서게» 고쳤지만, 이제는 **0 이 규격인 편**이 생겼다.
#    🔴 커버 png 는 계속 굽는다(`cover.png`) — 게시 커버·보관용이다. 영상에만 안 붙는다.
#    🔴 그리드 썸네일은 이제 **본편 첫 프레임**이 된다. 새 규격은 그 자리에 여는 판
#       (`f-open` · 큰 손글씨 인용이 화면 한가운데)이 서 있어서 4:5 크롭에 온전히 든다.
if python3 -c "import sys; sys.exit(0 if float('$HEAD') <= 0 else 1)"; then
  echo "▶ 머리 0초 — 커버를 안 붙입니다 (meta.coverLeadSec=0 · ADR-0520). cover.png 는 그대로 있습니다"
  ffprobe -v error -select_streams v:0 -show_entries format=duration -of csv=p=0 "$V" \
    | awk -v s="$D" '{printf "✅ %s/reel.mp4 · %.2f초 (머리 없음)\n", s, $1}'
  exit 0
fi

# 소스 규격을 그대로 따른다 — fps·해상도가 갈리면 concat 에서 티가 난다
FPS=$(ffprobe -v error -select_streams v:0 -show_entries stream=r_frame_rate -of csv=p=0 "$V" | awk -F/ '{printf "%d", $1/$2}')
SR=$(ffprobe -v error -select_streams a:0 -show_entries stream=sample_rate -of csv=p=0 "$V")
CH=$(ffprobe -v error -select_streams a:0 -show_entries stream=channels -of csv=p=0 "$V")
TMP="${TMPDIR:-/tmp}/lt-cover-$$"
mkdir -p "$TMP"; trap 'rm -rf "$TMP"' EXIT

# 커버 세그먼트 — 길이는 `meta.coverSec`($SEC).
# 🔴 **오디오를 무음으로 두지 않는다** (정본 세션 실측 2026-08-27 · 사용자 「앞에서 좀
#    버벅거리는거같아서 소리가」). 마스터 앞 구간이 −33.9dB 인데 그 뒤가 −15.9dB —
#    **18dB 계단**이다. 소리가 없다가 «툭» 들어오니 자동재생에서 끊긴 것처럼 들린다.
#    🔴 무음도 «오디오 스트림»이라 길이·베드·정지 검사가 **하나도 안 걸린다.**
#    내 편에서도 실측했다: 커버 구간 −inf dB · 본편 −17.6dB.
# 👉 커버 밑에 **BGM 을 본편과 같은 레벨로** 깐다. 본편이 뜨는 자리(`meta.bgmFrom`)의
#    $SEC 앞부터 떠서 음악이 커버→본편으로 **이어진다.** 레벨은 compose 와 같은 상수다 —
#    여기서 다른 값을 쓰면 경계에 또 계단이 생긴다.
BGV="${LT_BGM_VOL:-0.25}"
BGMF=$(python3 -c "import json,sys;print(float((json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}).get('bgmFrom') or 0))" "$D")
if [ -f "$D/bgm.mp3" ]; then
  # $SEC 앞에서 뜨되 음원 앞으로는 못 간다 — 그 경우 시작점 그 자리에서 뜬다
  BSS=$(python3 -c "print(f'{max(0.0, $BGMF - $HEAD):.2f}')")
  ffmpeg -y -v error -loop 1 -t "$HEAD" -i "$COVER" \
    -ss "$BSS" -t "$HEAD" -i "$D/bgm.mp3" \
    -vf "scale=1080:1920,setsar=1,fps=${FPS}" \
    -af "volume=${BGV},aresample=${SR}" -ac "$CH" \
    -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
    -shortest "$TMP/cover-seg.mp4"
  echo "   · 커버 밑에 BGM ${BSS}초부터 ${HEAD}초 (레벨 ${BGV}) — 무음 계단을 없앤다"
else
  # 🔴 **BGM 이 폐지된 뒤(ADR-0117)의 커버 소리** — 2026-08-28 · ADR-0129.
  #    옛 코드는 여기서 무음을 깔고 「소리 계단이 난다」고 **경고만** 했다. BGM 이
  #    있던 시절엔 「bgm.mp3 를 넣어라」가 답이었지만 지금은 넣을 BGM 이 없다 —
  #    경고가 영구히 켜져 있고 아무도 못 고치는 자리가 됐다.
  # 👉 편의 **전환음**을 커버 끝(=커버→본편 경계)에 깐다. 커버에서 본편으로 넘어가는
  #    것도 컷 전환이라 문법이 같고(compose-reel-v2 는 컷 경계마다 이 소리를 깐다),
  #    첫 소리가 0.4초 자리에 생겨 «툭» 들어오는 계단이 사라진다.
  SFXN=$(python3 -c "
import json
try: m=json.load(open('$D/storyboard.json')).get('meta') or {}
except Exception: m={}
print(m.get('sfx') or 'sfx-tick')")
  SFXP="$(cd "$(dirname "$0")/.." && pwd)/brand/assets/sfx/${SFXN}.wav"
  # 🔴 **커버가 살짝 빠지며 본편으로 넘어간다** (2026-09-22 · ADR-0478). 사장님 지시
  #    「더 트렌디하게 예쁘게」. 지금은 정지 그림 한 장이 몇 프레임 서 있다가 툭 끊긴다 —
  #    진입 임팩트가 0 이다. 아주 느린 줌아웃을 걸면 «시작한다»는 신호가 생긴다.
  #    🔴 `crop` 으로 민다 — `zoompan` 은 길이를 안 보존한다(compose-reel-v2 가 겪은 그 사고).
  #    🔴 기본 0 — 대본이 `meta.coverZoom` 을 적은 편만 움직인다. 재고는 안 바뀐다.
  CZ=$(python3 -c "
import json
try: m=json.load(open('$D/storyboard.json')).get('meta') or {}
except Exception: m={}
print('%.3f' % max(0.0, min(0.20, float(m.get('coverZoom', 0) or 0))))")
  CZFC=""
  if python3 -c "exit(0 if float('$CZ') > 0 else 1)"; then
    # 🔴 `crop` 은 시간 표현식을 못 받는다 — `zoompan` 을 길이 보존 모드로 쓴다
    #    (`d=1`·`fps`·`s` 셋을 주면 프레임 수가 1:1 이다 · compose-reel-v2 PUNCHFC 와 같은 판정).
    CZFC=",zoompan=z='1+${CZ}*max(0\,1-(on/${FPS})/${HEAD})':d=1:fps=${FPS}:s=1080x1920:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)',setsar=1"
    echo "   🎬 커버가 $(python3 -c "print(f'{float(\"$CZ\")*100:.0f}%')") 에서 천천히 빠집니다"
  fi
  if [ -f "$SFXP" ]; then
    # 소리를 커버 «끝»에 붙인다 — 경계 그 자리다. adelay 는 ms.
    DMS=$(python3 -c "print(int(max(0.0, $HEAD - 0.10) * 1000))")
    ffmpeg -y -v error -loop 1 -t "$HEAD" -i "$COVER" -i "$SFXP" \
      -vf "scale=1080:1920,setsar=1,fps=${FPS}${CZFC}" \
      -af "adelay=${DMS}|${DMS},apad,aresample=${SR}" -ac "$CH" -t "$HEAD" \
      -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
      "$TMP/cover-seg.mp4"
    echo "   ♪ 커버 끝에 전환음 ${SFXN} — 본편으로 넘어가는 경계 (무음 계단 제거)"
  else
    ffmpeg -y -v error -loop 1 -t "$HEAD" -i "$COVER" \
      -f lavfi -t "$HEAD" -i "anullsrc=r=${SR}:cl=$([ "$CH" = "1" ] && echo mono || echo stereo)" \
      -vf "scale=1080:1920,setsar=1,fps=${FPS}" \
      -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -c:a aac -b:a 160k \
      "$TMP/cover-seg.mp4"
    echo "   🔺 전환음 파일이 없어 커버가 무음입니다: $SFXP"
  fi
fi

# 🔴 커튼을 커버 세그먼트 **앞 $OPEN 초**에 얹는다. 반쪽 둘이 바깥으로 밀리고 밸런스는
#    위로 빠진다. $OPEN 이 지나면 셋 다 화면 밖이라 그 뒤 $SEC 초는 썸네일 그대로다.
#    🔴 이징을 넣는다(`1-(1-p)^2`) — 등속으로 열면 «슬라이드»로 보이고 «커튼»으로 안 보인다.
if [ "$OPEN" != "0" ] && [ "$OPEN" != "0.0" ]; then
  ffmpeg -y -v error -i "$TMP/cover-seg.mp4" \
    -i "$CURT_DIR/halfL.png" -i "$CURT_DIR/halfR.png" -i "$CURT_DIR/valance.png" \
    -filter_complex "\
[0:v][1:v]overlay=x='-548*(1-pow(1-min(1\,max(0\,t-$LEAD)/$OPEN)\,2))':y=0:eval=frame:enable='gte(t,$LEAD)'[a];\
[a][2:v]overlay=x='532+548*(1-pow(1-min(1\,max(0\,t-$LEAD)/$OPEN)\,2))':y=0:eval=frame:enable='gte(t,$LEAD)'[b];\
[b][3:v]overlay=x=0:y='-250*(1-pow(1-min(1\,max(0\,t-$LEAD)/$OPEN)\,2))':eval=frame:enable='gte(t,$LEAD)'[v]" \
    -map "[v]" -map 0:a -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 \
    -c:a copy -r "$FPS" "$TMP/cover-curt.mp4"
  mv "$TMP/cover-curt.mp4" "$TMP/cover-seg.mp4"
  # 🔴 **여는 하프** (2026-09-12 사용자 택1). 올라가는 글리산도 — 「막이 오른다」를
  #    귀가 먼저 안다. 노이즈 «벨벳 스침»은 사용자 판정이 「바람소리잖아」였다.
  #    🔴 `normalize=0` + 볼륨 .55 — 더하기라 천장을 칠 수 있다(ADR-0252 의 그 자리).
  #    커버 구간은 대사가 없어 여유가 있지만, 그래도 절반 아래로 깐다.
  if [ -f "$CURT_DIR/open.wav" ]; then
    ffmpeg -y -v error -i "$TMP/cover-seg.mp4" -i "$CURT_DIR/open.wav" \
      -filter_complex "[1:a]volume=0.55,aresample=${SR},apad[s];[0:a][s]amix=inputs=2:duration=first:normalize=0[a]" \
      -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 160k -ac "$CH" "$TMP/cover-snd.mp4"
    mv "$TMP/cover-snd.mp4" "$TMP/cover-seg.mp4"
    echo "   🎵 여는 하프 (올라가는 글리산도)"
  fi
  echo "   🎭 앞 썸네일 ${LEAD}초 → 커튼 ${OPEN}초 열림 → 썸네일 ${SEC}초 (머리 ${HEAD}초)"
fi

# concat + 전체 재인코딩 — 파라미터가 같아도 copy-concat 은 경계 프레임이 깨질 수 있다
# 🔴 **두 번 부르면 커버가 겹쳐 붙는다** (2026-09-23 실측 — 물줘가 17.12 → 17.34 → 17.56초).
#    백업을 «현재 reel.mp4» 로 덮어써서, 두 번째 호출은 **이미 커버가 붙은 것**을 원본으로
#    삼는다. 커버를 고쳐 다시 굽는 일(그리드 크롭 수정 같은)은 흔한데, 그때마다 편이
#    0.2초씩 길어지고 **맨 앞에 같은 그림이 두 번** 뜬다 — 실패는 안 난다.
#    👉 백업이 이미 있고 지금 reel 이 그보다 «머리»만큼 길면, 그 백업이 진짜 본편이다.
BODY="$V"          # 들어올 자리(본편). 나갈 자리는 `V` 다 — 아래 주석 참조.
if [ -f "$D/.reel.pre-cover.mp4" ]; then
  _BL=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$D/.reel.pre-cover.mp4" 2>/dev/null || echo 0)
  _VL=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$V" 2>/dev/null || echo 0)
  if python3 -c "
import sys
b,v,h=float('$_BL'),float('$_VL'),float('${HEAD:-0.2}')
sys.exit(0 if b > 0.1 and abs((v-b)-h) < 0.05 else 1)"; then
    echo "   ↩︎ 커버가 이미 붙어 있습니다 — 본편(.reel.pre-cover.mp4)에서 다시 붙입니다"
    BODY="$D/.reel.pre-cover.mp4"
  fi
fi
# 🔴 **`V` 는 «나갈 자리»다 — 들어올 자리가 아니다** (2026-09-23 실측 · 내가 여기서 한 번 틀렸다).
#    맨 아래가 `mv "$TMP/out.mp4" "$V"` 라, 가드가 `V` 를 백업으로 돌려놓자 **완성본이
#    백업 파일에 쓰이고 `reel.mp4` 는 한 번도 안 바뀌었다.** 일곱 편이 그렇게 «성공»으로
#    끝났고 로그도 새 길이를 찍었다 — 파일만 옛것이었다(CLAUDE.md §9 의 그 자리다).
#    👉 들어올 자리는 `BODY`, 나갈 자리는 `V`. 둘을 절대 같은 변수로 쓰지 않는다.
[ "$BODY" = "$D/.reel.pre-cover.mp4" ] || cp "$BODY" "$D/.reel.pre-cover.mp4"
printf "file '%s'\nfile '%s'\n" "$TMP/cover-seg.mp4" "$(cd "$(dirname "$BODY")" && pwd)/$(basename "$BODY")" > "$TMP/list.txt"
ffmpeg -y -v error -f concat -safe 0 -i "$TMP/list.txt" \
  -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -bf 0 -c:a aac -b:a 160k \
  -movflags +faststart "$TMP/out.mp4"

# 🔴 **머리에 «영상 없는 한 프레임»이 생긴다 — 그걸 걷어낸다** (2026-09-04 · ADR-0294).
#    위 concat 재인코딩은 MP4 에 **편집목록(elst)** 을 남긴다. 그래서 컨테이너는
#    0 초부터인데 **영상 스트림만 0.033초(1프레임)에 시작**하고, 그 사이엔 그림이 없다.
#    소리는 0 초부터라 재생은 멀쩡해 보이고 ffmpeg 도 t=0 을 잘 뽑는다 — 그래서
#    아무도 안 터졌다. 그런데 **t=0 을 정직하게 집는 쪽**(인스타 커버 추출 · Buffer 웹
#    업로드 미리보기)은 거기서 아무것도 못 찾고 **검은 화면**을 만든다.
#    실측(2026-09-04): 보관함 41편 중 커버를 붙인 17편이 전부 0.033008 이고,
#    0.000000 인 옛 편들은 같은 증상이 없었다.
#    🔴 고치는 자리가 여기인 이유 — 합성 직후(.reel.pre-cover.mp4)는 **0.000000 이다.**
#       이 단계가 만드는 결함이다.
#    🔴 **둘이 같이 있어야 한다** — 어느 한쪽만으로는 안 된다 (전부 실측):
#         · 위 99행 `-bf 0` 만        → 0.033 그대로
#         · 이 remux 만 (B-프레임 有) → 0.066 (**더 나빠진다**)
#         · `-bf 0` + 이 remux        → **0.000000** ✓
#       안 통한 것도 적어 둔다: `-avoid_negative_ts make_zero`(0.066) ·
#       `-muxdelay 0 -muxpreload 0`(그대로) · `+negative_cts_offsets`(그대로) ·
#       `-itsoffset`(0 이 되지만 **앞머리를 잘라 먹는다**).
#    길이가 0.03초 줄지만 그건 «내용»이 아니라 그 빈 칸이다 — t=0 프레임은 그대로다
#    (실측 픽셀 차이 0.73/255).
ffmpeg -y -v error -ignore_editlist 1 -i "$TMP/out.mp4" -c copy   -movflags +faststart "$TMP/flat.mp4"
_ST="$(ffprobe -v error -select_streams v:0 -show_entries stream=start_time -of csv=p=0 "$TMP/flat.mp4")"
case "$_ST" in
  0|0.0|0.000000) mv "$TMP/flat.mp4" "$TMP/out.mp4" ;;
  *) echo "🔺 머리 간격을 못 없앴다 (영상 start=$_ST) — 원본을 그대로 씁니다. 인스타 커버가 검게 나올 수 있습니다" >&2
     rm -f "$TMP/flat.mp4" ;;
esac
mv "$TMP/out.mp4" "$V"
ffprobe -v error -select_streams v:0 -show_entries format=duration -of csv=p=0 "$V" \
  | awk -v s="$D" -v c="$HEAD" '{printf "✅ %s/reel.mp4 · %.2f초 (머리 %s초 포함 · 원본은 .reel.pre-cover.mp4)\n", s, $1, c}'
