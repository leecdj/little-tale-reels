#!/usr/bin/env bash
# stills-to-clips.sh — 장면 정지 그림을 켄번즈 클립으로 굽는다 (크레딧 0)
#
# 왜 있나 (2026-08-25 사용자 확정 「우리도 영상 형식 말고 이미지 형식으로 하자」):
#   벤치마크 RefPost0017 는 컷 밀도 0.205 로 **사실상 정지 일러스트 + 미세 줌**인데
#   좋아요 N · 댓글 N 이 나왔다. 클립을 굽지 않으면
#     · 크레딧 0 (컷당 7.5크레딧 $X 가 통째로 사라진다)
#     · 그림이 컷당 2장(시작·끝) → **1장**
#     · Kling 산출물 결함(방향 역전 · 인물 반토막 · 의상 표류)이 **원천적으로 없다**
#
# 🔴 합성기를 고치지 않는다. `clips/cut{n}.mp4` 라는 **같은 자리**에 같은 규격으로 넣는다 —
#    🔴 **이름이 갈려 있었다** (2026-08-27 실측). 여기는 `v-{n}.mp4` 로 쓰고
#    `compose-reel-v2.sh` 는 `cut{n}.mp4` 를 읽는다. 합성기는 클립이 없으면 **조용히**
#    검은 화면으로 넘어가서, 둘째 편 36초가 통째로 «제목 띠 + 리스트 판 + 자막»만
#    나왔다 — 그림이 한 장도 안 들어갔는데 합성은 exit 0 이었다.
#    파일 이름은 두 스크립트의 **계약**이다. 🔴 이 주석이 「CONTRACTS 에 적었다」고
#    말해 왔는데 **거기 없었다** — `check-harness.py` 는 산출물 이름을 문자열로 찾아서
#    만들어지는 이름(`f"cut{n}.mp4"`)을 못 잡는다(LESSONS 2026-08-27 이 이미 진단했다).
#    이름을 고르는 자리는 `scripts/_clip_path.py` 이고 강제는 `_clip_path.test.sh` ⑦ 이다
#    (ADR-0135). 여기를 또 옮기면 그 테스트가 잡는다.
#    compose-reel-v2.sh · render-reel-frames.sh · check-render.py · ship-check.sh 가 전부 그대로 돈다.
#    실측: 켄번즈 4초 클립이 ship-check 와 같은 임계(freezedetect n=0.001 d=0.4)에서 **정지 0초**.
#
# 🔴 한 항목의 컷들은 **줌이 이어진다.** 항목이 2컷이면 앞 컷 1.00→1.035, 뒤 컷 1.035→1.07 이라
#    두 컷이 «끊기지 않는 한 장면»으로 읽힌다 (ADR-0044 가 클립 하나를 나눠 쓰는 것과 같은 그림).
#
# 쓰는 자리 — 음성 편의 고정 순서에 한 칸 끼어든다:
#   gen-voice-onetake.py → fit-to-voice.py → **stills-to-clips.sh** → render-reel-frames.sh
#   → compose-reel-v2.sh → prepend-cover.sh
#   (fit-to-voice 가 `sec` 을 다시 쓰므로 반드시 그 뒤다)
#
# 사용:  ./scripts/stills-to-clips.sh output/drafts/{slug} [--cut N] [--force]
set -euo pipefail

D="${1:?폴더를 주세요 — 예: output/drafts/2026-08-25-슬러그}"
ONLY=""; FORCE=""
shift || true
while [ $# -gt 0 ]; do
  case "$1" in
    --cut)   ONLY="${2:?--cut 뒤에 번호}"; shift 2 ;;
    --force) FORCE=1; shift ;;
    *)       shift ;;
  esac
done

SB="$D/storyboard.json"
[ -f "$SB" ] || { echo "❌ $SB 없음"; exit 1; }
mkdir -p "$D/clips"

