#!/usr/bin/env bash
# 릴스 프레임 렌더 — 1080×1920 PNG.
#
#   장면(scene) → **투명 오버레이** — 자막 1종만 얹힌다 (T11 · REEL-GRAMMAR §5)
#   CTA         → 불투명 전체 프레임 (이야기 밖 엔드카드 · ADR-0009)
#
# 제목 카드·해설(칠판) 프레임은 2026-08-16 폐기 — 한 편에 자막이 6종이라 완주가 깎였다
# (REEL-DIAGNOSIS §2②). 규격 준수는 렌더 뒤 `check-render.py --reel` 이 픽셀에서 판정한다.
#
# 왜 세로로 쌓아 한 번에 찍고 자르는가: Chrome 을 프레임마다 띄우면 프로파일 충돌 +
# 좀비 프로세스가 쌓인다 (docs/VIDEO.md 함정 4).
#
# 사용법: ./scripts/render-reel-frames.sh output/drafts/{슬러그}
# 필요:   {폴더}/storyboard.json · {폴더}/scenes/
set -euo pipefail

# 🔴 **«파일이 있다»는 «다 썼다»가 아니다** (2026-09-03 신설).
#    바로 위 `alarm 90` 이 Chrome 을 시간으로 죽인다(안 죽으면 안 끝나므로 필요하다).
#    그런데 그 알람이 **쓰는 도중에** 떨어지면 반쯤 쓰인 PNG 가 남고, 성공 판정이
#    `[ -f ]` 하나라 **그대로 통과했다.**
#    실측(아무렇지않은척): `f-bars-1.png` 이 **26KB** 로 남았다(짝인 f-bars-2·3 은 472KB).
#    렌더가 «성공»으로 끝났고, 합성까지 갔고, 픽셀 게이트(R11-2)가 마지막에 잡았다.
#    🔴 PNG 는 끝에 `IEND` 청크가 온다 — 그게 있으면 다 쓴 것이다. 크기 문턱은 안 쓴다
#    (프레임마다 정상 크기가 달라 문턱이 곧 거짓말이 된다).
_png_done() {  # _png_done <파일> — 다 쓰인 PNG 인가
  [ -f "$1" ] || return 1
  tail -c 8 "$1" | od -An -tx1 | tr -d ' \n' | grep -qi '49454e44ae426082'
}
# 🔴 전 세션 정지 신호 (2026-08-25 · scripts/halt.sh). 「조용히 틀린 산출물」이 나오는
#    상태에서 다른 세션이 이걸 돌리는 걸 막는다. 손 통지는 한 곳만 놓쳐도 뚫린다.
# 🔴 정지 신호를 **레포 루트에서** 찾는다 (2026-08-27 실측 버그).
#    바로 아래 «실행 중 편집 방어»가 자기를 `$TMPDIR` 로 복사해 exec 하는데, 그 사본에서는
#    `dirname "$0"` 이 임시 폴더라 `halt.sh` 를 못 찾는다 → `|| exit 3`. 그래서 정지가
#    안 걸려 있는데도 **정지 코드로 죽었다** — 「halt.sh: No such file or directory」 한 줄
#    뒤에 exit 3 이라 «다른 세션이 멈춰뒀나»로 읽힌다. 없는 가드보다 나쁜, 엉뚱한 것을
#    가리키는 가드다(CLAUDE.md §8 의 `-C` 사고와 같은 계열).
_lt_halt_dir="${LT_ROOT:+$LT_ROOT/scripts}"; _lt_halt_dir="${_lt_halt_dir:-$(dirname "$0")}"
"$_lt_halt_dir/halt.sh" check render || exit 3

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
SRC="$DIR/storyboard.json"
[ -f "$SRC" ] || { echo "❌ storyboard.json 없음: $SRC"; exit 1; }

# 🔴 **정본 칸이 비면 여기서 멈춘다** (2026-10-01 신설 · ADR-0575).
#    `reel-frame.html` 은 빈 칸을 «옛 설계»로 조용히 그린다 — 그래서 사장님이
#    「CTA 가 왜 바뀌었나, 예전 규칙을 물고 있네」를 보셨다. 템플릿을 터뜨리면
#    재고 37편의 재렌더가 깨지므로, **새 편만** 여기서 막는다.
#    `check-storyboard` S123 이 대본 단계에서 이미 보지만, 렌더는 대본을 안 거치고도
#    불릴 수 있다 — «규칙은 있는데 기계가 한 줄도 없다»를 또 만들지 않는다.
if python3 "$ROOT/scripts/_reel_defaults.py" --check "$DIR" >/tmp/lt-rd-$$.log 2>&1; then :; else
  _RDD="$(basename "$DIR")"
  case "$_RDD" in
    2026-1[0-9]-2[0-9]*|2026-1[1-2]-*|202[7-9]-*)
      echo "❌ 정본 칸이 어긋나 렌더를 멈췄습니다 — $_RDD" >&2
      sed 's/^/   /' /tmp/lt-rd-$$.log >&2
      echo "   🔴 빈 칸은 «실패»가 아니라 «옛 설계»로 그려집니다. 정본: brand/reel-defaults.json" >&2
      rm -f /tmp/lt-rd-$$.log; exit 1 ;;
    *) : ;;   # 재고는 경고도 안 한다 — 새 규칙은 앞으로만 적용한다
  esac
fi
rm -f /tmp/lt-rd-$$.log

CHROME="${CHROME:-$("$ROOT/scripts/_resolve-chrome.sh")}"   # 원격 세션(리눅스)은 _resolve-chrome.sh 가 /opt/pw-browsers/chromium 을 찾는다 (2026-09-13). 🔴 $ROOT 로 — 이 스크립트는 자기를 /tmp 로 복사해 돌므로 $(dirname "$0") 는 /tmp 다 (2026-09-14 실측: 물먹고싶어 편이 여기서 막혔다)

# 🔴 **실행마다 고유해야 하는 것들** (2026-08-18 · 다른 세션이 실측으로 잡아준 사고).
# 고정 포트 4599 + 고정 파일명 `brand/_sb.json` 을 쓰고 있었고, 서버는 `pgrep` 으로
# **이미 떠 있는 것을 재사용**했다. 두 세션이 동시에 렌더하면 늦게 들어온 쪽이
# **상대의 _sb.json 을 읽는다** — 렌더가 성공하고 픽셀 게이트도 통과해서 **조용히 섞인다.**
# 실제 피해: F1 편(미워) 합성물의 착지 카드·CTA 가 F3 편(거짓말) 내용으로 나갔다.
#
# 겹치는 자리가 포트 하나가 아니라 넷이었다 — 하나만 고치면 나머지로 또 샌다:
#   ① 포트 4599            ② `brand/_sb.json`·`_sbscenes/`·`_rfview.html`
#   ③ `/tmp/lt-frames-$i.png`  ④ `--user-data-dir=/tmp/lt-rf`
# 특히 ④ 는 아래 `pkill -f "user-data-dir=/tmp/lt-rf"` 와 짝이 되어 **남의 Chrome 을
# 렌더 도중에 죽였다.** 전부 `$$`(PID)로 가른다.
# 🔴 **포트가 동나면 죽지 말고 «커널이 주는 포트»로 간다** (2026-08-27 실측).
#    이 자리에서 렌더가 통째로 멈춰 있었다: 4600~4899 **300개 중 299개**를 죽은
#    `python3 -m http.server` 가 잡고 있었고(전부 PPID 1 = 고아 · 오래된 건 8/19 것),
#    스크립트는 「빈 포트를 못 찾았습니다」로 죽었다. 원인은 위 trap 이 **SIGKILL 을 못
#    받는** 것이다 — 세션이 강제 종료되면 정리가 안 돌고 서버만 남는다. 한 주 쌓였다.
#    고정 범위를 고집할 이유가 없다. 못 찾으면 `bind(0)` 으로 커널에게 받는다 —
#    범위는 «사람이 알아보기 쉬우라고» 있는 것이지 계약이 아니다.
#    🔴 고아를 여기서 **죽이지는 않는다.** 남의 렌더가 돌고 있을 수 있고, 이 레포는
#    청소용 `pkill` 이 남의 Chrome 을 렌더 도중에 죽인 사고를 이미 겪었다(위 ④).
#    대신 몇 개나 새고 있는지 **말해준다** — 치우는 건 사람이 판단한다.
PORT="${LT_RENDER_PORT:-$(python3 -c "
import random, socket

