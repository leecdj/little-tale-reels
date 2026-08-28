#!/usr/bin/env bash
# compose-reel-v2.sh — 클립 + 자막 프레임 + 목소리를 한 편으로 합친다.
#
# 🔴 왜 생겼나 (2026-08-23): make-reel Phase 5 가 「합성 스크립트는 아직 없다 —
#    1편은 수동 합성하고, 반복되는 단계가 드러나면 그때 스크립트로 굳힌다」였다.
#    「현관에서」를 손으로 조립하며 단계가 드러났으므로 여기 굳힌다.
#
# 규약 (전부 기존 산출물 그대로 쓴다 — 새 형식을 만들지 않는다):
#   clips/cutN.mp4      장면 컷의 5초 클립. **연구 컷(rcard)에는 없다** (카드가 화면을 채운다)
#   frames/f-N-i.png    자막 오버레이 — 장면 컷은 **투명**, 연구·착지·CTA 는 꽉 찬 판
#   voice/v-N-i.mp3     줄 단위 목소리 (gen-voice-onetake.py 산출)
#
# 🔴 **길이는 목소리가 정한다.** storyboard 의 `sec` 은 예산 검사용이고, 실제로 나갈 길이는
#    «그 줄을 읽는 데 걸린 시간 + 숨»이다. sec 을 강제하면 말이 잘리거나 빈 구간이 생긴다.
#
# 🔴 **클립은 뒤에서 잘라 쓴다.** Kling 은 5초에 움직임을 균등 배분하므로 앞 2초만 쓰면
#    움직임의 40%만 들어온다 (make-reel Phase 5). 줄 길이만큼 **끝에서** 떼어 쓴다.
#
# 사용법: ./scripts/compose-reel-v2.sh output/drafts/{슬러그}
set -euo pipefail
# 🔴 전 세션 정지 신호 (2026-08-25 · scripts/halt.sh). 「조용히 틀린 산출물」이 나오는
#    상태에서 다른 세션이 이걸 돌리는 걸 막는다. 손 통지는 한 곳만 놓쳐도 뚫린다.
# 🔴 **경로를 `$0` 에서 뽑으면 안 된다** (2026-08-27 실측 — 렌더가 이것 때문에 죽었다).
#    아래 «실행 중 편집 방어»가 자기를 `$TMPDIR` 로 복사해 `exec` 하므로, 두 번째 패스에서는
#    `$0` 가 임시본이고 `dirname "$0"` 는 `$TMPDIR` 다 — `halt.sh` 가 거기 있을 리 없다.
#    그러면 `|| exit 3` 이 물려 **정지 신호와 무관하게 항상 exit 3** 이 된다.
#    CLAUDE.md §8: 「안전한 척만 하는 가드는 없는 가드보다 나쁘다」 — 정확히 그 상태였다.
"${LT_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}/scripts/halt.sh" check render || exit 3
DIR="${1:?편 폴더가 필요합니다}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
SB="$DIR/storyboard.json"
[ -f "$SB" ] || { echo "❌ $SB 없음"; exit 1; }

W="$(mktemp -d "${TMPDIR:-/tmp}/lt-compose-$$-XXXXXX")"   # 🔴 고정 이름 금지 (CLAUDE.md §5)
trap 'rm -rf "$W"' EXIT
# 🔴 줄 사이 숨(GAP)은 이제 `fit-to-voice.py` 가 유일한 원본이다 (2026-08-28 · ADR-0132).
#    여기서 상수로 다시 잡지 않는다 — 그러면 두 계산이 갈린다(실제로 갈려 있었다).

# ── 조각 목록을 대본에서 뽑는다 ────────────────────────────────────────────────
python3 - "$DIR" "$W" <<'PY'
import json, pathlib, sys
d_ = pathlib.Path(sys.argv[1]); w = pathlib.Path(sys.argv[2])
sb = json.loads((d_ / "storyboard.json").read_text(encoding="utf-8"))

rows = []
# 🔴 «막대가 차오르는» 컷은 **첫 선명한 연구 컷 하나**다 (2026-08-25 · ADR-0065).
#    예고 컷(rpeek)은 보드가 흐린 자리라 거기서 차오르면 아무도 못 본다.
#    두 번째 연구 컷부터 또 차오르면 «답이 도착하는 순간»이 반복이 되어 값이 떨어진다.
_bars_cut = next((c["n"] for c in sb["cuts"] if c.get("rcard") and not c.get("rpeek")), None)