# 클립 길이는 Kling 과 같게 둔다 — compose 의 clipFrom 스태거(연구 컷)가 5초를 전제한다
# 🔴 **밖에서 늘릴 수 있게 연다** (2026-08-27 · ZOOM·ALT 와 같은 손잡이 · ADR-0097).
#    왜: 착지 컷의 낭독을 늦추자(사용자 「이 부분부터 끝까지 조금 너무 빠르다」)
#    자리가 5.82초가 되어 5.04초 클립을 넘겼고 `S38` 이 반려했다. 정지 그림 편(ZOOM=0)에서
#    길이를 늘리는 건 **같은 그림을 더 오래 트는 것**뿐이라 0원이고 그림도 안 바뀐다.
#    🔴 기본값은 그대로 5.04 다 — Kling 클립을 쓰는 편은 이 값을 넘길 수 없다(진짜 상한이다).
#    🔴 연구 컷의 `clipFrom` 스태거는 5초 안쪽 값이라 늘려도 그대로 유효하다.
# 🔴 줌 폭·방향을 밖에서 조절한다 (2026-08-25 · 울컥하는순간 편 사용자 반려 「모션이 어지러워」).
#    기본값은 **바꾸지 않는다** — 이 스크립트를 만든 편의 결과가 그대로 나와야 한다.
#    ZOOM=0.03 처럼 낮추면 움직임이 줄고, ALT=0 이면 항목마다 방향이 뒤집히지 않는다
#    (교대가 어지러움의 주범이었다 — 항목마다 밀었다 뺐다 하면 시선이 계속 방향을 다시 잡는다).
# 🔴 **정지 편(`meta.clipMotion:"still"`)은 기본값이 0 이다** (2026-08-27 사용자 확정
#    「clipMotion still 이면 ZOOM=0 기본으로 고치고」 · ADR-0097).
#    왜: 이 스크립트는 `meta.clipMotion` 을 **안 읽었다.** 정지 편에서 컷 하나를 다시
#    구우려고 그냥 돌리면 기본 0.07 이 걸려 **그 컷에만 켄번즈 줌이 붙는다** — 다른 컷은
#    전부 정지인데 한 컷만 움직인다. 실측 2026-08-27: 착지 컷을 늘려 다시 굽자
#    「줌 1.00000→1.07000」으로 나왔고 **어떤 게이트도 안 잡았다**(CLAUDE.md §9 —
#    안 터지고 조용히 틀리는 자리). 편이 이미 파일에 «정지»라고 적어놨는데 도구가 안 봤다.
#    🔴 밖에서 준 `ZOOM` 은 그대로 이긴다 — 정지 편에 일부러 줌을 넣는 길은 남긴다.
_CLIPMOTION="$(python3 -c "import json,sys
try: print((json.load(open(sys.argv[1],encoding='utf-8')).get('meta') or {}).get('clipMotion') or '')
except Exception: print('')" "$SB")"
# 🔴 **컷 단위 `cuts[].still` 도 본다** (2026-09-02 사용자 반려 「정지 이미지에서는 모션
#    줌인 이런 게 없어야 하는데 왜 있는 거야」). 위 주석이 예언한 사고가 **섞인 편에서**
#    그대로 났다: 이 편은 Kling 컷과 정지 컷이 섞여 있어 `meta.clipMotion` 을 못 켠다
#    (앞 컷들은 진짜 클립이다). 그래서 기본 0.07 이 걸려 정지 컷 넷에 줌이 붙었고,
#    `check-clip-motion` 은 정지 컷을 **아예 건너뛰므로** 아무 게이트도 안 잡았다.
#    편 단위 손잡이가 컷 단위 편성을 못 쓴다 — `plan-clips` 가 같은 이유로 오늘 고쳐졌다.
#    👉 굽는 컷이 전부 `still` 이면 기본 0. 밖에서 준 ZOOM 은 여전히 이긴다.
#    🔴 **«굽는 컷»으로 세야 한다 — «편의 모든 컷»이 아니다** (2026-09-02 · 같은 사고의 2차).
#      첫 판은 편 전체를 세서 `all(still)` 을 봤다. 그런데 이 스크립트는 **섞인 편에서
#      `still` 컷만 굽는다**(아래 `_mixed` 갈래 — 안 그러면 산 클립을 덮어쓴다). 그래서
#      섞인 편은 `all(still)` 이 늘 거짓이고 **기본 0.07 이 그대로 걸렸다** — 굽는 컷이
#      전부 정지인데 전부 줌이 붙는다. 사용자가 잡은 그 화면이 정확히 이 자리였고,
#      그날은 사람이 `ZOOM=0` 을 손으로 넘겨서 넘어갔다. **손으로 넘긴 것은 기계가 아니다.**
_ALLSTILL="$(python3 -c "import json,sys
try:
    d=json.load(open(sys.argv[1],encoding='utf-8'))
    only=sys.argv[2]
    cs=[c for c in (d.get('cuts') or []) if c.get('kind')=='scene' and not c.get('rcard')]
    if only:
        cs=[c for c in cs if str(c.get('n'))==only]
    elif any(c.get('still') for c in cs):
        cs=[c for c in cs if c.get('still')]      # 섞인 편 — 아래 갈래가 굽는 것과 같은 집합
    print('1' if cs and all(c.get('still') for c in cs) else '')