def free(p):
    s = socket.socket()
    try:
        s.bind(('127.0.0.1', p)); return True
    except OSError:
        return False
    finally:
        s.close()

for _ in range(200):
    p = random.randint(4600, 4899)
    if free(p):
        print(p); break
else:
    s = socket.socket(); s.bind(('127.0.0.1', 0)); p = s.getsockname()[1]; s.close()
    import sys
    print('⚠️ 4600~4899 가 동났다 — 커널이 준 포트 %d 로 간다.' % p, file=sys.stderr)
    print('   죽은 렌더 서버가 남아 있을 수 있다. 세어 보려면:', file=sys.stderr)
    print('   scripts/reap-render-servers.sh --count', file=sys.stderr)
    print(p)")}"
RUN="_rf-$$"                       # brand/ 아래 이 실행만의 방
UDD="/tmp/lt-rf-$$"                # Chrome 프로파일
SRVPID=""
cleanup() {
  [ -n "$SRVPID" ] && kill "$SRVPID" 2>/dev/null || true
  # 내가 띄운 Chrome 만 죽인다 — 예전엔 프로파일 경로가 공유라 남의 것까지 죽였다
  pkill -f "user-data-dir=$UDD" 2>/dev/null || true
  rm -rf "$ROOT/brand/$RUN" "$UDD" /tmp/lt-frames-$$-*.png
}
trap cleanup EXIT

# 🔴 레거시 필드 가드 — 이 스크립트는 make-storyboard.sh 없이도 단독 실행된다.
# 템플릿이 안 받는 필드를 조용히 무시하면 승인본과 영상이 갈린다(그래서 여기서 한 번 더 본다).
# **frames/ 를 지우기 전에** 본다 — 계약 위반으로 죽으면서 지난 렌더까지 날리면 안 된다.
python3 - "$SRC" <<'PY' || exit 1
import json, re, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
dead = ("title", "question", "board", "sub", "midCta", "caption", "beat", "teacherCommentary")
# 🔴 beat 는 SC(시트콤)에서만 부활했다 (ADR-0037 · S52 가 기계로 잰다) — 계약(S2)과 같은 예외.
#    이 목록은 계약의 사본이라 계약만 고치면 여기서 걸린다 — 2026-08-19 에 실제로 걸렸다.
_fmt = (d.get("meta") or {}).get("format")
_dead = tuple(k for k in dead if not (k == "beat" and _fmt == "SC"))
bad = [f"컷{c.get('n')}.{k}" for c in d.get("cuts", []) for k in _dead if c.get(k)]
kinds = {c.get("kind") for c in d.get("cuts", [])}
if kinds - {"scene"}:
    bad.append(f"kind={sorted(kinds - {'scene'})} — 제목 카드·해설 프레임은 폐기됐다")
# 🔴 에셋 존재는 **여기서** 본다. 계약(check-storyboard.py)은 승인 게이트 ①에서 도는데
# 그때는 그림이 아직 없다 — 거기서 요구하면 게이트를 통과할 수 없다. 렌더는 실제로 파일이 필요하다.
import os
scenes = os.path.join(os.path.dirname(sys.argv[1]), "scenes")
# 🔴 **엔드카드가 장면을 안 쓰면 그 파일도 요구하지 않는다** (2026-09-20 · ADR-0442).
#    기본 엔드카드는 이제 고정 인사 그림(`_cta-wave.png`)이라 `cta.img` 를 안 그린다.
#    그런데 이 가드는 그대로 남아 **아무도 안 보는 그림**을 계속 요구했다 — 실측으로
#    바로 걸렸다(이 ADR 작업 중 렌더가 여기서 죽었다). 쓰지 않는 것을 요구하는 가드는
#    막는 게 아니라 **헛도는 것**이다(CLAUDE.md §커밋 위생 11).
#    `meta.ctaArt == "scene"` 인 편만 실제로 그 그림을 그리므로 거기서만 존재를 본다.
cta_img = (d.get("cta") or {}).get("img")
if (d.get("meta") or {}).get("ctaArt") == "scene" and cta_img \
        and not os.path.exists(os.path.join(scenes, cta_img)):
    bad.append(f"cta.img 파일 없음: scenes/{cta_img} — 장면 생성(Phase 4)을 먼저 돌려라 "
               "(meta.ctaArt='scene' 편만 이 그림을 쓴다)")
# 착지 카드는 **마지막 컷 그림을 다시 쓴다**(새로 생성하지 않는다). 그 파일이 없으면
# 카드가 빈 사각형으로 나가므로 여기서 막는다.
#
# 🔴 **어느 그림을 쓰는지는 착지 종류가 정한다** (2026-08-18):
#     resolved → `cutN.png`   (마지막 프레임 = 사건이 끝난 얼굴)
#     open     → `cutN-a.png` (첫 프레임 = 아직 안 풀린 얼굴)
#   열린 착지에 끝난 얼굴을 쓰면 그림이 «다 풀렸다»를 먼저 말해서 질문이 죽는다.
#   `-a` 는 컷 생성 때 이미 만들어진 파일이라(LESSONS §2 시작·끝 두 장) 추가 생성이 0이다.
m = d.get("meta") or {}
_open = (m.get("landing") or "resolved") == "open"
_ready = m.get("insight") and (
    (m.get("landQ") and len(m.get("landChoices") or []) == 2) if _open else m.get("takeaway"))
if _ready:
    last = (d.get("cuts") or [{}])[-1].get("img")
    if not last:
        bad.append("착지 카드: 마지막 컷에 img 가 없다 — 장면 생성(Phase 4)을 먼저 돌려라")
    else:
        want = re.sub(r"\.png$", "-a.png", last, flags=re.I) if _open else last
        # 🔴 **시작 그림은 이제 부를 때만 나온다** (2026-09-02 · ADR-0199). 컷 하나에
        #    그림 하나가 기본이라 `-a` 가 없는 편이 정상이다. 그러니 «없다»로 막지 않고
        #    끝 그림으로 내려간다 — 대신 **무엇을 잃는지 매번 찍는다**
        #    (`gen-clips.sh` 가 같은 자리에서 쓰는 방식이다).
        #    되찾으려면 마지막 컷에 `startImg: true` 를 켜면 된다.
        if _open and not os.path.exists(os.path.join(scenes, want)):
            if os.path.exists(os.path.join(scenes, last)):
                print(f"   ⚠️  착지 카드: 시작 그림 scenes/{want} 이 없어 **끝 그림**"
                      f"(scenes/{last})으로 갑니다.", file=sys.stderr)
                print( "      잃는 것: 열린 착지의 «아직 안 풀린 얼굴». 끝난 얼굴은 "
                       "질문하기 전에 답을 줍니다.", file=sys.stderr)
                print(f"      되찾으려면 마지막 컷에 `startImg: true` 를 켜고 "
                       "`scene-prompt.py` → `gen-scenes.sh` 를 다시 도세요 (그림 $X).",
                      file=sys.stderr)
                want = last
        if not os.path.exists(os.path.join(scenes, want)):
            bad.append(f"착지 카드: scenes/{want} 없음 — "
                       + ("열린 착지는 **사건 전** 그림(-a)을 쓴다. 끝난 얼굴을 쓰면 "
                          "질문하기 전에 답을 준다" if _open else "마지막 컷 그림을 재사용한다"))
if bad:
    print("❌ 폐기된 필드가 남아 있다 (REEL-GRAMMAR §5 자막 1종):")
    for b in bad:
        print("   -", b)
    print("   → scripts/make-storyboard.sh 로 계약을 먼저 통과시켜라")
    sys.exit(1)