# 🔴 **줄 자리는 fit-to-voice 가 원본이다** (2026-08-28 · ADR-0132). 전에는 여기서
#    `dur(mp3) + 0.12` 로 따로 쟀는데, fit-to-voice 는 `.gaps.json` 의 줄별 실측 쉼과
#    MIN_SLOT 을 쓴다 — 컷 하나가 최대 0.24초 어긋났다. 사다리로 딱 맞게 구운 클립에서
#    그만큼이 **잘린다**. 같은 함수를 부른다.
import importlib.util
_s = importlib.util.spec_from_file_location(
    "_ftv", "scripts/fit-to-voice.py")   # 🔴 힙독이라 __file__ 이 없다.
                                        #    compose-reel-v2.sh 는 앞에서 cd "$ROOT" 한다
_ftv = importlib.util.module_from_spec(_s); _s.loader.exec_module(_ftv)
_gaps = _ftv.gaps_of(str(d_))

for c in sb["cuts"]:
    n = c["n"]
    lines = c.get("vo") or []
    clip = d_ / "clips" / f"cut{n}.mp4"
    slots = []
    for i, _ in enumerate(lines):
        s = _ftv.slot_seconds(str(d_), n, i, _gaps)
        v = d_ / "voice" / f"v-{n}-{i}.mp3"
        f = d_ / "frames" / f"f-{n}-{i}.png"
        if not v.exists() or not f.exists():
            sys.exit(f"❌ 조각 없음: {v.name if not v.exists() else f.name}")
        slots.append(s if s is not None else _ftv.MIN_SLOT)
    need = round(sum(slots), 3)
    acc = 0.0
    for i, s in enumerate(slots):
        rows.append({"kind": "rcard" if c.get("rcard") else "scene",
                     "clip": str(clip) if clip.exists() else "",
                     "frame": str(d_ / "frames" / f"f-{n}-{i}.png"),
                     "voice": str(d_ / "voice" / f"v-{n}-{i}.mp3"),
                     "sec": round(s, 3),
                     # 🔴 컷 안 «누적» 오프셋 — 꼬리 되감기가 아니다
                     "off": round(acc, 3), "need": need,
                     # 🔴 그 컷만 화면을 아래로 미는 값 (위 셸 주석 참고)
                     "shiftY": int(c.get("shiftY") or 0),
                     "barsIn": bool(c.get("rcard") and n == _bars_cut and i == 0)})
        acc += s
# 착지 · CTA — 목소리가 없는 정지 카드
for name, key in (("land", "landSec"), ("cta", None)):
    p = d_ / "frames" / f"f-{name}.png"
    if not p.exists():
        continue
    sec = float(sb["meta"].get("landSec", 2.5)) if key else float(sb.get("cta", {}).get("sec", 2.5))
    rows.append({"kind": "card", "clip": "", "frame": str(p), "voice": "", "sec": round(sec, 3)})

(w / "rows.json").write_text(json.dumps(rows, ensure_ascii=False, indent=1))
print(f"▶ 조각 {len(rows)}개 · 총 {sum(r['sec'] for r in rows):.1f}초")
PY

N=$(python3 -c "import json;print(len(json.load(open('$W/rows.json'))))")
# 🔴 썸네일 띠를 얹는 프레임 수 (30fps · 0.4초). v1 THUMB_FRAMES 와 **같은 값이어야 한다** —
#    갈리면 편마다 썸네일 오프셋이 달라진다(publish-buffer 는 BUFFER_THUMBNAIL_MS=200 고정).
THUMB_FRAMES=12
# 🔴 **`LT_CLIP_PUSH` — 클립에만 거는 아주 느린 카메라 밀기** (2026-08-27 사용자 비교 요청).
#    왜 클립에만 거나: 제목 띠·자막은 **뒤에** 얹히므로 여기서 밀어도 글자는 안 움직인다.
#    합성본 전체에 걸면 띠까지 같이 커져서 규격이 무너진다(띠 481px 이 계약이다).
#    값은 «구간 전체에 걸친 배율»이다 — 0.02 면 2% 커진다. 기본 0 = 안 건다.
#    ⚠️ 이 편 사용자는 정지 이미지 편에서 「모션이 어지럽다」로 한 번 반려했다 —
#    클립은 이미 움직이므로 다른 자리지만, 값을 올릴 때 그 이력을 본다.
PUSH="${LT_CLIP_PUSH:-0}"
# 🔴 **대본이 스위치다 — 파일이 아니다** (2026-08-27 실측). 전에는 «f-ttlband.png 가
#    있으면 얹는다»였는데, `meta.thumbBand` 를 뺀 뒤에도 낡은 파일이 남아 첫 0.4초에
#    큰 띠가 얹혔다 — 사용자가 「띠가 켜졌다가 작아진다」로 잡았다. 파일 존재를
#    스위치로 쓰면 «지워야 산다»가 되고, 안 지워지는 날 조용히 틀린다.
WANT_TB=$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
print(1 if m.get('thumbBand') else 0)" "$DIR")