except Exception: print('')" "$SB" "${ONLY:-}")"
if [ "$_CLIPMOTION" = "still" ] || [ -n "$_ALLSTILL" ]; then ZOOM="${ZOOM:-0}"; else ZOOM="${ZOOM:-0.07}"; fi
ALT="${ALT:-1}"
# 🔴 컷 경계 크로스페이드 (2026-08-25 사용자 «화면 전환이 끊겨, 이미지가 자연스럽게
#    넘어가도록» — 정지(ZOOM=0)로 가니 하드컷 11번이 그대로 «끊김»으로 읽혔다).
#    각 클립의 **머리**에 앞 컷 그림→이 컷 그림 페이드를 굽는다 — compose 는 클립을
#    순서대로 이어 붙일 뿐이라 합성을 한 줄도 안 고치고 전환이 부드러워진다.
#    같은 그림을 잇는 컷(뜻 컷 등)은 페이드가 없다 — 원래 이음매가 안 보이는 자리다.
#    xfade 는 offset 계산이 사고 이력이 있으나(VIDEO.md) 여기는 offset=0 고정·정지 입력이라
#    변수 자체가 없다. CROSSFADE=0 으로 끈다.
CROSSFADE="${CROSSFADE:-0.25}"

# 🔴 **컷마다 길이가 다르다** (2026-08-28 · ADR-0132). 전에는 `CLIP_SEC` 이 환경변수라
#    **편 전체에 하나**였다 — 컷마다 다른 길이를 줄 방법이 없었다. 계획이 있으면
#    컷별 값을 쓰고, 밖에서 준 `CLIP_SEC` 은 그대로 이긴다(손잡이를 안 막는다).
#    🔴 «밖에서 줬는지»는 기본값을 넣기 **전에** 잡아야 한다 — 넣고 나면 항상 값이
#    있어서 구분이 안 된다. `[ -n ... ] && VAR=1` 로 쓰면 안 된다 — 이 스크립트는
#    `set -e` 라 조건이 거짓일 때 **스크립트가 그 줄에서 죽는다**.
if [ -n "${CLIP_SEC:-}" ]; then CLIP_SEC_SET=1; else CLIP_SEC_SET=""; fi
CLIP_SEC="${CLIP_SEC:-5.04}"
PLANF="$D/clips/.clip-plan.json"
FPS=30
W=1080; H=1920

TMP="/tmp/lt-s2c.$$.txt"
trap 'rm -f "$TMP"' EXIT

python3 - "$SB" "$ONLY" "$ZOOM" "$ALT" > "$TMP" <<'PY'
import json, sys, collections
sb, only = json.load(open(sys.argv[1], encoding="utf-8")), sys.argv[2]
zoom, alt = float(sys.argv[3]), sys.argv[4] != "0"
cuts = sb["cuts"]

# 항목(rank) 별로 컷을 묶는다 — 같은 항목이면 줌이 이어진다
by_item = collections.defaultdict(list)
for c in cuts:
    if c.get("rcard"):          # 연구 컷은 굽지 않는다. 불투명 판이 뒤를 다 덮는다
        continue                # (compose 가 앞 클립을 되쓴다 — ADR-0043)
    by_item[c.get("rank") or f"_{c['n']}"].append(c["n"])