PY

# 🔴 **폴더를 통째로 지우지 않는다** (2026-08-23). 아래 지문 비교로 «바뀐 프레임만»
#    다시 굽기 때문이다. 전부 다시 굽고 싶으면 `FRAME_ALL=1` 을 준다.
OUT="$DIR/frames"; mkdir -p "$OUT"
if [ "${FRAME_ALL:-0}" = "1" ]; then rm -f "$OUT"/*.png; echo "   ♻︎ FRAME_ALL=1 — 전부 다시 굽는다"; fi

# 프레임 목록 — **대사 한 줄에 프레임 하나**다. 이름이 곧 파일명이 된다: f-{컷}-{줄}.png
# 대사가 여러 줄인데 자막 프레임이 하나면 말이 바뀌어도 글자가 안 바뀐다.
NAMES="$(python3 -c "
import json; d=json.load(open('$SRC',encoding='utf-8'))
n=[]
for c in d['cuts']:
    vo = c.get('vo')
    lines = vo if isinstance(vo, list) else ([vo] if vo else [])
    n += [f\"{c['n']}-{i}\" for i in range(max(1, len(lines)))]
m = d.get('meta') or {}
_o = (m.get('landing') or 'resolved') == 'open'
# 🔴 **속마음극장 편은 착지 카드를 안 그린다** (2026-09-11 · ADR-0362). 이 조건은
#    reel-frame.html 의 «if(landReady && !series)» 와 **한 쌍**이다 — 여기가 프레임
#    🔴 여기 주석에 역따옴표를 쓰면 안 된다 — 이 블록은 python3 -c "..." 안이라
#       셸이 명령으로 실행한다(실측 2026-09-12: «reel-frame.html: command not found»).
#    «이름 목록»이고 저기가 «그리는 쪽»이라, 한쪽만 고치면 이름과 그림이 **한 칸씩
#    밀린다.** 실측(2026-09-11): 템플릿만 고쳤더니 f-cover 가 투명판이 되고 f-covov 가
#    불투명 카드가 됐다(R11-1·R11-12 가 잡았다). 고칠 때는 반드시 둘 다.
_series = str(m.get('series') or '').strip()
if (not _series) and m.get('insight') and ((m.get('landQ') and len(m.get('landChoices') or []) == 2) if _o else m.get('takeaway')):
    n.append('land')
# 🔴 「이럴 땐, 이 한마디」 — 닫힌 커튼 카드 (2026-09-22 · ADR-0474). **CTA 바로 앞**이다.
#    이 줄은 reel-frame.html 의 «if (sayLine)» 블록과 **한 쌍**이다 — 위 land 주석과 같은
#    이유로, 한쪽만 고치면 이름과 그림이 한 칸씩 밀린다.
if str(m.get('parentLine') or '').strip(): n.append('say')
if d.get('cta'): n.append('cta')
if m.get('title'): n.append('covov')   # 커버 오버레이 — 첫 컷 위 (투명 · ADR-0032)
if m.get('title'): n.append('cover')   # 커버 카드 — 인스타 썸네일 (불투명)
# 🔴 **여는 판** (meta.openCuts · 2026-09-24 · ADR-0520) — 앞 몇 «컷» 동안 뜨는 큰 손글씨
#    인용 한 장. 이 줄은 reel-frame.html 의 «if (parseInt(m.openCuts, 10) > 0)» 와 **한 쌍**
#    이다 — 위 land·say 주석과 같은 이유로, 한쪽만 고치면 이름과 그림이 한 칸씩 밀린다.
#    조건도 같아야 한다: openCuts 가 0 보다 크고 coverQuote 가 있어야 그린다.
try: _op = int(m.get('openCuts') or 0)
except Exception: _op = 0
if _op > 0 and str(m.get('coverQuote') or '').strip(): n.append('open')
print(' '.join(n))")"
N="$(echo "$NAMES" | wc -w | tr -d ' ')"
# 🔴 **대본이 더는 안 쓰는 프레임은 지운다** (2026-08-25). `NAMES` 가 «이 대본이 원하는
#    전부»인데, 안 만든 프레임이 **지난번 것으로 남아** 합성에 그대로 실렸다:
#    착지 투표를 폐지(ADR-0055)했더니 `f-land.png` 가 디스크에 남아 다음 합성에
#    다시 들어갈 뻔했다. `compose-reel-v2.sh` 는 «파일이 있으면 쓴다»라서 대본이
#    무엇을 원하는지 모른다 — 아는 건 여기뿐이라 여기서 끊는다.
#    🔴 오늘만 여덟 번째 «낡은 산출물이 살아남는» 사고다(장면 파일·클립·층2 원장·이것).
#    파일이 존재하면 게이트는 전부 통과한다 — 기계가 못 잡는 자리라 규칙으로 막는다.
#    🔴 나중 단계가 따로 굽는 것(입 모션·CTA 맥박)은 지우지 않는다.
if [ "${N:-0}" -ge 1 ]; then
  KEEP="$(for x in $NAMES; do printf 'f-%s.png\n' "$x"; done
          printf 'f-mouth-m1.png\nf-mouth-m2.png\nf-ctapulse.png\nf-ttlband.png\n'
          printf 'f-ctabox.png\n'
          printf 'f-bars-1.png\nf-bars-2.png\nf-bars-3.png\n')"
  for f in "$OUT"/f-*.png; do
    [ -e "$f" ] || continue
    b="$(basename "$f")"
    printf '%s\n' "$KEEP" | grep -qxF "$b" || {
      rm -f "$f"; echo "   🧹 낡은 프레임 삭제: $b — 대본이 더는 안 쓴다"; }
  done
fi
# 🔴 **배치로 찍는다** (2026-08-18). 세로로 다 쌓아 한 번에 찍었더니 23장(=44,160px)에서
# Chrome 스크린샷이 **조용히 잘렸다** — 16장만 나오고 카드 프레임이 엉뚱한 자리에서 끊겼다.
# 1호는 8장·F3 픽스처는 10장이라 안 걸렸다. **양이 늘면 통과했던 것이 깨진다.**
# 클립 관문(gate-clips.sh)의 픽셀 게이트가 이걸 잡았다 — 없었으면 자막 없는 프레임으로 합성했다.
BATCH="${FRAME_BATCH:-6}"
# 🔴 **headless=new 는 창 높이에서 «가짜 창틀»을 뗀다** (2026-09-20 실측).
#    `--window-size=1080,1920` 을 주면 화면(뷰포트)은 **1833px** 이고, 스크린샷은
#    1920 으로 나오되 **아래 87px 이 투명**하다. 배치로 쌓아 찍으면 그 손실이
#    **배치의 마지막 조각**에 떨어진다 — 자막 프레임에선 띠 아래라 아무도 못 봤고,
#    꽉 찬 카드가 마지막에 온 날(커버) `check-render` R11-1 이 처음 잡았다.
#    브라우저에서 잰 값은 멀쩡했다(프레임 1080×1920 · 이미지가 다 덮는다) — **레이아웃이
#    아니라 «찍는 창»이 작았다.** 그래서 창을 그만큼 크게 잡고 위에서 자른다.
CHROME_PAD="${LT_CHROME_PAD:-160}"

# 🔴 한 장짜리 스크린샷은 창 높이(1920+CHROME_PAD)로 찍히므로 **규격대로 잘라서** 내보낸다.
#    안 자르면 1080x2080 이 되고 `check-render` R11-1(치수)이 잡는다.
_crop1920() {
  ffmpeg -y -v error -i "$1" -vf "crop=1080:1920:0:0" "$2" || { echo "❌ 프레임 자르기 실패: $2"; exit 1; }
  rm -f "$1"
}
echo "▶ 프레임 렌더 · ${N}장 · ${BATCH}장씩 나눠 찍는다 (한 번에 쌓으면 잘린다)"

# 이 실행만의 방을 brand/ 아래에 만든다 — 한 단계 깊어지므로 템플릿의 `../tokens.css` 가
# 서버 루트(brand/)의 tokens.css 로 정확히 걸린다. `./_sb.json`·`./_sbscenes/` 는 이 방 안이다.
rm -rf "brand/$RUN"; mkdir -p "brand/$RUN"
cp brand/templates/reel-frame.html "brand/$RUN/_rfview.html"
cp "$SRC" "brand/$RUN/_sb.json"
python3 scripts/_apply_lang.py "brand/$RUN/_rfview.html" "brand/$RUN/_sb.json"
[ -d "$DIR/scenes" ] && cp -R "$DIR/scenes" "brand/$RUN/_sbscenes" || mkdir -p "brand/$RUN/_sbscenes"
# 🔴 **엔드카드 인사 그림은 편이 아니라 브랜드가 갖고 있다** (ADR-0442). 편의 `scenes/` 에
#    없으므로 여기서 같이 깐다 — 템플릿이 `./_sbscenes/_cta-wave.png` 로 찾는다.
#    이름이 `_` 로 시작하는 이유: 편 장면(`cut1.png`…)과 섞이지 않게 하려는 것이다.
#    🔴 없으면 **조용히 빈 그림**이 나가므로 여기서 멈춘다(CLAUDE.md §커밋 위생 9).
[ -f brand/assets/character/milli-wave.png ] \
  || { echo "❌ brand/assets/character/milli-wave.png 없음 — 엔드카드 인사 그림이다 (ADR-0442)"; exit 1; }
cp brand/assets/character/milli-wave.png "brand/$RUN/_sbscenes/_cta-wave.png"

# 🔴 서버를 **재사용하지 않고 직접 띄운다.** 재사용이 곧 오염 경로였다.
( cd brand && exec python3 -m http.server "$PORT" >/tmp/lt-srv-$$.log 2>&1 ) &
SRVPID=$!
for t in 1 2 3 4 5 6 7 8; do curl -s -o /dev/null "http://localhost:$PORT/tokens.css" && break; sleep 1; done

# 🔴 **철사줄** — 내가 굽는 대본을 이 서버가 정말 내주는지 확인한다.
# 포트를 고유하게 잡아도 다음에 누가 다시 공유로 되돌리면 조용히 섞인다. 그때 여기서 죽는다.
SERVED="$(curl -s "http://localhost:$PORT/$RUN/_sb.json" | python3 -c "
import json,sys
try: print((json.load(sys.stdin).get('meta') or {}).get('title') or '')
except Exception: print('<읽기 실패>')" 2>/dev/null)"
WANT="$(python3 -c "
import json;print((json.load(open('$SRC',encoding='utf-8')).get('meta') or {}).get('title') or '')")"
[ "$SERVED" = "$WANT" ] || {
  echo "❌ 서버가 다른 대본을 내주고 있다 — 남의 편이 구워질 뻔했다"
  echo "   굽으려는 것: «${WANT}»"; echo "   서버가 준 것: «${SERVED}»"
  echo "   → 포트($PORT)를 다른 렌더와 공유하고 있다. LT_RENDER_PORT 로 갈라 주세요"; exit 1; }

# 🔴 **지문 비교 — 바뀐 프레임만 굽는다** (2026-08-23 사용자 지적: 「조그만 거 수정하는데도
#    매번 모든 재렌더 하고 이래야 하나」). 실측: 한 글자 고쳐도 27장 6분이 나갔고, 오늘
#    속도 변경·CTA 줌 제거처럼 **프레임과 무관한 수정**에도 전부 다시 구웠다.
#    지문은 브라우저가 만든다(`?manifest=1`) — 파이썬으로 다시 계산하면 두 벌이 되고,
#    갈라지는 날 «안 바뀐 걸로 착각해 옛 프레임을 내보내는» 조용한 사고가 된다.
#    CSS·JS·템플릿이 바뀌면 프레임 HTML 이 같아도 그림이 달라지므로 그 해시를 섞는다.
#    🔴 **캐릭터 에셋도 지문에 넣는다** (2026-08-25 실측 · ADR-0064). 선생님 흉상을
#    3D 로 갈아끼우고 다시 굽자 「♻︎ 그대로 두는 프레임 29/29장」으로 **전부 건너뛰었다** —
#    지문이 CSS·JS·템플릿만 보고 있어서, 그림이 통째로 바뀌었는데 «안 바뀐 걸로» 판정했다.
#    HTML 이 같아도 그 HTML 이 가리키는 **그림 파일이 바뀌면 프레임이 달라진다.**
#    (`docs/LESSONS.md` 「낡은 산출물은 게이트를 전부 통과한다」의 또 한 사례다.)
CSSH="$(cat brand/reel-frame.css brand/reel-frame-en.css brand/reel-frame.js brand/templates/reel-frame.html \
        brand/tokens.css 2>/dev/null | shasum | cut -c1-12)"
CSSH="$CSSH$(find brand/assets/character -name '*.png' -type f 2>/dev/null | LC_ALL=C sort \
             | xargs shasum 2>/dev/null | shasum | cut -c1-8)"
rm -rf "$UDD"
# 🔴 `|| true` 를 반드시 단다 — Chrome 은 스크린샷/덤프 뒤 non-zero 로 끝날 때가 있고
#    이 스크립트는 `pipefail` 이라 그게 그대로 스크립트를 죽인다(아래 배치 루프가
#    `|| true` 를 단 이유와 같다. 여기 빠뜨려서 렌더가 조용히 멈췄다).
MANI="$( { perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
  --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
  --user-data-dir="$UDD" --virtual-time-budget=4000 --dump-dom \
  "http://localhost:$PORT/$RUN/_rfview.html?manifest=1&css=$CSSH" 2>/dev/null || true; } \
  | sed -n 's/.*<div id="stage">\(\[[^<]*\]\)<\/div>.*/\1/p' || true)"