# ── 조각마다 영상 한 토막 ─────────────────────────────────────────────────────
for i in $(seq 0 $((N - 1))); do
  read -r KIND CLIP FRAME SEC SHIFTY BARSIN OFF NEED <<<"$(python3 -c "
import json;r=json.load(open('$W/rows.json'))[$i]
print(r['kind'], r['clip'] or '-', r['frame'], r['sec'], r.get('shiftY') or 0,
      1 if r.get('barsIn') else 0, r.get('off') or 0, r.get('need') or r['sec'])")"
  OUT="$W/seg-$(printf %02d "$i").mp4"
  # 🔴 장면 컷에 클립이 없으면 **소리 내고 죽는다** (2026-08-28 실측 · CLAUDE.md §9).
  #    전에는 조용히 검은 화면으로 넘어가 exit 0 이었다 — 두 편이 자막만 뜬 채 40초
  #    검정으로 나갔고 3점 표본에서야 잡혔다. gen-clips 는 cutN.raw.mp4 를 내므로
  #    자르기 전이면 clips/cutN.mp4 로 이어 두는 것까지가 클립 단계다.
  if [ "$KIND" = "scene" ] && [ "$CLIP" = "-" ]; then
    echo "❌ 조각 $i(scene) 에 클립이 없다 — clips/cut{n}.mp4 를 만들어라 (raw 를 자르거나 복사)" >&2
    exit 1
  fi
  if [ "$KIND" = "scene" ] && [ "$CLIP" != "-" ]; then
    # 🔴 클립 **끝에서** SEC 만큼 떼어 쓴다 — 움직임이 뒤에 몰려 있다
    # 🔴 `cuts[].shiftY` — 그 컷만 화면을 **아래로** 민다 (2026-08-25).
    #    제목 띠가 커지면서(ADR-0049 · y0~495) 어른 얼굴 윗부분이 띠에 잘리는 컷이 생겼다.
    #    위 495px 는 띠가 불투명하게 덮으므로 그만큼 밀어도 **보이는 손실이 없다** —
    #    잘리는 건 아래쪽이고, 그 자리는 대개 가구·바닥이다.
    #    🔴 클립을 다시 굽지 않고 합성에서 푼다(0원). 재생성은 프레이밍 자체가
    #    틀렸을 때만 한다.
    CLEN=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$CLIP")
    # 🔴 **컷 하나를 클립 하나가 앞에서 뒤로 «한 번» 지나간다** (2026-08-28 · ADR-0132).
    #    전에는 줄마다 `CLEN − 그 줄 길이` 라 3줄이면 **같은 꼬리를 세 번** 틀었다
    #    (실측 42/90 컷). 이제 컷의 총 필요초로 시작점을 한 번 잡고 줄은 누적으로 민다.
    #    꼬리를 쓴다는 연출은 그대로다 — Kling 은 움직임을 뒤에 몰아 넣는다.
    SS=$(python3 -c "print(round(max(0.0, $CLEN - $NEED) + $OFF, 3))")
    if python3 -c "exit(0 if $SS + $SEC > $CLEN + 0.05 else 1)"; then
      echo "  ⚠️  조각 $i: 클립이 모자랍니다 (클립 ${CLEN}초 · 필요 ${NEED}초) — 끝이 잘립니다" >&2
    fi
    # 🔴 **썸네일 띠** — 맨 앞 조각의 첫 THUMB_FRAMES 프레임에 «띠만 높인 같은 화면»을 얹는다.
    #    v1(compose-reel.sh)에 있던 걸 **v2 로 포팅**한다 (2026-08-27). 그 전까지 v2 로
    #    합성한 편은 `f-ttlband.png` 를 굽고도 아무도 안 얹어 **조용히 빠져 있었다** —
    #    렌더도 합성도 통과하고 산출물만 틀린 자리다(CLAUDE.md §9). 입 모션이 v2 로
    #    오면서 빠졌던 것과 같은 종류의 회귀다(위 주석 참조).
    #    0.4초인 이유: 1프레임(33ms)은 인스타 재인코딩이 놓친다(prepend-cover.sh 실측).
    # 밀기 — 2배로 키워 zoompan 을 돌리고 다시 1080x1920 으로 낸다(계단 방지)
    PUSHFC=""
    if python3 -c "exit(0 if float('$PUSH') > 0 else 1)"; then
      PZ=$(python3 -c "
import math
sec=float('$SEC'); n=max(1,int(round(sec*30)))
print(f\"{float('$PUSH')/n:.6f}\")")
      PMAX=$(python3 -c "print(f\"{1+float('$PUSH'):.4f}\")")
      PUSHFC=",scale=2160:3840,zoompan=z='min(zoom+${PZ},${PMAX})':d=1:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=1080x1920,setsar=1"
    fi
    TBFC=";[oa]null[o]"
    TBIN=()
    if [ "$i" = "0" ] && [ "$WANT_TB" = "1" ] && [ -f "$DIR/frames/f-ttlband.png" ]; then
      TBIN=(-loop 1 -t "$SEC" -i "$DIR/frames/f-ttlband.png")
      TBFC=";[oa][2:v]overlay=0:0:enable='lt(n,$THUMB_FRAMES)'[o]"
    fi
    # 🔴 `${TBIN[@]+...}` — macOS 기본 bash 3.2 는 **빈 배열 확장을 «미설정»으로 본다.**
    #    `set -u` 아래서 `"${TBIN[@]}"` 만 쓰면 첫 조각 다음에 곧바로 unbound variable 로
    #    죽는다(2026-08-27 실측 — 조각 01 에서 합성이 멈췄다).
    ffmpeg -y -ss "$SS" -t "$SEC" -i "$CLIP" -i "$FRAME" ${TBIN[@]+"${TBIN[@]}"} -filter_complex \
      "[0:v]scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,pad=1080:$((1920+SHIFTY)):0:$SHIFTY:color=0x14161B,crop=1080:1920:0:0,setsar=1${PUSHFC}[v];[v][1:v]overlay=0:0:format=auto[oa]$TBFC" \
      -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -preset veryfast "$OUT" >/dev/null 2>&1
  else
    # 연구 카드·착지·CTA — 꽉 찬 판을 그대로 세운다
    # 🔴 **선생님 입 모션** (2026-08-22 사용자 지시 「입이 움직이는 것처럼 진짜 말하는 것처럼」).
    #    옛 `compose-reel.sh` 에 있던 기능인데 **v2 로 오면서 빠졌다** — 회귀다(2026-08-25 발견).
    #    `f-mouth-m1|m2.png` 는 선생님만 든 투명 프레임이라 얹으면 그 자리의 입만 바뀐다
    #    (같은 CSS 로 그렸으니 자리가 어긋날 수 없다).
    #    3단 순환: 다문(원본) → 반쯤(m1) → 활짝(m2) → 반쯤(m1). 한 바퀴 0.30초.
    #    🔴 연구 컷에만 붙인다 — 말이 없는데 입이 움직이면 더 이상하다.
    M1="$DIR/frames/f-mouth-m1.png"; M2="$DIR/frames/f-mouth-m2.png"
    # 🔴 **막대가 차오른다** (2026-08-25 · ADR-0065). 첫 선명한 연구 컷 **첫 줄**의
    #    앞머리 0.36초 동안 채움 0.15 → 0.45 → 0.75 를 얹고 그 뒤는 기준 프레임(=100%)이다.
    #    `f-bars-*.png` 는 그 프레임을 채움만 바꿔 구운 **같은 화면**이라 다른 데가 안 튄다.
    #    🔴 입 모션보다 **먼저** 얹는다 — 순서를 바꾸면 막대 프레임이 입을 덮어
    #    앞머리 0.36초 동안 입이 멈춘다(그 자리가 말이 시작되는 자리다).
    B1="$DIR/frames/f-bars-1.png"; B2="$DIR/frames/f-bars-2.png"; B3="$DIR/frames/f-bars-3.png"
    BARSOK=0
    [ "$BARSIN" = "1" ] && [ -f "$B1" ] && [ -f "$B2" ] && [ -f "$B3" ] && BARSOK=1
    if [ "$KIND" = "rcard" ] && [ -f "$M1" ] && [ -f "$M2" ]; then
      P=0.30
      if [ "$BARSOK" = "1" ]; then
        BIN="-loop 1 -t $SEC -i $B1 -loop 1 -t $SEC -i $B2 -loop 1 -t $SEC -i $B3"
        BFC="[b][4:v]overlay=0:0:enable='lt(t,0.12)'[bb1];\
[bb1][5:v]overlay=0:0:enable='between(t,0.12,0.24)'[bb2];\
[bb2][6:v]overlay=0:0:enable='between(t,0.24,0.36)'[bs];"
        BSRC="bs"
      else
        BIN=""; BFC=""; BSRC="b"
      fi
      # shellcheck disable=SC2086
      ffmpeg -y -loop 1 -t "$SEC" -i "$FRAME" -loop 1 -t "$SEC" -i "$M1" \
             -loop 1 -t "$SEC" -i "$M2" -loop 1 -t "$SEC" -i "$M1" $BIN -filter_complex \
        "[0:v]scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2:color=0x14161B,setsar=1[b];\
$BFC\
[$BSRC][1:v]overlay=0:0:enable='between(mod(t,$P),0.075,0.150)'[m1];\
[m1][2:v]overlay=0:0:enable='between(mod(t,$P),0.150,0.225)'[m2];\
[m2][3:v]overlay=0:0:enable='between(mod(t,$P),0.225,0.300)'[o]" \
        -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -preset veryfast "$OUT" >/dev/null 2>&1
    else
    ffmpeg -y -loop 1 -t "$SEC" -i "$FRAME" -filter_complex \
      "[0:v]scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2:color=0x14161B,setsar=1[o]" \
      -map "[o]" -an -c:v libx264 -pix_fmt yuv420p -r 30 -preset veryfast "$OUT" >/dev/null 2>&1
    fi
  fi
  printf "  %s %s %.2fs\n" "$(printf %02d "$i")" "$KIND" "$SEC"
done

# ── 소리 — 줄마다 목소리 + 숨, 카드는 무음 ────────────────────────────────────
for i in $(seq 0 $((N - 1))); do
  read -r VOICE SEC <<<"$(python3 -c "
import json;r=json.load(open('$W/rows.json'))[$i]
print(r['voice'] or '-', r['sec'])")"
  # 🔴 중간 산출은 **wav** 다. AAC 조각을 `-c copy` 로 이어 붙이면 프레임 경계 때문에
  #    무음 조각이 조용히 짧아진다 — 실측: 영상 27.7초인데 소리가 23.6초에서 끊겼고
  #    착지·CTA 5초가 통째로 무음이 됐다. wav 는 길이가 정확하고 마지막에 한 번만 인코딩한다.
  AOUT="$W/aud-$(printf %02d "$i").wav"
  if [ "$VOICE" != "-" ]; then
    ffmpeg -y -i "$VOICE" -af "aresample=44100,apad" -t "$SEC" -ac 1 -c:a pcm_s16le "$AOUT" >/dev/null 2>&1
  else
    ffmpeg -y -f lavfi -t "$SEC" -i anullsrc=r=44100:cl=mono -c:a pcm_s16le "$AOUT" >/dev/null 2>&1
  fi
done

# ── 이어 붙이기 ───────────────────────────────────────────────────────────────
: > "$W/vlist.txt"; : > "$W/alist.txt"
for i in $(seq 0 $((N - 1))); do
  echo "file '$W/seg-$(printf %02d "$i").mp4'" >> "$W/vlist.txt"
  echo "file '$W/aud-$(printf %02d "$i").wav'" >> "$W/alist.txt"
done
ffmpeg -y -f concat -safe 0 -i "$W/vlist.txt" -c copy "$W/video.mp4" >/dev/null 2>&1
ffmpeg -y -f concat -safe 0 -i "$W/alist.txt" -c copy "$W/audio.wav" >/dev/null 2>&1

# ── 전환음 — BGM 대신, 편당 1종을 컷 경계마다 (2026-08-28 · ADR-0117) ──────────
# 🔴 BGM 은 폐지됐다(사용자 확정 «배경음악 없애자, 화면 전환음으로 몰입»). 은행은
#    brand/assets/sfx/ — 특수한 편만 meta.sfx 로 덮는다.
#    경계 = 조각 누적 시각(마지막 끝 제외) — 소리가 컷이 바뀌는 그 순간에 떨어진다.
# 🔴 기본은 sfx-tick (2026-08-28 사용자 «"혼난 뒤 아이 머릿속"에 활용했던 화면 전환
#    소리로 대체하자» · ADR-0129). 혼난뒤(=미워)는 compose-reel.sh 구판의 brand/sfx/
#    은행에서 경계 5곳 중 4곳이 tick 이었다 — 그 파일을 sfx-tick.wav 로 승격했다.
#    합성 청취로 고른 sfx-pluck-soft 는 은행에 남긴다(meta.sfx 로 선택 가능).
SFXNAME=$(python3 -c "
import json
try: m=json.load(open('$DIR/storyboard.json')).get('meta') or {}
except Exception: m={}
print(m.get('sfx') or 'sfx-tick')")
SFXF="$(cd "$(dirname "$0")/.." && pwd)/brand/assets/sfx/${SFXNAME}.wav"
AMIX="$W/audio.wav"
if [ -f "$SFXF" ]; then
  # 🔴 경계는 **컷**이 바뀔 때만이다 — 조각(rows)은 자막 «줄» 단위라 그대로 쓰면
  #    줄 바뀔 때마다 울린다(첫 합성 실측 22곳 — 1.8초마다 띵). 프레임 이름의 컷 번호
  #    (f-N-i)로 가른다. 사용자 규격: «화면 전환 시» 1종 (ADR-0117).
  DELAYS=$(python3 -c "
import json, re
rows=json.load(open('$W/rows.json'))
def cid(r):
    m=re.search(r'f-(\d+)-', str(r.get('frame','')))
    return m.group(1) if m else str(r.get('frame',''))
t=0.0; out=[]
for i, r in enumerate(rows[:-1]):
    t+=float(r['sec'])
    if cid(rows[i+1]) != cid(r):
        out.append(str(int(round(t*1000))))
print(' '.join(out))")
  if [ -n "$DELAYS" ]; then
    NB=0; FC=""; MIXIN="[0:a]"
    for ms in $DELAYS; do
      FC="${FC}[1:a]adelay=${ms}|${ms}[s$NB];"
      MIXIN="${MIXIN}[s$NB]"; NB=$((NB+1))
    done
    # normalize=0 — 목소리 레벨을 안 건드린다. 전환음은 짧고 조용해서 얹기만 하면 된다.
    ffmpeg -y -i "$W/audio.wav" -i "$SFXF" -filter_complex \
      "${FC}${MIXIN}amix=inputs=$((NB+1)):duration=first:normalize=0[a]" \
      -map "[a]" -c:a pcm_s16le "$W/audio-sfx.wav" >/dev/null 2>&1 && AMIX="$W/audio-sfx.wav"
    echo "  ♪ 전환음 ${SFXNAME} × ${NB}곳"
  fi
else
  echo "  ⚠️ 전환음 없음: $SFXF — 무음 경계로 나간다 (ADR-0117)"
fi

# 🔴 소리를 **영상 길이에 맞춰 채운 뒤** 자른다. apad 없이 -shortest 만 쓰면 소리가 짧을 때
#    영상이 잘려 착지·CTA 가 통째로 사라진다 (실측 2026-08-23).
ffmpeg -y -i "$W/video.mp4" -i "$AMIX" -filter_complex "[1:a]apad[a]" \
  -map 0:v -map "[a]" -c:v copy -c:a aac -b:a 128k -shortest "$DIR/reel.mp4" >/dev/null 2>&1

D=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$DIR/reel.mp4")
S=$(ffprobe -v error -select_streams v:0 -show_entries stream=width,height -of csv=p=0 "$DIR/reel.mp4")
printf "\n✅ %s/reel.mp4 · %s · %.1f초\n" "$DIR" "$S" "$D"
echo "   👤 다음: ship-check → 게이트 ② (mp4 + 텍스트 시트)"