# 🔴 **섞인 편에서는 `cuts[].still` 이 붙은 컷만 굽는다** (2026-09-02 · K77 의 실행 쪽).
#    K77(2026-09-01)이 «이탈 전 구간만 클립을 사고 뒤쪽은 정지로 둔다»를 세우면서
#    `cuts[].still` 을 만들었는데, **읽는 쪽이 검사기뿐이었다.** 이 스크립트는 그 필드를
#    안 보고 전 컷을 구웠고, `cut{n}.mp4` 는 `_clip_path` 우선순위에서 Kling 산출물
#    (`cut{n}.raw.mp4`)을 **이긴다** — 즉 방금 크레딧을 주고 산 클립을 조용히 덮는다.
#    실측(2026-09-02-말안듣는3가지이유): Kling 컷0·1·2 에 13.5크레딧을 쓴 직후 이 스크립트를
#    돌리자 셋 다 켄번즈로 갈렸다. 파일은 멀쩡히 있고 스크립트도 성공으로 끝나서
#    **합성본을 보기 전엔 안 보인다**(CLAUDE.md §9 의 그 병).
#    👉 한 컷이라도 `still` 이 붙어 있으면 «섞인 편»이고, 그때는 그 컷들만 굽는다.
#    아무 컷에도 없으면 종전대로 전 컷을 굽는다(정지 편 · 재고 불변).
_mixed = any(c.get("still") for c in cuts if not c.get("rcard"))

for c in cuts:
    if c.get("rcard"):
        continue
    n = c["n"]
    if only and str(n) != str(only):
        continue
    if _mixed and not c.get("still") and not only:
        continue        # 섞인 편의 «클립을 사는 컷» — 여기서 덮으면 크레딧이 버려진다
    grp = by_item[c.get("rank") or f"_{n}"]
    i, k = grp.index(n), len(grp)
    # 항목마다 미는 방향을 번갈아 — 전부 밀면 34초가 한 방향으로만 흐른다
    idx = list(by_item).index(c.get("rank") or f"_{n}")
    push = (idx % 2 == 0) if alt else True
    # 🔴 항목 안에서 줌이 **이어져야** 한다. 빼기(out)면 구간 배정도 뒤집는다 —
    #    안 뒤집으면 앞 컷이 1.035→1.00 으로 끝나고 뒤 컷이 1.07 에서 다시 시작해
    #    항목 한가운데서 그림이 튄다 (2026-08-25 첫 실행에서 실제로 났다).
    j = i if push else (k - 1 - i)
    z0 = 1.0 + zoom * (j / k)
    z1 = 1.0 + zoom * ((j + 1) / k)
    # 🔴 컷이 실제로 쓰는 시간을 같이 낸다 — 램프는 «클립 길이»가 아니라 «컷 길이»를 타야 한다
    # 🔴 컷의 img 를 같이 낸다 — 착지처럼 «다른 컷의 그림»을 쓰는 컷이 폴백 스캔으로
    #    엉뚱한 장면(가까운 번호)을 집는 것을 막는다 (2026-08-25 실측: 컷18 이 마트를 집었다)
    print(f"{n}\t{z0:.5f}\t{z1:.5f}\t{'in' if push else 'out'}\t{float(c.get('sec') or 2.0):.3f}\t{c.get('img') or ''}")
PY