SKIP=""
if [ -n "$MANI" ]; then
  SKIP="$(NAMES="$NAMES" OUT="$OUT" MANI="$MANI" SB="$SRC" python3 - <<'PYX'
import hashlib, json, os, pathlib
names = os.environ["NAMES"].split()
out = pathlib.Path(os.environ["OUT"])
new = json.loads(os.environ["MANI"])
old = {}
mf = out / ".manifest.json"
if mf.exists():
    try: old = json.loads(mf.read_text())
    except ValueError: old = {}
# 🔴 `FRAME_ONLY` — «이 프레임만 다시 굽는다» (2026-08-24 사용자 «커버만 바꾸는 건데
#    그렇게 오래 걸릴 일인가»). 지문에 CSS·JS·템플릿 해시가 통째로 섞여 있어서 CSS 를
#    한 글자만 고쳐도 **모든 프레임이 «바뀐 것»**이 된다 — 안전하지만(규칙이 조용히
#    삼켜지는 걸 막는 장치다) 커버 두 장만 달라지는 변경에는 과하다.
#    🔴 이건 **사람이 «무엇이 바뀌는지 안다»고 선언하는 손잡이**다. 잘못 쓰면 옛 프레임이
#    그대로 나가므로 기본값은 여전히 «전부 검사»다. 지문은 어차피 새로 저장되니
#    다음 실행에서 나머지가 다시 굽히지도 않는다 — 그래서 쓸 거면 한 번에 정확히 써라.
only = [x for x in os.environ.get("FRAME_ONLY", "").replace(",", " ").split() if x]
if only:
    keep = [nm for nm in names if nm not in only and (out / f"f-{nm}.png").exists()]
else:
    keep = [nm for nm, h in zip(names, new)
            if old.get(nm) == h and (out / f"f-{nm}.png").exists()]