made=0
while IFS=$'\t' read -r n z0 z1 dir csec cimg; do
    # 🔴 굽을 초(CSEC · 대문자) — 컷 자리(csec · 소문자, 줌 램프가 타는 값)와는 다른
    #    변수다. 셸은 대소문자를 가리므로 안 겹치지만 헷갈리면 안 된다.
    CSEC="$CLIP_SEC"
    if [ -z "${CLIP_SEC_SET:-}" ] && [ -f "$PLANF" ]; then
      CSEC=$(python3 -c "import json,sys
p=json.load(open(sys.argv[1])); n=int(sys.argv[2])
print(next((c['dur'] for c in p['cuts'] if c['n']==n), sys.argv[3]))" \
        "$PLANF" "$n" "$CLIP_SEC")
    fi
    # 그림 고르기: **컷의 img** → 이 컷 파일 → 앞 컷 (없으면 실패)
    src=""
    [ -n "$cimg" ] && [ -f "$D/scenes/$cimg" ] && src="$D/scenes/$cimg"
    [ -z "$src" ] && for cand in "$D/scenes/cut$n.png" "$D/scenes/cut$n-a.png"; do
        [ -f "$cand" ] && { src="$cand"; break; }
    done
    if [ -z "$src" ]; then
        for k in $(seq $((n-1)) -1 0); do
            [ -f "$D/scenes/cut$k.png" ] && { src="$D/scenes/cut$k.png"; break; }
        done
    fi
    [ -n "$src" ] || { echo "  ✗ 컷$n: 쓸 그림이 없다 (scenes/cut$n.png)"; exit 1; }

    # 🔴 **돈 주고 산 클립은 절대 안 덮는다** (2026-09-03 · ADR-0250).
    #    `cut{n}.raw.mp4` 는 Kling 산출물이다 — 그게 있으면 이 컷은 크레딧을 치렀다.
    #    위 `_mixed` 가드(2026-09-02)는 «`still` 이 하나라도 있는 편»에서만 걸린다.
    #    그래서 **`still` 이 하나도 없는 편**(전부 Kling)은 「전 컷을 굽는다」 갈래로 빠져
    #    **네 컷이 통째로 켄번즈로 덮였다** (2026-09-03 실측 · 내거만지지마 · 18크레딧).
    #    합성도 픽셀 게이트도 전부 초록이었고 **사용자가 영상을 보고 잡았다** — 클립이
    #    Kling 인지 켄번즈인지는 어느 검사도 안 본다(§9 의 «조용히 틀리는» 자리).
    #    👉 «`still` 이냐»가 아니라 **«돈이 들어갔냐»**로 막는다. 이게 더 강한 불변식이다:
    #       편성이 어떻든, `--cut` 으로 직접 부르든, 산 클립은 안 덮인다.
    if [ -f "$D/clips/cut$n.raw.mp4" ] && [ -z "$FORCE" ]; then
        echo "  ⏭  컷$n 건너뜀 — **산 클립이 있다**(clips/cut$n.raw.mp4). 켄번즈로 덮으면"
        echo "      치른 크레딧이 버려진다. 정말 정지로 내리려면 --force 를 주세요."
        continue
    fi

    # 켄번즈 — zoompan 은 d=1 + on(프레임 번호)으로 굴린다.
    # 🔴 d=120 처럼 두면 입력 프레임마다 120장을 뱉어 길이가 120배가 된다 (실측 4초 → 480초).
    # 🔴 **램프는 컷 길이를 탄다** (2026-08-25 사용자 「모션이 너무 어지러워 흔들려서」).
    #    클립은 5.04초인데 컷은 2초만 쓴다. 5.04초짜리 램프를 깔면 컷이 배정된 줌 구간의
    #    **앞 40% 만** 지나고, 다음 컷이 자기 구간 시작값에서 열려 **경계에서 줌이 툭 튄다**
    #    (실측: 컷11 이 1.000→1.009 에서 끝나고 컷12 가 1.023 에서 시작).
    #    항목 안 연속성이 설계 의도였는데 정반대가 됐다 — 컷마다 점프가 생겼다.
    #    👉 컷 길이에 맞춰 굴리면 컷11 이 1.000→1.023 을 다 지나고 컷12 가 거기서 잇는다.
    # 🔴 **ZOOM=0 = 진짜 정지** (2026-08-25 사용자 «모션이 움직이는게 어지러워» 2차 판정).
    #    줌 0.07 교대 → 0.06 한 방향 연속까지 낮췄는데도 어지럽다는 판정이 왔다.
    #    레퍼런스(@benchmark_ag)가 정확히 이 형식이다 — 컷 밀도 0.205, 화면 변화는 컷 전환뿐.
    #    zoompan 자체를 안 거친다: 정수 반올림 흔들림(jitter)이 원천적으로 없다.
    if python3 -c "exit(0 if float('$ZOOM') == 0 else 1)"; then
        if [ -n "${PREV_SRC:-}" ] && [ "$PREV_SRC" != "$src" ] && \
           python3 -c "exit(0 if float('$CROSSFADE') > 0 else 1)"; then
            # 그림이 바뀌는 경계 — 클립 머리 CROSSFADE 초를 앞 그림에서 페이드
            ffmpeg -nostdin -y -v error \
                -loop 1 -framerate "$FPS" -t "$CROSSFADE" -i "$PREV_SRC" \
                -loop 1 -framerate "$FPS" -t "$CSEC" -i "$src" \
                -filter_complex "[0:v]scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,setsar=1[a];[1:v]scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,setsar=1[b];[a][b]xfade=transition=fade:duration=$CROSSFADE:offset=0" \
                -t "$CSEC" -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 \
                -movflags +faststart "$D/clips/cut$n.mp4"
            echo "  ✓ 컷$n  $(basename "$src")  정지 + 페이드인 ${CROSSFADE}s"
        else
            ffmpeg -nostdin -y -v error -loop 1 -framerate "$FPS" -i "$src" -t "$CSEC" \
                -vf "scale=$W:$H:force_original_aspect_ratio=increase,crop=$W:$H,setsar=1" \
                -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -movflags +faststart \
                "$D/clips/cut$n.mp4"
            echo "  ✓ 컷$n  $(basename "$src")  정지"
        fi
        PREV_SRC="$src"
        made=$((made+1))
        continue
    fi
    frames=$(python3 -c "print(max(1,int(${csec:-2.0} * $FPS)))")
    if [ "$dir" = "in" ]; then
        zexpr="$z0+($z1-$z0)*on/$frames"
    else
        zexpr="max($z1-($z1-$z0)*on/$frames,1.0)"
    fi
    ffmpeg -nostdin -y -v error -loop 1 -framerate "$FPS" -i "$src" -t "$CSEC" \
        -vf "scale=$((W*2)):$((H*2)):force_original_aspect_ratio=increase,crop=$((W*2)):$((H*2)),zoompan=z='$zexpr':d=1:x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':s=${W}x${H},setsar=1" \
        -an -c:v libx264 -pix_fmt yuv420p -preset medium -crf 20 -movflags +faststart \
        "$D/clips/cut$n.mp4"
    echo "  ✓ 컷$n  $(basename "$src")  줌 $z0→$z1 ($dir)"
    made=$((made+1))
done < "$TMP"

echo "✅ $made 개 · $D/clips/  (크레딧 0)"

# 🔴 굽고 나서 **바로 잰다** — 정지 게이트가 ship-check 까지 미뤄지면 그때 전부 다시 굽는다
if python3 -c "exit(0 if float('$ZOOM') == 0 else 1)"; then
    echo "▶ 정지 검사 건너뜀 — ZOOM=0 은 정지가 형식이다 (ship-check 는 meta.clipMotion 으로 면제)"
    exit 0
fi
echo "▶ 정지 검사 (ship-check 와 같은 임계 n=0.001 d=0.4)"
bad=0
while IFS=$'\t' read -r n _z0 _z1 _d csec; do
    f="$D/clips/cut$n.mp4"
    [ -f "$f" ] || continue
    # 🔴 컷이 실제로 쓰는 구간만 잰다 — 뒤에 남는 꼬리는 화면에 안 나간다
    if ffmpeg -hide_banner -nostdin -t "${csec:-2.0}" -i "$f" -vf "freezedetect=n=0.001:d=0.4" \
         -map 0:v -f null - 2>&1 | grep -qi 'freeze_start'; then
        echo "  ✗ $(basename "$f") 정지 구간 있음 — 줌 폭을 키우세요"; bad=1
    fi
done < "$TMP"
[ "$bad" = 0 ] && echo "  ✓ 쓰는 구간 전부 정지 0초"
exit "$bad"