# 🔴 **지문은 여기서 안 쓴다** (2026-08-25). 옛 코드는 굽기 «전»에 «전부 최신»으로
#    적어서, 렌더가 중간에 죽으면 지문만 살아남고 다음 실행이 **안 구운 프레임을
#    «그대로»로 건너뛴다.** 실측: 10분 타임아웃으로 잘린 실행 뒤 다음 실행이 27/27 을
#    건너뛰었고, 서수를 첫째·둘째·셋째로 바꿨는데 **판이 옛 글귀 그대로 나갔다.**
#    영상까지 합성돼서 사람이 눈으로 보고서야 잡혔다.
#    👉 지문은 **다 굽고 난 뒤**에 쓴다 (아래 렌더 루프 끝). 중간에 죽으면 지문이
#       안 바뀌므로 다음 실행이 처음부터 다시 본다 — 느리지만 거짓말은 안 한다.
# 🔴 **대본의 내용 해시를 같이 적는다** (2026-09-02 · K85). ship-check ③ 은 「프레임이
#    대본보다 새로운가」를 **mtime** 으로 재고 있었는데, `git cherry-pick`·`checkout`·
#    `merge` 는 추적 파일을 **다시 쓰면서 mtime 을 지금으로 만든다.** 그래서 내용이
#    한 글자도 안 바뀐 편이 옮겨 심기만 해도 「프레임이 낡았다」로 반려됐다.
#    ship-check 가 머지를 막는 하드 게이트가 된 뒤로는(ADR-0177) 이게 매번 재발한다.
#    👉 시각이 아니라 **내용**을 견준다. 프레임 이름과 안 겹치도록 `_sb` 로 둔다.
_m = dict(zip(names, new))
try:
    _m["_sb"] = hashlib.sha256(pathlib.Path(os.environ["SB"]).read_bytes()).hexdigest()
except OSError:
    pass
(out / ".manifest.next.json").write_text(json.dumps(_m, ensure_ascii=False))
print(" ".join(keep))
PYX
)"
  KN=$(echo $SKIP | wc -w | tr -d ' ')
  if [ "$KN" -gt 0 ]; then echo "   ♻︎ 그대로 두는 프레임 ${KN}/${N}장 — 바뀐 것만 굽는다"; fi
fi

set -- $NAMES
i=0
while [ "$i" -lt "$N" ]; do
  CNT=$(( N - i < BATCH ? N - i : BATCH ))
  # 이 배치의 프레임이 **전부 그대로**면 통째로 건너뛴다 (배치 단위로만 건너뛴다 —
  # 스크린샷이 배치 하나를 한 장으로 찍으므로 그 안에서 골라낼 수가 없다)
  _skipbatch=1; _j=0
  while [ "$_j" -lt "$CNT" ]; do
    eval "_nm=\${$(( i + _j + 1 ))}"
    case " $SKIP " in *" $_nm "*) ;; *) _skipbatch=0 ;; esac
    _j=$(( _j + 1 ))
  done
  if [ "$_skipbatch" = "1" ]; then i=$(( i + CNT )); continue; fi
  BH=$(( 1920 * CNT ))
  SHOT="/tmp/lt-frames-$$-$i.png"
  rm -rf "$UDD" "$SHOT"
  # 🔴 --default-background-color=00000000 이 없으면 rgb 로 저장돼 오버레이가 불투명해진다.
  # Chrome 은 스크린샷 후 종료하지 않는다 → alarm + `|| true` (142가 set -e 를 죽인다).
  perl -e 'alarm 90; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
    --default-background-color=00000000 \
    --force-device-scale-factor=1 --window-size=1080,$(( BH + CHROME_PAD )) --user-data-dir="$UDD" \
    --virtual-time-budget=12000 --screenshot="$SHOT" \
    "http://localhost:$PORT/$RUN/_rfview.html?from=$i&count=$CNT" >/dev/null 2>&1 || true
  _png_done "$SHOT" || { echo "❌ 렌더 실패 (배치 $i) — 파일이 없거나 **반쯤 쓰였다**"; rm -f "$SHOT"; exit 1; }
  # 🔴 투명 검사는 **배치가 아니라 프레임**의 성질이다 (2026-08-18 · 내가 심은 버그).
  # 배치 전체에 rgba 를 요구했더니 「불투명 카드만 든 배치」에서 죽었다:
  #   미워는 프레임 9장 → [자막 6장][land·cta·cover] 이고, 둘째 배치엔 알파가 **아예 없어서**
  #   Chrome 이 정상적으로 rgb24 로 쓴다. 거짓말(23장)은 마지막 배치에 자막이 섞여 우연히 통과했다.
  #   즉 **배치 경계가 어디 떨어지느냐에 따라 깨졌다** — 다른 세션의 합성이 이걸로 막혔다.
  # 카드(land·cta·cover)는 불투명해야 맞다. 오버레이인 자막 프레임만 알파가 필요하다.
  HAS_OVL=0
  j=0
  while [ "$j" -lt "$CNT" ]; do
    eval "nm=\${$(( i + j + 1 ))}"
    # `covov` 는 **투명 오버레이**라 알파가 있어야 한다 — cover(불투명 카드)와 다르다
    case "$nm" in land|cta|cover) ;; *) HAS_OVL=1 ;; esac
    j=$(( j + 1 ))
  done
  PIX="$(ffprobe -v error -show_entries stream=pix_fmt -of csv=p=0 "$SHOT")"
  if [ "$HAS_OVL" = "1" ] && [ "$PIX" != "rgba" ]; then
    echo "❌ 투명 실패 (배치 $i · pix_fmt=$PIX · 자막 프레임 포함) — --default-background-color 확인"; exit 1
  fi
  # 🔴 **찍힌 높이를 검사한다.** 잘렸으면 여기서 멈춘다 — 조용히 짧은 이미지를 자르면
  # 자막 없는 프레임이 나오고, 그건 합성 뒤에야 드러난다.
  GOT="$(ffprobe -v error -select_streams v -show_entries stream=height -of csv=p=0 "$SHOT")"
  # 🔴 창을 CHROME_PAD 만큼 크게 잡았으므로 «정확히 BH» 가 아니라 «BH 이상»을 본다.
  #    자르기는 위에서부터라 남는 아래는 그냥 버려진다.
  [ "${GOT:-0}" -ge "$BH" ] || { echo "❌ 스크린샷이 잘렸다 (배치 $i: ${GOT}px < ${BH}px) — FRAME_BATCH 를 줄이세요"; exit 1; }
  j=0
  while [ "$j" -lt "$CNT" ]; do
    eval "name=\${$(( i + j + 1 ))}"
    ffmpeg -y -i "$SHOT" -vf "crop=1080:1920:0:$(( j * 1920 ))" "$OUT/f-$name.png" >/dev/null 2>&1
    j=$(( j + 1 ))
  done
  rm -f "$SHOT"
  i=$(( i + CNT ))
done
# 정리는 trap cleanup 이 한다 (이 실행의 방·프로파일·포트만 지운다)

# 🔴 **연구 카드가 판을 넘쳤나** (2026-09-02 · K84 · CLAUDE.md §9 그 자리다).
#    fitCards 가 하한(k=0.60)까지 줄여도 못 넣으면 전에는 **아무 말 없이** 나갔다 —
#    미워 편에서 출처 각주가 카드 밖으로 나가 자막에 덮인 채 렌더가 «성공»으로 끝났고
#    픽셀 게이트도 통과했다. 판정은 DOM 에 있으므로 픽셀로는 못 본다.
#    🔴 검사를 **여기 인라인으로 박았다가 걷어냈다** — 아무 말 없이 exit 142 로 끝났고,
#    렌더가 5분짜리라 원인을 못 좁혔다. 혼자 돌아가는 파일이면 45초에 시험된다.
#    이 스크립트는 자기 서버·포트·프로파일을 $$ 로 따로 잡는다(세션 충돌 방지).
#    🔴 이 스크립트는 `set -e` 다. 그래서 검사 호출을 **맨몸으로 두면 안 된다** —
#    인라인판이 정확히 그것 때문에 죽었다(파이프가 142 를 뱉자 -e 가 조용히 끝냈다).
#    `|| _fit=$?` 로 받고, 판정은 `if` 로 한다(`[ ] && exit` 은 거짓일 때 -e 를 또 문다).
if [ "${LT_SKIP_FIT_GATE:-0}" != "1" ]; then
  _fit=0
  "$ROOT/scripts/check-card-fit.sh" "$DIR" || _fit=$?
  # 2 = 환경 문제(크롬 없음 등) — 경고는 그 스크립트가 이미 찍었다. 렌더를 죽이지 않는다.
  if [ "$_fit" = "1" ]; then exit 1; fi
fi

# 🔴 입 모션 프레임 (2026-08-22) — 연구 컷이 있는 편만. 선생님만 든 투명 프레임 두 장이다.
# 컷마다 굽지 않는다: 연구 컷에서 선생님 자리는 전부 같으므로 편당 두 장이면 끝이다.
# 🔴 이 둘도 «바뀌었을 때만» 굽는다 (2026-08-23). 프레임을 28/28 건너뛰고도 4분이
#    걸렸는데, 입 모션 2장 + CTA 조각을 무조건 다시 구웠기 때문이다(브라우저 3회).
#    이들은 대본과 무관하고 **CSS·템플릿에만** 달려 있다 — 그 해시를 파일로 남겨 견준다.
STAMP="$OUT/.assets-$CSSH"
if [ -f "$STAMP" ] && [ -f "$OUT/f-mouth-m2.png" ]; then
  echo "   ♻︎ 입 모션·CTA 조각 그대로 (CSS 안 바뀜)"
  SKIP_ASSETS=1
else
  SKIP_ASSETS=0; rm -f "$OUT"/.assets-* ; : > "$STAMP"
fi
if [ "$SKIP_ASSETS" = "0" ] && python3 -c "import json,sys; d=json.load(open('$SRC')); sys.exit(0 if any(c.get('rcard') for c in d['cuts']) else 1)"; then
  for MV in m1 m2; do
    rm -rf "$UDD"; SHOT="/tmp/lt-mouth-$$-$MV.png"
    perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
      --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
      --default-background-color=00000000 \
      --force-device-scale-factor=1 --window-size=1080,$(( 1920 + CHROME_PAD )) --user-data-dir="$UDD" \
      --virtual-time-budget=12000 --screenshot="$SHOT" \
      "http://localhost:$PORT/$RUN/_rfview.html?tchr=$MV" >/dev/null 2>&1 || true
    _png_done "$SHOT" || { echo "❌ 입 모션 프레임 렌더 실패 ($MV) — 파일이 없거나 **반쯤 쓰였다**"; rm -f "$SHOT"; exit 1; }
    PIX="$(ffprobe -v error -show_entries stream=pix_fmt -of csv=p=0 "$SHOT")"
    [ "$PIX" = "rgba" ] || { echo "❌ 입 모션 프레임이 불투명하다 ($MV · $PIX)"; exit 1; }
    _crop1920 "$SHOT" "$OUT/f-mouth-$MV.png"
  done
  echo "   👄 입 모션 프레임 2장"
fi

# 🔴 **아트 박스 자리표** — `wave-endcard.py` 가 손 흔드는 영상을 앉힐 자리다.
#    옛 길은 명암 가장자리로 «찾았고», CTA 규격이 `cta-full` 로 바뀌자 죽었다
#    (「아트 박스 가로를 못 찾았다」 → **정지 그림으로 나간다**). 이제 알려 준다.
#    🔴 **조건을 걸지 않는다** (2026-09-22 실측). 처음엔 탭 물결과 같이 `meta.ctaTap`
#    아래 뒀는데, 사장님이 탭을 빼라고 하셔서 끄자 **자리표까지 같이 꺼져** 엔드카드가
#    정지 그림이 됐다. 자리표는 «모션»이 아니라 **손 흔드는 영상의 전제**다 —
#    둘을 한 스위치에 묶은 것이 잘못이었다.
# 🔴 **`navy` 엔드카드엔 아트 박스가 없다** (2026-10-16). 그 카드는 사진이 화면을 채우는
#    포스터라 «손 흔드는 밀리»를 앉힐 네모가 애초에 없다 — 자리표를 찾으러 가면
#    「아트 박스 가로를 못 찾았다」로 **렌더가 통째로 죽는다**(실측). 건너뛴다.
#    🔺 위 주석의 「조건을 걸지 않는다」는 **탭 물결** 이야기다 — 그때는 같은 구조의
#    카드에서 스위치만 꺼졌고, 여기는 **구조 자체가 다른 카드**다.
_CTASPEC="$(python3 -c "import json,sys;print((json.load(open(sys.argv[1])).get('meta') or {}).get('ctaSpec') or '')" "$SRC" 2>/dev/null || echo "")"
if [ "$_CTASPEC" = "navy" ]; then
  rm -f "$OUT/f-ctabox.png" "$OUT"/.ctabox-*
  echo "   ⏭  아트 박스 자리표 건너뜀 — navy 엔드카드는 사진이 화면을 채운다"
elif [ -f "$OUT/f-cta.png" ]; then
  _CTAH="$(md5 -q "$OUT/f-cta.png" 2>/dev/null || md5sum "$OUT/f-cta.png" | cut -d' ' -f1)"
  _TSTAMP="$OUT/.ctabox-$CSSH-$_CTAH"
  if [ -f "$_TSTAMP" ] && [ -f "$OUT/f-ctabox.png" ]; then
    echo "   ♻︎ 아트 박스 자리표 그대로 (CTA·CSS 안 바뀜)"
  else
    rm -f "$OUT"/.ctabox-*
    rm -rf "$UDD"; SHOT="/tmp/lt-ctabox-$$.png"
    perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
      --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
      --default-background-color=00000000 \
      --force-device-scale-factor=1 --window-size=1080,$(( 1920 + CHROME_PAD )) --user-data-dir="$UDD" \
      --virtual-time-budget=12000 --screenshot="$SHOT" \
      "http://localhost:$PORT/$RUN/_rfview.html?ctabox=1" >/dev/null 2>&1 || true
    _png_done "$SHOT" || { echo "❌ 아트 박스 자리표 렌더 실패"; rm -f "$SHOT"; exit 1; }
    _crop1920 "$SHOT" "$OUT/f-ctabox.png"
    : > "$_TSTAMP"
    echo "   📐 아트 박스 자리표"
  fi
fi

# 🔴 **썸네일 띠 프레임** (2026-08-26 · 사용자 「첫장 썸네일만 … 원컷으로」).
#    띠만 높인 투명 프레임 한 장. 합성이 첫 컷 앞 0.4초에 얹어, 그리드 썸네일에서만
#    제목 두 줄이 온전히 보이게 한다(영상 본편은 표준 399px 그대로).
#    🔴 대본과 무관하고 **제목·CSS 에만** 달려 있다 — 그런데 제목은 대본에 있으므로
#    입 모션·CTA 조각과 달리 SKIP_ASSETS 로 건너뛰지 않는다(제목이 바뀌면 다시 굽는다).
#    padding 은 meta.thumbBand(cqw). 🔴 **없으면 «23.6 으로 떨어지는» 게 아니라 아예 안 굽는다** —
#    아래 `[ -n "$TPAD" ]` 가 진실이고 이 줄에 적혀 있던 「없으면 23.6」은 2026-08-26 오후
#    철회 때 같이 안 고쳐진 낡은 문장이었다(2026-08-27 다른 세션 실측으로 발견).
# 🔴 **기본은 끔** (2026-08-26 오후 사용자 철회 「그냥 첫 0.4초만 띠가 크고 이거 없애자,
#    항상 썸네일부터 399px 이도록」). 오전에 넣은 «원컷 썸네일»을 같은 날 뒤집었다 —
#    그리드에서 앞줄이 잘리는 손실을 알고 고른 것이다(판정 아티팩트로 세 안을 보고 골랐다).
#    배선은 남긴다: `meta.thumbBand` 에 cqw 를 적은 편만 굽는다. 옛 편 재렌더도 안 깨진다.
# 🔴 **표준값 = 30cqw (띠 549px)** — 켜는 편은 이 값을 쓴다 (2026-08-27).
#    🔴 처음엔 44(700px)로 합의했다가 **사용자가 「너무 큰 것 아닌가, 다른 영상들 보면
#    이정도로 안 크던데」로 되돌렸다.** 맞는 지적이었다 — 700 은 «돋보기가 1:1 일지도
#    모른다»는 **안 잰 가정**에 든 보험이었고, 잰 값(프로필 그리드 3:4 · 240)이 요구하는
#    건 465px 이다. 안 잰 것에 화면 36% 를 거는 건 값이 안 맞는다.
#    30 이 커버하는 것: 3:4(240) 여유 84px · 4:5(285) 여유 39px. **1:1(420)은 못 막는다** —
#    돋보기가 정말 1:1 이면 제목이 전멸한다. 그때 44 로 올린다(한 글자다).
#    기본은 여전히 «끔»이다. 오후 철회는 **커버(f-cover)가 있던 전제**에서 나왔다 —
#    그때는 그리드 크롭의 책임자가 커버였다. 커버를 뺀 편은 그 전제가 사라지므로
#    (썸네일 = 영상 프레임) 띠가 다시 책임자가 된다. 전제가 바뀌면 규칙을 다시 본다.
#    44 를 고른 산수 (1cqw=10.8px · 잉크 상단 = 띠높이 − 225):
#      프로필 그리드 3:4 위 크롭 240 (원장 실측) · 돋보기 4:5 가정 285 · 1:1 가정 420
#      → 최악(1:1)에 여유 55px 를 두면 잉크 상단 475 → 띠 700px = 44cqw.
#      돋보기 타일 기하는 **원장에 없다**(EXTERNAL-FACTS). 재면 이 값을 내린다.
#    🔴 `meta.thumbBand: 0` 은 «명시적으로 끔»이다 — 기본이 켜지는 날에도 0 은 안 붙는다.
TPAD="$(python3 -c "import json,sys; d=json.load(open('$SRC',encoding='utf-8')); print((d.get('meta') or {}).get('thumbBand') or '')")"
# 🔴 **`thumbBand` 를 뺀 편의 낡은 프레임을 지운다** (2026-08-27 사용자 「두 번째 영상
#    보면 상단 띠가 한 번 바뀌었다가 켜졌다가 작아졌다」).
#    실측: 이미읽고있어요 편에 06:29 에 구운 549px `f-ttlband.png` 가 남아 있었고,
#    대본에서 `thumbBand` 를 뺀 뒤에도 **합성기가 «파일이 있으면 얹는다»** 라서 첫 0.4초에
#    549px 띠가 얹혔다가 481px 로 줄었다. 렌더도 합성도 통과했고 산출물만 틀렸다(§9).
#    🔴 원인은 «낡은 파일»이 아니라 **파일 존재를 스위치로 쓴 것**이다. 대본이 진실이다.
if [ -z "$TPAD" ]; then rm -f "$OUT/f-ttlband.png"; fi
if [ -n "$TPAD" ]; then
  rm -rf "$UDD"; SHOT="/tmp/lt-ttlband-$$.png"
  perl -e 'alarm 60; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
    --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
    --default-background-color=00000000 \
    --force-device-scale-factor=1 --window-size=1080,$(( 1920 + CHROME_PAD )) --user-data-dir="$UDD" \
    --virtual-time-budget=12000 --screenshot="$SHOT" \
    "http://localhost:$PORT/$RUN/_rfview.html?ttlband=$TPAD" >/dev/null 2>&1 || true
  _png_done "$SHOT" || { echo "❌ 썸네일 띠 프레임 렌더 실패 — 파일이 없거나 **반쯤 쓰였다**"; rm -f "$SHOT"; exit 1; }
  PIX="$(ffprobe -v error -show_entries stream=pix_fmt -of csv=p=0 "$SHOT")"
  [ "$PIX" = "rgba" ] || { echo "❌ 썸네일 띠 프레임이 불투명하다 ($PIX)"; exit 1; }
  _crop1920 "$SHOT" "$OUT/f-ttlband.png"
  echo "   🖼  썸네일 띠 프레임 (padding ${TPAD}cqw)"
fi

# 🔴 막대 차오름 프레임 (2026-08-25 · ADR-0065) — 첫 «선명한» 연구 컷 첫 줄을
#    채움 0.15 / 0.45 / 0.75 로 세 장 더 굽는다. 합성이 그 컷 앞머리 0.36초에 얹는다.
#    🔴 입 모션·CTA 조각과 달리 이건 **대본에 달려 있다**(카드 내용이 바뀌면 그림이 바뀐다).
#    그래서 `SKIP_ASSETS`(CSS 해시) 로 가르지 않고 **기준 프레임보다 낡았는지**로 본다 —
#    낡은 산출물이 게이트를 통과하는 자리를 하나 더 만들지 않는다.
BIDX="$(NAMES="$NAMES" python3 - "$SRC" <<'PYB'
import json, os, sys
d = json.load(open(sys.argv[1], encoding="utf-8"))
tgt = next((c["n"] for c in d["cuts"] if c.get("rcard") and not c.get("rpeek")), None)
# 🔴 판 없는 흉상 갈래(ADR-0343 D5)엔 막대가 없다 — `meta.research` 가 없으면 세 장을 안 굽는다.
#    구우면 같은 그림 세 장이 f-bars-* 로 남아 합성이 «차오름»을 얹는 척만 한다.
if not (d.get("meta") or {}).get("research"): tgt = None
if tgt is None: sys.exit(0)
names = os.environ["NAMES"].split()
key = f"{tgt}-0"
print(names.index(key) if key in names else "", end="")
PYB
)"
if [ -n "$BIDX" ]; then
  BASEF="$OUT/f-$(printf '%s' "$NAMES" | tr ' ' '\n' | sed -n "$((BIDX + 1))p").png"
  if [ ! -f "$OUT/f-bars-3.png" ] || [ "$BASEF" -nt "$OUT/f-bars-1.png" ]; then
    k=1
    for BF in 0.15 0.45 0.75; do
      rm -rf "$UDD"; SHOT="/tmp/lt-bars-$$-$k.png"
      perl -e 'alarm 90; exec @ARGV' "$CHROME" --headless=new --no-sandbox --disable-gpu \
        --no-first-run --no-default-browser-check --hide-scrollbars --disable-extensions \
        --default-background-color=00000000 \
        --force-device-scale-factor=1 --window-size=1080,$(( 1920 + CHROME_PAD )) --user-data-dir="$UDD" \
        --virtual-time-budget=12000 --screenshot="$SHOT" \
        "http://localhost:$PORT/$RUN/_rfview.html?from=$BIDX&count=1&bars=$BF" >/dev/null 2>&1 || true
      _png_done "$SHOT" || { echo "❌ 막대 프레임 렌더 실패 ($BF) — 파일이 없거나 **반쯤 쓰였다**"; rm -f "$SHOT"; exit 1; }
      _crop1920 "$SHOT" "$OUT/f-bars-$k.png"; k=$((k + 1))
    done
    echo "   📊 막대 차오름 프레임 3장 (기준 $(basename "$BASEF"))"
  else
    echo "   ♻︎ 막대 차오름 프레임 그대로"
  fi
fi

# 🔴 CTA 펄스 조각은 **더 안 굽는다** (2026-08-24 정리).
#    2026-08-22 에 「영상 마지막 CTA도 애니메이션처럼」으로 생겼는데, 하루 뒤
#    2026-08-23 사용자 지시로 «CTA 는 움직이지 않는다 — 줌도 버튼 펄스도 뺐다»가
#    됐다(F3-GOLDEN §6). 그때 **굽는 쪽을 안 껐다** — 합성은 이 파일을 한 번도 안
#    읽는데(읽는 곳 0) 렌더는 계속 구웠고, 픽셀 게이트가 그 조각을 «제목 띠 없는
#    본문 컷»으로 읽어 편을 하드 실패시켰다. 재고 두 편이 그걸로 막혀 있었다.
#    👉 되살리려면 이 자리에 다시 넣는다. 템플릿의 `?cta=pulse` 분기는 그대로 있다.

# 🔴 **이제 안 만드는 프레임을 치운다** (2026-08-24 신설).
#    증분 렌더(2026-08-23)는 «바뀐 것만» 굽는다 — 그래서 프레임 목록이 **줄어드는**
#    변경에서는 옛 파일이 폴더에 그대로 남는다. 실측: 거짓말 편의 착지가 투표에서
#    연구 구간으로 바뀌자(ADR-0055) `f-land.png` 가 고아로 남았다. 합성은 안 읽지만
#    폴더에 있으면 «있으니까 쓰는 것» 사고가 언제든 난다 — 이 레포가 반복해서 겪은
#    형태다(cut8.png · f-ctapulse.png 가 같은 날 같은 이유로 편을 막았다).
#    FRAME_ALL=1 로 전부 다시 굽는 것과 달리 여기는 **안 쓰는 것만** 지운다(0원).
KEEP=" "
for n in $NAMES; do KEEP="$KEEP f-$n.png "; done
if python3 -c "import json,sys; d=json.load(open('$SRC',encoding='utf-8')); sys.exit(0 if any(c.get('rcard') for c in d['cuts']) else 1)"; then
  # 🔴 막대 차오름 프레임(ADR-0065)도 여기 들어가야 한다 — 안 넣으면 바로 위에서
  #    구운 것을 이 청소가 지우고, 다음 실행이 또 굽는다(브라우저 3회가 매번 낭비된다).
  KEEP="$KEEP f-mouth-m1.png f-mouth-m2.png f-bars-1.png f-bars-2.png f-bars-3.png "
  # 🔴 `f-ttlband.png` 는 **`thumbBand` 를 적은 편만** 지킨다 — 안 적은 편에서
  #    지켜 주면 낡은 띠가 영원히 남아 첫 0.4초에 얹힌다(위 주석 실측).
  [ -n "$TPAD" ] && KEEP="$KEEP f-ttlband.png "
fi
# 🔴 **자리표는 조건 없이 지킨다** (2026-09-22 실측). 탭 물결과 한 스위치에 묶여 있어서,
#    사장님이 탭을 빼라고 하신 순간 자리표도 같이 지워졌다 — **굽자마자 청소가 지우고**
#    엔드카드가 정지 그림이 됐다(「아트 박스 가로를 못 찾았다」). 이 파일 주석이 경고하던
#    바로 그 자리를 그대로 밟았다. 자리표는 «모션»이 아니라 **손 흔드는 영상의 전제**다.
KEEP="$KEEP f-ctabox.png "
STALE=0
for f in "$OUT"/*.png; do
  [ -e "$f" ] || continue
  B="$(basename "$f")"
  case "$KEEP" in
    *" $B "*) : ;;
    *) rm -f "$f"; echo "   🧹 고아 프레임 지움: $B"; STALE=$((STALE + 1)) ;;
  esac
done
if [ "$STALE" -gt 0 ]; then
  echo "   🧹 고아 프레임 $STALE 장 정리 — 대본이 더 이상 안 부르는 프레임이다"
fi

# 🔴 **여기서 지문을 확정한다** — 위 SKIP 계산이 아니라 «다 굽고 난 뒤»다 (2026-08-25).
if [ -f "$OUT/.manifest.next.json" ]; then
  mv "$OUT/.manifest.next.json" "$OUT/.manifest.json"
fi

# 커버 — 폴더 루트로 꺼내 산출물로 만든다
[ -f "$OUT/f-cover.png" ] && cp "$OUT/f-cover.png" "$DIR/cover.png" && \
  echo "🖼  $DIR/cover.png (릴스 썸네일 · 영상엔 안 들어감)"
echo "✅ $OUT/ · $(ls "$OUT" | wc -l | tr -d ' ')장"
ls "$OUT" | sed 's/^/   /'

# 🔴 **구운 프레임이 «같은 서체»인가** (2026-08-27 · ADR-0089 · 사용자 「폰트가 중간에
#    바꼇다가 다시 원래대로 돌아가」). 렌더는 컷마다 크롬을 새로 띄우므로 서체가
#    늦게 오면 그 프레임만 대체 서체로 굳는다. 렌더가 «성공»으로 끝나고 픽셀 게이트도
#    통과하니, 여기서 안 보면 아무도 안 본다.
if [ "${LT_SKIP_FONT_GATE:-0}" != "1" ] && [ -d "$DIR/frames" ]; then
  python3 "$ROOT/scripts/check-fonts.py" "$DIR" || {
    echo "   🔴 프레임 서체가 갈렸습니다 — 다시 렌더하세요 (원격 폰트면 F1 이 원인을 짚습니다)"
    exit 1
  }
fi

# 🔴 **엔드카드의 밀리는 손을 흔든다** (2026-09-20 사장님 지시 · ADR-0442 D2 를 영상으로).
#    여기서 부른다 — «렌더 뒤에 손으로 한 번 더 돌려라»를 지시로 적으면 안 돌린다
#    (CLAUDE.md §9 · make-reel 삽질방지 ⑨·⑯ 이 같은 처방을 두 번 썼다). 렌더가
#    `f-cta.png` 를 새로 구울 때마다 뚫린 자리가 메워지므로, **뚫는 자리는 렌더 끝**이다.
#    클립이 없으면 조용히 건너뛴다 = 옛 동작(정지 그림).
# 🔴 **`navy` 엔드카드는 손 흔드는 밀리를 안 쓴다** (2026-10-16) — 그 카드엔 밀리를
#    앉힐 아트 박스가 없고, 사진(엄마와 책 읽는 한 장)이 화면을 채운다. 부르면
#    「아트 박스 가로를 못 찾았다」로 **죽는다**(실측: 435px).
if [ "$_CTASPEC" != "navy" ] && [ -f "$ROOT/brand/assets/character/milli-wave.raw.mp4" ] && [ -f "$DIR/frames/f-cta.png" ]; then
  rm -f "$DIR/frames/.cta-still.png"          # 방금 구운 판이 새 원본이다
  # 🔴 **생짜 `python3` 로 부르면 안 된다** (2026-09-20 실측). 이 맥의 기본 python3 에는
  #    numpy 가 없어서 `wave-endcard.py` 가 `ModuleNotFoundError` 로 죽었고, 아래 폴백이
  #    그걸 받아 **정지 그림으로 조용히 내보냈다** — 사장님이 완성본을 보고 잡으셨다
  #    (「손흔드는 영상으로 만들었다고 이미지 자체가 움직이는」). 이 레포는 그 병을 위해
  #    `_resolve-py.sh` 를 이미 갖고 있다(`_resolve-chrome.sh`·`_resolve-higgsfield.sh` 와
  #    같은 계열) — 이 파일만 그걸 안 쓰고 있었다.
  #    🔴 소스하지 않고 **서브셸로 값만 받는다** — 그 파일은 못 찾으면 `exit 1` 이라
  #    소스하면 프레임 렌더 전체가 죽는다. 여기서는 못 찾아도 옛 동작(정지)으로 간다.
  WPY="$(bash -c '. "$1/scripts/_resolve-py.sh" >/dev/null 2>&1; printf "%s" "${PY:-}"' _ "$ROOT" 2>/dev/null || true)"
  [ -n "$WPY" ] || WPY=python3
  "$WPY" "$ROOT/scripts/wave-endcard.py" "$DIR" || {
    echo "   🔺 엔드카드 영상 배선 실패 — **정지 그림으로 나갑니다**(손이 안 움직입니다) >&2" >&2
    "$WPY" "$ROOT/scripts/wave-endcard.py" "$DIR" --revert >/dev/null 2>&1 || true
  }
fi
