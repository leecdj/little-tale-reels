#!/usr/bin/env bash
# 🔴 게시 전 점검 — **인계 직전에 반드시 한 번.** 통과 못 하면 내보내지 않는다.
#
# 왜 생겼나 (2026-08-18 F3 1호 회고):
# 이 세션에서 되돌린 것 대부분이 «만드는 법»을 몰라서가 아니라 **낡은 산출물을 내보내서**였다.
#   · 대본을 고치고 프레임을 다시 안 렌더해 옛 자막이 나갔다
#   · 음성을 다시 굽고 `fit-to-voice.py` 를 안 돌려 자막과 말이 어긋났다
#     (`recompose-reel.sh` 가 그 단계를 아예 몰랐다)
#   · 판 글귀를 바꾸고 판을 렌더해 보지 않아 「1. 라고 배려해요」가 나갔다
#   · 커버를 만들어놓고 영상에 안 넣었다
#
# 공통 형태가 하나다: **A 를 고쳤는데 A 에서 파생된 B 가 옛것이다.**
# 사람 눈으로는 안 보인다 — 파일은 멀쩡히 있고 스크립트도 성공으로 끝나기 때문이다.
# 그래서 여기서 **파생 관계를 기계가 본다.**
#
# 🔴 이 검사가 **못 하는 것**: 좋은 영상인지는 못 본다. 그건 층 2(layer2.md)와 사람 몫이다.
#    여기가 보는 건 «지금 파일들이 서로 아귀가 맞나» 하나다.
#
# 사용법: ./scripts/ship-check.sh output/drafts/{슬러그}
# 종료 코드: 0 = 통과 · 1 = 실패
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
# 🔴 `--fix` — «아직 안 한 일»만 그 자리에서 돌린다 (2026-10-01 · ADR-0586).
#    🔴 **결함은 안 고친다.** 픽셀·프레임·립싱크는 사람이 보고 판단할 자리다 —
#    검사기가 고치기 시작하면 «무엇이 왜 바뀌었나»를 아무도 못 찾는다(감사는 파일을
#    고치지 않는다 · PRINCIPLES P8 과 같은 줄).
#    그래서 이 깃발이 돌리는 것은 **명령이 적힌 todo 뿐**이고, 돌린 뒤에는 다시
#    검사하라고 말하고 끝낸다(스스로 재귀하지 않는다 — 끝없이 도는 자리를 안 만든다).
LT_FIX=0
for _a in "$@"; do [ "$_a" = "--fix" ] && LT_FIX=1; done
ROOT="${LT_ROOT:?}"; cd "$ROOT"   # 가드가 항상 물려준다 — 사본 위치로 파생하면 깨진다
SB="$DIR/storyboard.json"
[ -f "$SB" ] || { echo "❌ storyboard.json 없음: $SB"; exit 1; }

FAIL=0
step() { printf '\n▶ %s\n' "$1"; }
bad()  { printf '   ❌ %s\n' "$1"; FAIL=1; }
# 🔴 **«아직 안 한 일»과 «결함»을 가른다** (2026-10-01 신설 · ADR-0586).
#    실측: 마트 편에 돌린 ❌ 9건 중 **8건이 결함이 아니라 «아직 안 돌렸다»**였다
#    (closing.mp3 · CTA 그림 · 커버 · 표정표 · layer2). 진짜 결함은 픽셀 1건뿐인데
#    사람은 9줄을 읽고 어느 게 진짜인지 골라야 했다. #461 을 막은 18건도 같은 성격 —
#    「1편이 아직 안 끝났다」는 **한 가지 사실**을 18줄로 말한 것이다.
# 🔴 **그래도 게이트는 막는다.** 안 한 일은 안 한 것이다 — 통과시키면 closing.mp3
#    없는 편이 그대로 나간다. 바뀌는 건 «막느냐»가 아니라 **«어떻게 말하느냐»**다.
#    둘째 인자에 그 자리를 메우는 명령을 적으면 끝에서 한 덩어리로 모아 준다.
TODO_N=0; TODO_LIST=""; TODO_CMDS=""
todo() {
  TODO_N=$((TODO_N+1)); FAIL=1
  printf '   🔧 %s\n' "$1"
  TODO_LIST="${TODO_LIST}   ${TODO_N}. $1\n"
  [ -n "${2:-}" ] && TODO_CMDS="${TODO_CMDS}$2\n"
  return 0
}
ok()   { printf '   ✓ %s\n' "$1"; }
note() { printf '   🔺 %s\n' "$1"; }

echo "══ 게시 전 점검 — $DIR"

step "① 계약"
if OUT="$(python3 scripts/check-storyboard.py "$DIR" 2>&1)"; then
  ok "$(printf '%s' "$OUT" | tail -1)"
  printf '%s\n' "$OUT" | grep '🔺' | sed 's/^ */   /'
else
  printf '%s\n' "$OUT" | sed 's/^/   /'; bad "계약 실패"
fi

step "①-2 브랜드 워드마크 (ADR-0030)"
# 🔴 편이 아니라 «템플릿»을 본다 — 커버 마크가 갈리면 그날 나가는 편 전부가 갈린다.
#    편별 검사로 두면 첫 편에서 걸러도 템플릿은 그대로라 다음 편에 또 나온다.
if OUT="$(./scripts/check-brand.sh 2>&1)"; then
  printf '%s\n' "$OUT" | grep '✓' | sed 's/^ */   /'
else
  printf '%s\n' "$OUT" | grep -E '❌|      ' | sed 's/^ */   /'; bad "워드마크 불일치"
fi

step "①-3 오디오 베드 (voiced 편 계약 · 2026-08-25)"
# 🔴 왜 생겼나 — 거짓말편 재렌더 실측: 원테이크 음성도 줄 사이 무음(0.35초+)이 33초에
#    10곳인데, 베드(BGM·앰비언스) 없이 나가면 그 무음이 «디지털 정적»이라 사용자가
#    「음성이 끊긴다」로 들었다. 마트편은 bgm.mp3 가 있어 같은 구조가 1곳으로 들렸다 —
#    같은 파이프라인의 두 편이 소리 질감이 갈린 원인. compose-reel.sh 는 파일이 «있으면
#    얹는» 선택이라(compose-reel.sh `os.path.exists` 분기) 기계 검사가 0개였다.
#    베드는 gen-bgm.py($X)·gen-ambience.py 로 굽는다 — 값이 싸고 효과가 실측됐다.
if python3 - "$DIR" <<'PY'
import json, sys
d = sys.argv[1]
sb = json.load(open(f"{d}/storyboard.json"))
sys.exit(0 if sb.get("meta", {}).get("voiced") else 1)
PY
then
  # 🔴 **BGM 요구를 뒤집었다** (2026-09-02 · 사용자 지적 「우리 시스템에 bgm 없잖아」).
  #    [ADR-0117](../docs/decisions/_archive/0117-no-bgm-one-transition-sound.md)이 2026-08-27 에
  #    **BGM 자체를 폐지**했다(전환음 1종으로 갈음). 그런데 이 검사는 그대로 남아
  #    **폐지된 것을 하드 실패로 강제**하고 있었다 — 2026-09-01·09-02 두 편이 이 ❌ 를
  #    받고 `gen-bgm.py` 를 불렀고, 그중 한 편은 그 상태로 큐에 들어갔다.
  #    🔴 ADR-0117 이 BGM 을 없앤 이유가 「LESSONS 오디오 함정의 최대 지분 — 무드 오배정 ·
  #    목소리 대역 충돌 · **더킹이 착지를 무음으로 끊는** 사고가 전부 BGM 에서 났다」인데,
  #    2026-09-01 에 내가 그 사고를 실물로 겪고도(20초 이후 무음) 게이트를 따라 다시 넣었다.
  #    👉 **결정의 권위는 `docs/decisions/` 다** — 스크립트가 아니다(CLAUDE.md 지식 배선).
  #       규칙을 폐지하면 그 규칙을 강제하던 기계를 같이 걷는다(K71 과 같은 계열).
  if [ -f "$DIR/bgm.mp3" ]; then
    bad "bgm.mp3 가 있다 — BGM 은 ADR-0117 이 폐지했다(전환음 1종으로 갈음). 지우고 다시 합성해라: rm \"$DIR/bgm.mp3\""
  else ok "bgm 없음 — ADR-0117 대로다 (전환음 1종이 청각을 진다)"
  fi
  # 🔴 **더킹이 되살아났나** (ADR-0076 · 2026-08-26). BGM 구조를 «본문 고정 → CTA 에서
  #    한 번 커짐» 으로 바꿨는데, 이건 **코드 한 줄이면 조용히 되돌아간다** —
  #    `sidechaincompress` 를 다시 넣으면 본문 음량이 다시 오르내리고 사용자는 또
  #    「음성과 노래가 섞인다」를 듣는다. 그런데 완성본만 봐서는 안 보인다(길이·정지·
  #    자막 게이트 전부 통과한다). 그래서 **믹서 소스**를 직접 본다.
  #    산출물이 아니라 코드를 보는 검사라 편마다 같은 답이 나온다 — 그게 목적이다.
  #    🔴 **주석은 세지 않는다.** 첫 판이 낱말만 보고 잡아서 «이력을 적어 둔 주석»에
  #    걸렸다 — 이력은 지우면 안 되는 것이라 검사가 틀린 쪽이었다.
  #    🔴 **보는 파일은 v2 다** (2026-08-29 · ADR-0138). 전에는 v1(`compose-reel.sh`)을
  #    봤는데 편은 전부 v2 로 굽는다 — 가드가 «아무도 안 부르는 파일»을 지키고 있었다.
  #    v1 은 `_archive/` 로 갔고, 그 파일을 계속 봤다면 grep 이 빈손으로 끝나 **가드가
  #    조용히 통과**했을 것이다(CLAUDE.md §8 「안전한 척만 하는 가드」).
  #    v2 는 필터 문자열을 `-filter_complex` 인자에 직접 쓰므로 «주석 아닌 줄»만 본다.
  # 🔴 마지막 단을 **긍정 패턴**으로 둔다 — `grep -qv` 는 구현마다 exit 코드가 갈린다
  #    (이 맥의 `grep` 은 ugrep 이고, 빈 입력에 0 을 준다 → 없는데 «있다»로 읽힌다).
  if grep -n "sidechaincompress" "$ROOT/scripts/compose-reel-v2.sh" 2>/dev/null \
     | grep -v ":[[:space:]]*#" | grep -q "sidechaincompress"; then
    bad "compose-reel-v2.sh 에 sidechaincompress 가 있다 — ADR-0076 이 더킹을 걷었다(본문 고정 → CTA 램프). 되살리려면 ADR 을 먼저 뒤집어라"
  else
    ok "BGM 구조 = 본문 고정 → CTA 램프 (ADR-0076)"
  fi
  if [ -f "$DIR/ambience.mp3" ]; then ok "ambience.mp3 있음"; else
    note "ambience.mp3 없음 — 방 소리 없이 BGM 만 깔린다 (권장: gen-ambience.py)"
  fi
  # 🔴 **한 화자 구간만 속삭이고 나갔다** (2026-08-27 실측 · 사용자 「스프레이 목소리가
  #    너무 낮아 너무 소곤소곤해」). TTS 는 테이크마다 낭독을 다시 굴리므로 **한 구간만**
  #    작게 나오는 일이 생기는데, 그 편은 길이·자막·픽셀·1:1 게이트를 **전부 통과했다** —
  #    귀로만 잡히는 자리였다. 실측: 스프레이 −32.4dB vs 나머지 다섯 −15.6~−19.4dB.
  #    👉 구간별 RMS 를 재서 **가장 큰 구간과 9dB 이상 벌어지면 반려**한다. 9dB 는
  #    실측 정상 구간들의 폭(3.8dB)의 두 배 위이자, 사고 사례(13.1dB)의 아래다.
  #    사람 화자 하나뿐인 편은 구간이 하나라 이 검사가 조용히 통과한다 — 그게 맞다.
  python3 - "$DIR" <<'PYA' || FAIL=1
import glob, os, subprocess, sys
D = sys.argv[1]
takes = sorted(glob.glob(os.path.join(D, "voice", "_onetake*.mp3")))
if len(takes) < 2:
    print(f"   ✓ 화자 구간 {len(takes)}개 — 구간 간 음량 비교 해당 없음"); raise SystemExit(0)


def rms_db(p):
    # volumedetect 로 잰다 — mean_volume 을 stderr 로 준다
    out = subprocess.run(["ffmpeg", "-v", "info", "-i", p, "-af", "volumedetect",
                          "-f", "null", "-"], capture_output=True, text=True).stderr
    for ln in out.splitlines():
        if "mean_volume:" in ln:
            return float(ln.split("mean_volume:")[1].split("dB")[0].strip())
    return None


rows = [(os.path.basename(t).replace("_onetake-", "").replace("_onetake", "전체")[:-4],
         rms_db(t)) for t in takes]
rows = [(n, v) for n, v in rows if v is not None]
if len(rows) < 2:
    print("   🔺 음량을 못 쟀습니다 — ffmpeg volumedetect 출력이 없습니다"); raise SystemExit(0)
top = max(v for _, v in rows)
worst = min(rows, key=lambda r: r[1])
spread = top - worst[1]
detail = " · ".join(f"{n} {v:.1f}dB" for n, v in rows)
if spread >= 9.0:
    print(f"   ❌ 화자 구간 음량이 {spread:.1f}dB 벌어졌습니다 — 「{worst[0]}」 구간만 "
          f"속삭이고 나갑니다 ({worst[1]:.1f}dB vs 최대 {top:.1f}dB). {detail}")
    print(f"      → 그 구간을 다시 구우세요: python3 scripts/gen-voice-onetake.py {D}")
    print(f"      (물건 화자면 brand/acting-map.json `personas.prop` 이 «크게 또렷하게»를 "
          f"박아 둡니다 — 그게 빠지면 이 자리가 다시 납니다)")
    raise SystemExit(1)
print(f"   ✓ 화자 구간 음량 폭 {spread:.1f}dB (< 9dB) — {detail}")
PYA
else
  ok "무성 편 — 베드 계약 해당 없음"
fi

step "①-9 클로징 노래가 «붙어서» 나갔나 (2026-09-21 신설)"
# 🔴 왜 생겼나 — 사장님 지적(2026-09-21): 「cta에서는 노래 나온다는 거 여러 번 수십 번
#    말했는데 왜 규칙을 안 지키는 거지? 내가 시스템 규칙을 업데이트해서 매번 확인하도록
#    만들어 뒀는데」. 확인해 보니 **규칙을 보는 기계가 한 곳도 없었다.**
#    `compose-reel-v2.sh` 는 「곡은 편 폴더의 closing.mp3 다. **없으면 조용히 건너뛴다**」
#    라고 적혀 있다 — 파일이 없으면 실패가 아니라 «한 줄 안 찍고» 지나간다. 그래서
#    길이·자막·픽셀·음량 게이트를 **전부 초록으로** 통과한 편이 노래 없이 나갔다.
#    CLAUDE.md §9 「안 터지고 조용히 틀리는 자리는 기계가 본다」의 교과서 사례다.
# 🔴 존재만 보지 않는다 — **합성 뒤에 곡을 구운** 편은 파일이 있어도 완성본엔 없다.
#    그래서 `reel.mp4` 가 `closing.mp3` 보다 새로운지까지 본다.
#    (`*.mp3` 는 gitignore 라 git 이 mtime 을 다시 쓰지 않는다 — ③ 의 내용 대조가
#     필요한 자리와 다르다.)
# 🔴 소급 안 한다 — 규격이 선 날(2026-09-21) 이후 편만 본다. 그 전 편은 다시 합성하면
#    승인된 본편이 바뀐다(옛 편은 `scripts/add-closing-song.sh` 로 소리만 얹는다).
# 🔴 **B 펀치 엔딩 편에는 엔딩곡이 없다** (2026-10-05 · ADR-0626). 사장님 A/B 파일럿의
#    «없는 편»은 커튼·엔드카드·엔딩곡이 **한 덩어리로** 없고 펀치 클로즈업에서 끝난다.
#    노래는 「커튼 + CTA 구간」에만 깔리는 극장 클로징이라(compose §클로징) 그 구간이
#    없으면 **깔 자리가 없다.** 없는 물건을 조르면 이 게이트가 거짓말을 한다.
# 🔴 **거꾸로가 더 위험해서 같이 본다** — 펀치 편에 `closing.mp3` 가 남아 있으면 compose 가
#    그걸 집어서 **카드도 커튼도 없는 본편 끝에 노래만** 깐다. 이쪽은 `bad` 다(아직 안 한
#    일이 아니라 실제 결함이다 · ADR-0586 의 todo↔bad 구분).
_ENDING="$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
print(str(m.get('ending') or 'full'))" "$DIR" 2>/dev/null || echo full)"
_EPDATE="$(basename "$DIR" | cut -c1-10)"
# 🔴 **예외 하나 — `meta.tailMusicCut`** (2026-10-06 사장님 「뒤에 대사 없는 절에 효과음이나 음악을」 · ADR-0670 후속).
#    펀치 편에서 대사가 끝난 컷부터 끝까지만 `closing.mp3` 를 깐다(compose §펀치 꼬리 음악). 그 칸이 있으면
#    «본편 끝에 노래만» 이 아니라 **대사 없는 꼬리에 의도한 음악**이다. 칸 없이 파일만 있으면 여전히 `bad`.
_TMC="$(python3 -c "import json,sys
try: m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
except Exception: m={}
print(int(m.get('tailMusicCut') or 0))" "$DIR" 2>/dev/null || echo 0)"
if [ "$_ENDING" = "punch" ]; then
  if [ -f "$DIR/closing.mp3" ] && [ "${_TMC:-0}" -gt 0 ]; then
    ok "펀치 꼬리 음악 — 컷${_TMC} 부터 끝까지 closing.mp3 (meta.tailMusicCut · 사장님 2026-10-06)"
  elif [ -f "$DIR/closing.mp3" ]; then
    bad "meta.ending='punch' 인데 closing.mp3 가 있다 — 커튼도 엔드카드도 없는 본편 끝에 노래만 깔린다. 지워라: rm \"$DIR/closing.mp3\" && ./scripts/compose-reel-v2.sh \"$DIR\"  (대사 없는 꼬리에 일부러 까는 거면 meta.tailMusicCut: N)"
  else
    ok "펀치 엔딩 — 엔딩곡 없음이 규격이다 (커튼·엔드카드·엔딩곡 한 덩어리로 없다 · ADR-0626)"
  fi
elif ! printf '%s' "$_EPDATE" | grep -qE '^[0-9]{4}-[0-9]{2}-[0-9]{2}$'; then
  note "편 날짜를 폴더 이름에서 못 읽었다 ($_EPDATE) — 클로징 노래 검사를 건너뛴다"
elif [ "$_EPDATE" \< "2026-09-21" ]; then
  ok "$_EPDATE 편 — 클로징 노래 규격(2026-09-21) 이전이라 해당 없음"
elif [ ! -f "$DIR/closing.mp3" ]; then
  todo "closing.mp3 가 없다 — CTA 구간에 극장 클로징이 안 깔린 채 나간다(compose 는 조용히 건너뛴다 · 실패도 안 남긴다)" \
       "python3 scripts/gen-bgm.py \"$DIR/closing.mp3\" --sec 6 --mood playful"
elif [ -f "$DIR/reel.mp4" ] && [ "$DIR/closing.mp3" -nt "$DIR/reel.mp4" ]; then
  bad "closing.mp3 가 reel.mp4 보다 새롭다 — 곡을 굽기 «전»에 합성한 완성본이라 노래가 안 들어 있다. 다시 합성해라: ./scripts/compose-reel-v2.sh \"$DIR\" && ./scripts/prepend-cover.sh \"$DIR\""
else
  ok "클로징 노래 있음 — CTA 구간에 깔린다 ($(basename "$DIR/closing.mp3"))"
fi

step "①-4 CTA 화풍이 편과 같나 (2026-08-27 신설)"
# 🔴 왜 생겼나 — 이 편은 `meta.cast:"3d"` 인데 CTA 만 은행의 **평면 2D** 그림이 나갔다.
#    본문 열 컷이 실사 3D 인데 마지막 2.5초가 그림책 삽화라 «다른 계정»으로 읽히고,
#    그 그림은 우비·장화까지 입고 있었다(비 편 잔재). 길이·자막·픽셀 게이트는 전부
#    통과했다 — 화풍은 «틀린 픽셀»이 아니라 «다른 픽셀»이라 규격으로는 안 걸린다.
#    👉 `use-cta.sh` 가 남기는 `scenes/.cta-src` 를 읽어 meta.cast 와 맞춰 본다.
python3 - "$DIR" <<'PYC' || FAIL=1
import json, os, sys
D = sys.argv[1]
d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
if not (d.get("cta") or {}).get("sec"):
    print("   ✓ CTA 없는 편 — 해당 없음"); raise SystemExit(0)
# 🔴 **`navy` 엔드카드는 은행을 안 쓴다** (2026-10-16) — 사진이 편의 컷이 아니라
#    브랜드 자산(`assets/cta/bedtime.png`)이라 `use-cta.sh` 로 꺼낼 그림이 없다.
#    이 검사는 「편의 화풍과 CTA 밀리의 화풍이 갈렸나」를 보는 자리인데, 고정 자산은
#    편마다 갈릴 수가 없다.
if ((d.get("meta") or {}).get("ctaSpec") or "") == "navy":
    print("   ✓ navy 엔드카드 — 사진이 브랜드 자산이라 은행 대조가 없다"); raise SystemExit(0)
cast = (d.get("meta") or {}).get("cast") or "3d"
stamp = os.path.join(D, "scenes", ".cta-src")
if not os.path.exists(stamp):
    print(f"   ❌ scenes/.cta-src 가 없습니다 — CTA 그림을 은행에서 꺼내지 않았습니다. "
          f"./scripts/use-cta.sh {D}")
    raise SystemExit(1)
got = open(stamp, encoding="utf-8").read().strip().split("\t")
if got[0] != cast:
    print(f"   ❌ CTA 화풍이 편과 다릅니다 — 편은 {cast} 인데 꺼낸 그림은 {got[0]} "
          f"({got[1] if len(got) > 1 else '?'}). ./scripts/use-cta.sh {D} 를 다시 도세요")
    raise SystemExit(1)
print(f"   ✓ CTA 화풍 {cast} = 편 화풍 ({got[1] if len(got) > 1 else '?'})")
PYC

step "①-7 CTA 문구가 «오늘 값»인가 (2026-09-02 신설 · ADR-0166)"
# 🔴 왜 생겼나 — 부부싸움 편(폴더 2026-08-29)이 **2026-09-04 예약**으로 큐에 앉아 있었는데,
#    2026-09-01 에 갈아끼운 CTA(ADR-0161)를 못 받고 옛 문구 그대로 나갈 참이었다.
#    `check-storyboard.py` 의 `_dated()` 는 «폴더를 만든 날»의 값을 요구하는데, 문구가
#    사람에게 닿는 날은 «나가는 날»이다. 그 사이에 문구가 바뀌면 옛것이 나가고,
#    **어떤 게이트도 안 터진다** — 계약은 옛 문구를 «맞다»고 읽으니까 (CLAUDE.md §9).
#    사용자가 눈으로 잡았다: 「이거 cta가 낡았어 예전 cta를 가지고 있어」.
#    👉 제작 계약은 두 값(자기 날짜 · 지금)을 받고, **나가는 자리인 여기가 지금 값 하나**를 본다.
# 🔴 상수는 여기에 **적지 않는다** — `check-storyboard.py` 의 `*_HISTORY[0]` 을 읽는다.
#    사본을 두면 갈린다(`check-constants.test.sh` 가 지키는 그 병이다).
python3 - "$DIR" <<'PYC' || FAIL=1
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("_cs", "scripts/check-storyboard.py")
cs = importlib.util.module_from_spec(spec)
spec.loader.exec_module(cs)
D = sys.argv[1]
d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
cta = d.get("cta") or {}
if not cta.get("sec"):
    print("   ✓ CTA 없는 편 — 해당 없음"); raise SystemExit(0)
if cta.get("variant") == "R5":
    print("   ⏭ R5(연재형) — 정체성 문구가 다르다 (ADR-0037)"); raise SystemExit(0)
# 🔴 **약속 문구는 갈래가 둘이다** (2026-09-16 사용자 규칙 · check-storyboard `_has_handoff_line`).
#    마지막 연구 컷이 «따옴표로 건네는 말»을 주면 「속마음부터 할 말까지」, 안 주면 옛 문구다 —
#    약속이 편이 주는 것보다 크면 그게 거짓말이라서다. 이 검사는 그 갈래를 몰라서
#    **대체말 없는 편을 전부 «낡았다»로 반려**했다(1주차 다섯 편 중 둘). 계약과 같은 함수를 쓴다.
# 🔴 **갈래를 걷었다** (2026-09-23 사장님 「속마음에 자막을 다는 으로 통일해」).
#    `PROMISE_BRANCH_SINCE`(09-22) 이후 편은 갈래 없이 한 문구다 — `check-storyboard`
#    S16 이 같은 날 같은 자로 바뀌었다. 여기만 옛 갈래를 들고 있으면 **두 게이트가
#    정반대를 요구해** 어느 쪽에 맞춰도 하나는 빨갛다(실측: 오분만 — S16 통과 · 여기 반려).
# 🔴 **이름으로 잡는다 — 위치 색인은 이력이 자라면 다른 문구를 가리킨다** (2026-09-29 · ADR-0531).
#    `PROMISE_HISTORY[1][1]` 이 「속마음에 자막을 다는」을 뜻한다고 여기와 S16 과 시험이
#    같이 믿고 있었다. 09-29 에 「속마음 동화」를 한 줄 얹자 그 색인이 밀렸다 —
#    실패가 아니라 **조용히 다른 것을 요구**하는 자리다.
_pro_now = cs.PROMISE_HISTORY[0][1]
_edate = cs._episode_date(D) if hasattr(cs, "_episode_date") else None
_ed = _edate or cs.PROMISE_BRANCH_SINCE
if hasattr(cs, "SERIES_RENAME_SINCE") and _ed >= cs.SERIES_RENAME_SINCE:
    _pro_now = cs.PROMISE_HISTORY[0][1]        # 새 이름 시대 — 이력의 첫 줄이 답이다
elif hasattr(cs, "PROMISE_BRANCH_SINCE") and _ed >= cs.PROMISE_BRANCH_SINCE:
    _pro_now = cs.PROMISE_UNIFIED_0923
elif hasattr(cs, "_has_handoff_line") and not cs._has_handoff_line(d.get("cuts")):
    _pro_now = cs.PROMISE_UNIFIED_0923
want = {"promise": _pro_now,
        "follow":  cs.FOLLOW_HISTORY[0][1],
        "soft":    cs.SOFT_HISTORY[0][1]}
bad = {k: cta.get(k, "") for k, v in want.items() if cta.get(k, "") != v}
if bad:
    for k, got in bad.items():
        print(f"   ❌ cta.{k} 가 낡았습니다 — 오늘 값은 {want[k]!r} 인데 {got!r} 입니다")
    print(f"   👉 python3 scripts/edit-texts.py --export {D} 로 시트를 뽑아 고친 뒤")
    print(f"      ./scripts/recompose-reel.sh {D} — CTA 프레임까지 다시 굽습니다")
    raise SystemExit(1)
print("   ✓ CTA 문구 3칸이 오늘 값과 같다 (promise·follow·soft)")
PYC

step "② 자막 자리가 «지금» 음성과 맞나 (fit-to-voice 를 돌렸나)"
# 🔴 mtime 으로는 못 잡는다 — `fit-to-voice.py` 가 storyboard.json 을 쓰므로 항상 대본이 더 새롭다.
#    그래서 **내용을 본다**: voSec 이 실제 mp3 길이 + 숨과 같은가.
python3 - "$DIR" <<'PY' || FAIL=1
import json, os, subprocess, sys
D = sys.argv[1]
d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
if not (d.get("meta") or {}).get("voiced"):
    print("   ✓ 자막만 나가는 편 — 해당 없음"); raise SystemExit(0)
# 🔴 TOL 0.06 → 0.12 (2026-08-21 실측): fit-to-voice 는 voSec 을 **0.01 단위로 반올림**하고
#    숨(GAP)을 줄 끝에 얹는데, ffprobe 실측 음성과의 반올림 오차가 겹치면 «자리 - 음성»이
#    GAP 를 0.01~0.06초 넘는다 — 말안듣 컷0-1 이 0.21(=GAP+0.06)로 하드 실패했다.
#    이건 «fit 을 안 돌렸다»가 아니라 반올림이다. 문턱을 프레임 하나(1/30≈0.033) 위로 둔다.
GAP, TOL = 0.12, 0.12   # 🔴 GAP 은 fit-to-voice.py 와 같은 값 (ADR-0054)
MIN_SLOT = 0.9   # fit-to-voice.py 와 계약 관계 — 한쪽만 고치면 검사가 거짓말한다
# 🔴 fit-to-voice 는 ADR-0054 부터 **줄마다 .gaps.json 의 실측 숨**(0.04~0.40 캡)을 쓴다 —
#    이 검사만 상수 GAP(0.12) 를 들고 있어서, 자연 숨 0.26~0.40 인 줄(거짓말 컷0~3 실측)을
#    «fit 안 돌림»으로 오반려했다(2026-08-25 · fit-to-voice 재실행이 「전부 그대로 ✓」인데
#    ② 는 실패 — 검사가 거짓말했다). 쓰는 쪽과 같은 원장을 읽는다: 줄별 gap = .gaps.json
#    값(없으면 GAP), 상한은 fit-to-voice.GAP_MAX 와 같은 값이다.
# 🔴 0.40 → 0.18 (2026-08-26 · fit-to-voice 와 같은 커밋). 한쪽만 고치면 이 검사가
#    «자막 칸이 음성보다 길다»를 정상으로 읽는다 — 그게 오늘 고친 그 증상이다.
import pathlib as _pl
try:
    _gaps = json.loads((_pl.Path(D) / "voice" / ".gaps.json").read_text())
except Exception:
    _gaps = {}
GAP_MAX = 0.18
def gap_of(n, i):
    g = _gaps.get(f"{n}-{i}", _gaps.get(str(n), None)) if isinstance(_gaps, dict) else None
    try: g = float(g)
    except (TypeError, ValueError): g = GAP
    return min(GAP_MAX, max(0.04, g))
def dur(p):
    return float(subprocess.run(["ffprobe","-v","error","-show_entries","format=duration",
                 "-of","csv=p=0",p], capture_output=True, text=True).stdout.strip() or 0)
bad, tight = [], []
for c in d.get("cuts", []):
    vs = c.get("voSec") or []
    vo = c.get("vo") if isinstance(c.get("vo"), list) else [c.get("vo")]
    if len(vs) != len(vo):
        bad.append(f"컷{c['n']}: voSec {len(vs)}개 ≠ 자막 {len(vo)}줄"); continue
    # 🔴 **소리가 클립 것인 컷은 우리 mp3 와 견주지 않는다** (2026-10-02 · ADR-0534 갈래).
    #    대사 컷(`clipVoice`)은 합성이 **클립 자신의 소리**를 쓴다 — `voice/v-N-M.mp3` 는
    #    화면에 안 나간다. 그걸 자로 대면 **멀쩡한 편을 반려한다.**
    #    🔴 실측(2026-10-02 · EP.26): 대본을 고쳐 음성을 다시 굽자 **같은 대사 줄**의 TTS 가
    #       1.20초 → 1.40초로 흔들려(모델이 매번 조금 다르게 읽는다) 여기서 하드 실패했다.
    #       자막 글자는 한 자도 안 바뀐 줄이다.
    #    🔺 오늘 **같은 뿌리로 세 곳이 틀렸다** — `fit-to-voice`(길이 계산) · ship-check ①-10
    #       (선택자가 `lipsync` 만 봐서 아예 헛돌았다) · 여기. 「우리 TTS = 들리는 소리」라는
    #       전제가 2026-09-24 wan2_7 갈래가 생기면서 깨졌는데 **아무도 안 고쳤다.**
    if c.get("clipVoice"):
        # 🔴 **그 대신 «원장 = 산출물»을 본다** (2026-10-22 신설 · ADR-0738).
        #    위 자(«자리 vs 음성»)는 못 댄다 — 들리는 소리가 그 mp3 가 아니니까. 그런데
        #    **그 mp3 가 무엇이어야 하는지는 정해져 있다**: `gen-say-clips` 가 돌아온 클립의
        #    소리를 줄 수만큼 떠서 그 파일에 넣고, 같은 숨에 그 길이를 `voSec` 에 적는다
        #    (ADR-0662). 둘은 **같은 한 번의 자르기에서 나오므로 밀리초까지 같다** —
        #    워크트리 전수 실측(2026-10-22 · `_tts/` 가 있는 줄 46개)에서 차이가 0.004초
        #    이내였다. 그래서 여기서 갈리면 **누가 그 파일을 덮은 것**이다.
        #    실측으로 그 «누가»가 둘 있었다: `gen-voice.sh`(이제 참조 자리로 간다) ·
        #    `gen-voice-onetake.py`(원테이크 편은 대사 컷이 없어 안 고쳤다 — 여기가 받는다).
        #    🔴 **`_tts/` 가 있을 때만 잰다 = 앞으로만 적용된다.** 그 폴더는 ADR-0662 길이
        #    생기면서 났다. 그 전 wan 갈래(ADR-0534) 편은 `voice/v-*.mp3` 가 우리 TTS 라
        #    `voSec` 과 다른 게 **정상**이고, 실측 재고 6줄이 전부 그쪽이다 —
        #    자를 그 편들에 대면 멀쩡한 편을 반려한다(ADR-0186 머리말의 그 병).
        #    🔺 터지면 크레딧 0으로 되살린다: `gen-say-clips.py <폴더> --cut N --from-raw`.
        for i, w in enumerate(vs):
            p_ = f"{D}/voice/v-{c['n']}-{i}.mp3"
            ref = f"{D}/voice/_tts/v-{c['n']}-{i}.mp3"
            if not (os.path.exists(p_) and os.path.exists(ref)):
                continue
            got = round(dur(p_), 3)
            if abs(got - float(w)) > 0.05:
                bad.append(
                    f"컷{c['n']}-{i}: 소리가 클립 것인 대사 컷인데 voice/v-{c['n']}-{i}.mp3 가 "
                    f"{got:.2f}초다 — 대본 voSec {float(w):.2f}초와 다르다. **TTS 가 클립 "
                    f"소리를 덮었다**(원장과 산출물이 갈렸다 · ADR-0738). 크레딧 0으로 "
                    f"되살리기: python3 scripts/gen-say-clips.py {D} --cut {c['n']} --from-raw")
        continue
    for i, w in enumerate(vs):
        p = f"{D}/voice/v-{c['n']}-{i}.mp3"
        if not os.path.exists(p):
            continue
        # 🔴 **재야 할 것은 «숨이 정확한가»가 아니라 «말하는 동안 자막이 있나»다**
        #    (2026-08-20 정정). 원래는 `voSec == 음성 + 0.15` 를 딱 맞게 요구했는데,
        #    같은 날 `fit-to-voice.py` 에 「클립이 짧으면 숨을 줄여 맞춘다」가 생기면서
        #    정상 산출물이 여기서 반려됐다 — 검사가 **옛 전제**를 들고 있었다.
        #    · 자리 < 음성      → 말이 끝나기 전에 자막이 사라진다. **하드 실패**
        #    · 음성 ≤ 자리 < 음성+숨 → 숨만 줄었다. 말은 다 보인다. **경고**
        #    · 자리 > 음성+숨+여유 → fit-to-voice 를 안 돌린 것이다. **하드 실패**
        spoken = round(dur(p), 2)
        if float(w) + TOL < spoken:
            bad.append(f"컷{c['n']}-{i}: 자리 {w}초 < 음성 {spoken}초 — "
                       f"말이 끝나기 전에 자막이 사라진다")
        elif float(w) > spoken + gap_of(c['n'], i) + TOL and float(w) > MIN_SLOT + TOL:
            # 🔴 MIN_SLOT 예외 (2026-08-21 실측): fit-to-voice 는 «아주 짧은 말도 0.9초는
            #    화면에 남긴다»(읽을 시간 · fit-to-voice.py MIN_SLOT). 그래서 0.4~0.5초짜리
            #    줄은 자리가 항상 음성+숨보다 길다 — 거짓말 컷1-0·컷7-0 이 그것이었다.
            #    이건 fit 을 «안 돌린» 게 아니라 fit 이 «그렇게 만든» 것이다.
            bad.append(f"컷{c['n']}-{i}: 자리 {w}초가 음성 {spoken}초보다 길다 — "
                       f"fit-to-voice.py 를 안 돌린 것 같다")
        elif float(w) + TOL < spoken + GAP:
            tight.append(f"컷{c['n']}-{i}: 숨이 {round(float(w) - spoken, 2)}초로 줄었다 "
                         f"(클립이 짧아 자리를 조인 편)")
    # 🔴 **무대사 컷은 이 대조를 안 받는다** (2026-09-05 · ADR-0331). 이 검사는
    #    «컷 길이 = 줄 자리의 합»을 전제하는데, ADR-0331 이 그 전제를 **일부러** 깼다:
    #    자막이 없는 장면 컷(ADR-0314 §A-4 무대사 오프닝)은 음성이 길이를 정할 수 없어
    #    **대본이 정한다.** 그러니 합은 0 이고 `sec` 은 1.0 이며, 그게 정상이다.
    #    안 빼면 이 게이트가 「fit-to-voice 를 안 돌렸다」고 **틀린 진단**을 내고,
    #    시키는 대로 다시 돌려도 값이 안 바뀌어 사람이 게이트를 안 믿게 된다.
    #    🔴 «자막이 있는데 합이 0» 인 자리는 그대로 잡힌다 — 면제는 `vo` 가 빈 컷뿐이다.
    _silent = not (c.get("vo") or []) and not c.get("rcard") and c.get("kind") != "cta"
    if not _silent and abs(sum(vs) - float(c.get("sec") or 0)) > TOL:
        bad.append(f"컷{c['n']}: sec {c.get('sec')} ≠ voSec 합 {round(sum(vs),2)}")
if bad:
    print("   ❌ 음성을 다시 굽고 fit-to-voice.py 를 안 돌린 것 같다:")
    for b in bad[:6]: print("      -", b)
    print("      → python3 scripts/fit-to-voice.py " + D + " 뒤 프레임 재렌더·재합성")
    raise SystemExit(1)
for t in tight:
    print("   🔺", t)
print("   ✓ 자막 자리와 음성 길이가 일치한다")
PY

step "①-5 서체가 한 편 안에서 갈리지 않았나 (2026-08-27 신설 · ADR-0089)"
# 🔴 렌더가 컷마다 헤드리스 크롬을 새로 띄우는데 `document.fonts.ready` 를 안 기다린다.
#    폰트를 원격에서 `display=swap` 으로 받으면 늦은 프레임만 **대체 서체로 굳는다.**
#    위험한물건 편 실측: 자막 21장 중 6장이 시스템 고딕이었고 픽셀 게이트는 통과했다.
python3 "$ROOT/scripts/check-fonts.py" "$DIR" || FAIL=1

step "①-6 컷이 «정지한 구간»에 앉아 있지 않나 (2026-08-27 신설)"
# 🔴 Kling 은 5초 안에 움직임을 자기 마음대로 배치한다 — 클립마다 죽은 구간이 생기고
#    `clipFrom` 은 사람이 고르는 숫자였다. 사용자가 같은 편에서 **두 번** 잡아냈다.
#    `gate-clips.sh` 는 클립을 굽기 전에 도니 볼 수가 없고, 그 뒤로는 아무도 안 잰다.
python3 "$ROOT/scripts/check-clip-motion.py" "$DIR" || FAIL=1

step "①-8 완성본에서 «화면이 되풀이되나» (2026-09-08 신설 · K97)"
# 🔴 사용자가 「같은 영상이 반복 재생되잖아」를 **두 번** 짚어서 생긴 자리다. 파 보니 «반복»
#    뒤에 원인이 셋이었고(줄 경계 되감기 · 흉상 배경 고정 · 클립 안 되돌아옴) **셋 다 모든
#    게이트를 통과했다** — 재는 자가 없었다. 첫째 원인은 ADR-0129 가 이미 한 번 고친 병이고
#    그때 지적도 같은 말이었다(두 번째 재발 = 기계가 없다는 뜻이다).
# 🔴 `check-clip-motion`(①-6)과 **다른 질문**이다: 저기는 «멈췄나», 여기는 «되풀이되나».
#    되돌아감·두 번 하기는 «움직임»이라 저 게이트를 통과한다.
python3 "$ROOT/scripts/check-repeat.py" "$DIR" || FAIL=1

step "①-10 대사 컷의 입이 우리 소리에 맞나 (2026-09-21 신설)"
# 🔴 사장님 판정: 「내가 생각하는 우리 영상 최고 문제점이 **입모양이 안맞는거야**」.
#    원인은 모델이 아니라 배선이었다 — `gen-clips.sh` 가 `--sound off` 로 구워서
#    **입을 움직이게 하는 소리가 아예 없었고**, 우리 TTS 는 합성에서 그 위에 얹힐 뿐이었다.
#    이제 대사 컷(`lipsync: true` + `voWho`)은 `--sound on` 으로 굽고, 입은 Kling 자신의
#    소리에 맞아 나온다(실측: 무음 구간에 입이 완전히 닫혔다).
# 🔴 이 게이트가 보는 것은 «맞췄나»가 아니라 **«얼마나 어긋났나»**다. 2026-09-21 에
#    사장님이 «늘려 맞춘 판»과 «손 안 댄 판»을 나란히 보고 **손 안 댄 쪽**을 골랐다 —
#    어긋남 0.20초는 눈에 안 띄는데 쉼을 4.3배 늘린 자리는 걸렸다. 그래서 기본은
#    늘리지 않는 것이고, 재서 판정선을 넘을 때만 사람이 본다.
# 🔴 영수증이 없으면 **소리 없이 구운 것**이다 — 그 편은 이 개선을 아예 안 받았다.
# 🔴 **선택자가 낡아서 이 게이트는 한 번도 안 돌았다** (2026-10-02 실측).
#    `lipsync: true` 는 Kling 갈래의 칸인데, 2026-09-24 부터 대사 컷은 **wan2_7**
#    (`clipVoice` · 우리 소리를 먼저 주고 굽는다 · ADR-0534)로 갈라졌다. 그 컷들은
#    `lipsync` 칸을 안 쓴다 — 그래서 EP.25·26·27 에서 「대사 컷이 없다 — 볼 것 없음」만
#    찍혔다. **대사 컷이 셋 다 있었다.** 실패가 아니라 **헛돌았다**(CLAUDE.md §9).
#    👉 두 갈래를 다 센다. `clipVoice` 컷은 영수증을 요구하지 않는다 — 소리가 클립
#       자신의 것이라 «맞출 것»이 구조적으로 없고, `lipsync-align` 이 그렇게 찍는다.
_LS_CUTS=$(python3 -c "
import json,sys
d=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
print(' '.join(str(c['n']) for c in d['cuts']
               if c.get('voWho') and (c.get('lipsync') or c.get('clipVoice'))))" "$DIR" 2>/dev/null || echo "")
if [ -z "$_LS_CUTS" ]; then
  echo "   · 대사 컷이 없다 — 볼 것 없음"
else
  python3 "$ROOT/scripts/lipsync-align.py" "$DIR" --dry-run || FAIL=1
  for _n in $_LS_CUTS; do
    _CV=$(python3 -c "
import json,sys
d=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
print('1' if any(str(c.get('n'))==sys.argv[2] and c.get('clipVoice') for c in d['cuts']) else '')" "$DIR" "$_n" 2>/dev/null || echo "")
    if [ -z "$_CV" ] && [ ! -f "$DIR/clips/.lipsync-$_n.json" ]; then
      echo "   ❌ 컷$_n — 립싱크 영수증이 없다. 소리 없이 구웠거나 재지 않았다:" >&2
      echo "      HF_SOUND=on ./scripts/gen-clips.sh $DIR --cut $_n  →  python3 scripts/lipsync-align.py $DIR --cut $_n" >&2
      FAIL=1
    fi
  done
fi

step "②-2 자막과 음성이 «같은 문장»인가 (2026-08-19 신설)"
# 🔴 ② 는 **길이**만 본다. 자막을 고치고 음성을 안 다시 구우면 길이는 우연히 맞을 수 있고,
#    그때 **다른 말이 나가는 영상**이 만들어진다. 2026-08-19 에 실제로 났다 —
#    자막 한 줄을 지우자 뒷줄이 당겨지면서 옛 문장 음성이 새 자막 자리에 앉았다.
#    `gen-voice.sh` 가 `voice/.lines.json` 에 «어떤 문장으로 구웠는지»를 남기므로 그걸 대조한다.
#    🔴 대장에 없는 줄은 «무엇이 구워졌는지 모른다»는 뜻이라 통과시키지 않는다
#    (`--say` 로 구워 넣으면 대장이 안 써진다 — 그 우회로가 이 검사의 존재 이유다).
python3 - "$DIR" <<'TEXTMATCH' || FAIL=1
import json, os, sys
D = sys.argv[1]
d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
if not (d.get("meta") or {}).get("voiced"):
    print("   ✓ 자막만 나가는 편 — 해당 없음"); raise SystemExit(0)
led_p = f"{D}/voice/.lines.json"
if not os.path.exists(led_p):
    print("   ❌ voice/.lines.json 이 없다 — 무슨 문장이 구워졌는지 알 수 없다")
    print("      → ./scripts/gen-voice.sh " + D + " 로 다시 구우면 대장이 생긴다")
    raise SystemExit(1)
led = json.load(open(led_p, encoding="utf-8"))
# 🔴 **굽는 쪽과 «같은 함수»로 굽는 글을 만든다** (2026-09-03 · ADR-0247).
#    아래 비교는 예전에 `say` 하나만 알고 손으로 흉내 냈다. 그 사이 변환이 둘 더 붙었고
#    (`//` 떼기 ADR-0246 · 낭독 교정 ADR-0247) 이 자리가 그걸 몰라 **설계대로 만든 것을
#    「자막과 음성이 다른 문장」으로 반려**했다 — 아래 주석이 경고해 둔 그 병
#    (「한쪽만 아는 필드가 제일 위험하다」)이 그대로 재발했다. 흉내 내지 말고 부른다.
import importlib.util as _ilu
_gvo = None
try:
    _sp = _ilu.spec_from_file_location(
        "_gvo", os.path.join(os.environ.get("LT_ROOT", "."), "scripts", "gen-voice-onetake.py"))
    _gvo = _ilu.module_from_spec(_sp); _sp.loader.exec_module(_gvo)
except Exception as _e:
    # 조용히 옛 방식으로 안 떨어진다 — 큰 소리로 말한다 (CLAUDE.md §9)
    print(f"   🔺 gen-voice-onetake.py 를 못 읽었다({_e}) — 변환을 모른 채 견준다")
bad, tight = [], []
for c in d.get("cuts", []):
    vo = c.get("vo") if isinstance(c.get("vo"), list) else [c.get("vo")]
    for i, t in enumerate(vo):
        key = f"{c['n']}-{i}"
        if not os.path.exists(f"{D}/voice/v-{key}.mp3"):
            bad.append(f"{key}: 음성 파일 없음 — {t!r}"); continue
        sig = led.get(key)
        if sig is None:
            bad.append(f"{key}: 대장에 없다(출처 불명) — {t!r}"); continue
        # 대장 형식: 톤|보이스|속도|짧은문장보정|문장
        # 🔴 **뒤에서 자른다.** 앞에서 n칸을 세면 서명에 칸이 하나 늘 때 조용히 깨진다
        #    (2026-08-19 에 지시문 해시를 넣자마자 열 줄 전부 «다른 문장»으로 잘못 걸렸다).
        #    자막은 언제나 마지막 칸이라는 것만 계약이다 — gen-voice.sh 의 SIG 주석과 짝이다.
        baked = sig.rsplit("|", 1)[-1]
        # 🔴 **`cuts[].say` 가 있으면 그 줄과 견준다** (2026-09-02 · ADR-0187).
        #    이 검사가 지키려는 것은 «자막과 음성이 **같은 문장**인가»이지 «같은 글자»가
        #    아니다. `say` 는 「자막은 10시 23분, 소리는 열 시 이십삼 분」을 **적어 둔 칸**이라
        #    두 줄이 다른 게 설계다. 그런데 여기가 그걸 몰라서 「음성을 다시 구우세요」라고
        #    했다 — 설계대로 만든 것을 «고장»으로 보고 API 호출을 시키는 자리다.
        #    (S71·gen-voice-onetake 는 이미 `say` 를 아는데 여기만 몰랐다. 한쪽만 아는
        #     필드가 제일 위험하다 — CLAUDE.md §9.)
        want = _gvo.spoken_line(c, i, t) if _gvo else str(t)
        if baked.strip() != want.strip():
            _how = "" if want == str(t) else f" (say: {want!r})"
            bad.append(f"{key}: 자막 {t!r} 인데 구운 건 {baked!r}{_how}")
if bad:
    print("   ❌ 자막과 음성이 다른 문장이다:")
    for b in bad[:8]:
        print("      -", b)
    print("      → ./scripts/gen-voice.sh " + D + " (바뀐 줄만 다시 굽는다)")
    print("      → 그 뒤 fit-to-voice.py · 프레임 재렌더 · 재합성")
    raise SystemExit(1)
print(f"   ✓ 자막 {sum(len(c.get('vo') or []) for c in d['cuts'])}줄이 구운 문장과 일치한다")
TEXTMATCH

step "②-3 음성 «내용»이 자막과 1:1 인가 (2026-08-20 신설 · ADR-0039)"
# 🔴 ②-2 는 **원장(무엇을 구우라고 했나)**을 본다. 원테이크 편은 분할 경계가 밀리면
#    원장은 맞는데 **파일 안의 말**이 옆줄 것이 된다 — 마트드러눕기가 컷2부터 한 문장씩
#    밀린 채 나갔고 길이 휴리스틱은 못 잡았다. 그래서 파일을 STT 로 되받아 대조한다.
#    줄단위로 구운 옛 편은 파일=문장이 구조로 보장되므로 건너뛴다(STT 호출 절약).
if grep -q '"ONETAKE|' "$DIR/voice/.lines.json" 2>/dev/null; then
  # 🔴 파이프로 sed 에 바로 물리면 실패 코드가 sed 것으로 덮인다 — ⑥ 과 같은 캡처 패턴
  if OUT="$(python3 scripts/check-voice-align.py "$DIR" 2>&1)"; then
    printf '%s\n' "$OUT" | sed 's/^/   /'
  else printf '%s\n' "$OUT" | sed 's/^/   /'; FAIL=1; fi
else
  echo "   ✓ 줄단위 편 — 해당 없음 (파일=문장이 구조로 보장된다)"
fi

step "③ 산출물이 대본보다 새로운가 (파생이 낡지 않았나)"
newer() { [ -e "$1" ] && [ "$1" -nt "$2" ]; }
LATEST_FRAME="$(ls -t "$DIR"/frames/*.png 2>/dev/null | head -1)"
if [ -z "$LATEST_FRAME" ]; then bad "frames/ 가 없다 — render-reel-frames.sh"
else
  # 🔴 **시각이 아니라 내용을 견준다** (2026-09-02 · K85). 전에는 mtime(`-nt`)만 봤는데
  #    `git cherry-pick`·`checkout`·`merge` 가 추적 파일을 다시 쓰면서 mtime 을 지금으로
  #    만든다 — 내용이 한 글자도 안 바뀐 편을 옮겨 심기만 해도 「낡았다」가 됐다.
  #    ship-check 가 머지를 막는 하드 게이트가 된 뒤(ADR-0177) 매번 재발하는 자리다.
  #    렌더가 `.manifest.json` 에 대본 해시를 `_sb` 로 적어 둔다(render-reel-frames.sh).
  #    🔴 `_sb` 가 없는 편(신설 전 재고)은 **옛 mtime 판정으로 떨어진다** — 소급해서
  #    빨개지지 않게. 다시 렌더하면 그때부터 해시 판정으로 올라선다.
  SBH_NOW="$(python3 -c "
import hashlib,sys;print(hashlib.sha256(open(sys.argv[1],'rb').read()).hexdigest())" "$SB" 2>/dev/null)"
  SBH_MF="$(python3 -c "
import json,sys
try: print((json.load(open(sys.argv[1],encoding='utf-8')) or {}).get('_sb') or '')
except Exception: print('')" "$DIR/frames/.manifest.json" 2>/dev/null)"
  if [ -n "$SBH_MF" ]; then
    if [ "$SBH_MF" = "$SBH_NOW" ]; then ok "프레임 최신 (대본 해시 일치)"
    else bad "프레임이 대본과 다르다 — ./scripts/render-reel-frames.sh $DIR"; fi
  elif ! newer "$LATEST_FRAME" "$SB" && ! newer "$DIR/frames/.manifest.json" "$SB"; then
    bad "프레임이 대본보다 낡았다 — ./scripts/render-reel-frames.sh $DIR"
  else ok "프레임 최신 (mtime — 이 편엔 대본 해시가 아직 없다)"; fi
fi
if [ ! -f "$DIR/reel.mp4" ]; then bad "reel.mp4 가 없다"
elif [ -n "$LATEST_FRAME" ] && ! newer "$DIR/reel.mp4" "$LATEST_FRAME"; then
  bad "reel.mp4 가 프레임보다 낡았다 — ./scripts/compose-reel-v2.sh $DIR && ./scripts/prepend-cover.sh $DIR"
else ok "reel.mp4 최신"; fi

step "③-8 파생이 **그림보다** 낡았나 (2026-09-05 신설 · ADR-0297)"
# 🔴 위 ③ 의 파생 사슬은 «대본 → 프레임 → mp4» 다. **그림이 그 사슬에 없다** —
#    그림만 갈면 대본 해시가 그대로라 ③ 은 초록을 켠다. 실측(내거만지지마):
#    컷0 을 20:30 에 고쳤는데 클립은 18:07, 커버는 19:36 이었고 **완성본과 인스타
#    커버에 옛 얼굴이 들어갔다.** 층2 표에는 «고쳤다»고 적혀 있었다.
#    사용자가 **세 번** 지적할 때까지 아무 게이트도 안 걸렸다.
# 🔴 판정은 `check-derived-fresh.py` 가 한다 — 짝 시험이 붙게 떼어냈다.
if OUT="$(python3 scripts/check-derived-fresh.py "$DIR" 2>&1)"; then
  ok "$(printf '%s' "$OUT" | tail -1)"
else
  _rc=$?
  if [ "$_rc" = "2" ]; then note "$(printf '%s' "$OUT" | tail -1)"
  else printf '%s\n' "$OUT" | sed 's/^/   /'; bad "파생이 그림보다 낡았다"; fi
fi

step "③-1 클립 길이 ↔ 계획 (ADR-0132)"
# 🔴 **굽은 게 계획과 같은지** — plan-clips.py 가 정한 초와 실물 mp4 를 대조한다.
#    계획 신설일 이전 편은 이 검사 대상이 아니다 — **S38 과 같은 날짜 판정**으로
#    면제한다(2026-08-29 · Important 3-a). 예전엔 날짜를 안 보고 «계획 파일이
#    있나 없나»만 봤다 — 그래서 계획 신설일 **이후** 편이 plan-clips.py 를 안 돌리고
#    (버그로든 실수로든) 넘어오면 「계획 신설일 이전이라 건너뜁니다」라는 **거짓
#    사유**를 찍고 조용히 통과했다. 마지막 관문이 아무것도 안 재고 성공을 보고한 것.
python3 - "$DIR" <<'CLIPLEN' || FAIL=1
import json, os, subprocess, sys
import importlib.util as _il

sys.path.insert(0, "scripts")
from _clip_path import clip_path
_sp = _il.spec_from_file_location("_cs", os.path.join("scripts", "check-storyboard.py"))
_cs = _il.module_from_spec(_sp); _sp.loader.exec_module(_cs)

d = sys.argv[1]
plan_path = os.path.join(d, "clips", ".clip-plan.json")
exempt = (_cs._episode_date(d) or _cs.PLAN_CUTOFF) < _cs.PLAN_CUTOFF
if not os.path.exists(plan_path):
    if exempt:
        print(f"   ⏭ 클립 계획이 없는 편입니다 (계획 신설일 {_cs.PLAN_CUTOFF} 이전)")
        sys.exit(0)
    print(f"   ❌ 계획이 없다 — 이 편은 계획 신설일({_cs.PLAN_CUTOFF}) 이후다. "
          f"`python3 scripts/plan-clips.py {d}` 를 먼저 돌리세요 (ADR-0132: 계획 없이 굽지 않는다)")
    sys.exit(1)

plan = json.load(open(plan_path, encoding="utf-8"))
# 🔴 **0건 통과 금지** (CLAUDE.md §9 · plan-clips.py:279-286 와 같은 병). 계획이
#    파싱은 되는데 cuts 가 비어 있으면 아래 for 가 그냥 안 돌고 bad=[] 인 채
#    「✓ 컷 0개 — 일치」를 찍는다 — «틀렸다»가 아니라 **잰 게 없다**인데 통과로
#    보인다. 이 게이트가 plan-clips.py 의 보장(0건이면 안 쓴다)에 기대면 안
#    된다 — ship-check 는 **마지막 독립 관문**이라 쓰는 쪽 약속이 깨져도 혼자
#    잡아야 한다(gen-clips.sh:56 이 같은 이유로 같은 것을 본다).
if not plan.get("cuts"):
    print("   ❌ 계획에 장면 컷이 하나도 없다 — plan-clips.py 를 다시 돌리세요")
    sys.exit(1)
bad, notes = [], []
for c in plan["cuts"]:
    p = clip_path(d, c["n"])
    if not p:
        bad.append(f"컷{c['n']}: 클립이 없다 — clips/cut{c['n']}.mp4|.raw.mp4 (재고편: v-{c['n']}.mp4)")
        continue
    got = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries",
                                "format=duration", "-of", "csv=p=0", p],
                               capture_output=True, text=True).stdout.strip() or 0)
    # 🔴 Important 3-b (2026-08-29): **더 길다**는 무해하다 — 합성이 꼬리를 잘라 쓴다.
    #    옛 abs() 검사는 낡은 5.04초 재고 클립이 새로 계산된 3초 계획과 «불일치»라며
    #    하드 반려했다(길다고 반려 → 다시 구우라는 요구인데, 다시 구워도 credit 만 태우고
    #    똑같이 «길다»가 나온다 — 고칠 수 없는 반려였다). 진짜 실패는 «필요초를 못
    #    채운다» 하나뿐이라 그것만 하드 실패로 남긴다.
    if got + 0.05 < c["need"]:
        bad.append(f"컷{c['n']}: 클립 {got:.2f}초 < 필요 {c['need']}초 — 끝이 잘린다")
    elif abs(got - c["dur"]) > 0.2:
        tag = ("더 길다(무해 — 합성이 꼬리를 잘라 쓴다)" if got > c["dur"]
               else "더 짧다(그래도 필요초는 채운다)")
        notes.append(f"컷{c['n']}: 계획 {c['dur']}초인데 실물 {got:.2f}초 — {tag}")
if bad:
    for b in bad:
        print(f"   ❌ {b}")
    sys.exit(1)
for n in notes:
    print(f"   🔺 {n}")
print(f"   ✓ 컷 {len(plan['cuts'])}개 — 실물이 필요초를 채운다")
CLIPLEN

step "③-2 실물 길이·정지 (ADR-0032)"
# 🔴 **대본 합계로 재면 안 된다.** 계약이 보던 Σcuts[].sec 가 실물보다 10초 짧았고
#    (깜깜한방 19.0 vs 29.0) 넉 달 동안 아무도 몰랐다. 여기서는 다 만든 mp4 를 다시 잰다.
python3 - "$DIR" <<'BUDGET' || FAIL=1
import json, re, subprocess, sys

D = sys.argv[1]
d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
meta, cta = d.get("meta") or {}, d.get("cta") or {}
fmt = meta.get("format") or "F1"
# 🔴 **상한을 여기 적지 않는다 — 계약에서 읽는다** (2026-08-19).
#    여기에 사본을 두자마자 어긋났다: ADR-0032 가 F1 을 20 → 32 로 올렸는데 계약만 따라가고
#    이 파일은 20 에 남아, **계약은 통과(30.32/32.0)하는 편을 실물 검사가 반려**했다.
#    같은 병을 오늘만 네 번째 본다. 맞추지 말고 하나를 없앤다(canon: 같은 수치를 두 곳에서).
import os
import importlib.util as _il
_sp = _il.spec_from_file_location("_cs", os.path.join("scripts", "check-storyboard.py"))
_cs = _il.module_from_spec(_sp); _sp.loader.exec_module(_cs)
TOTAL_MAX = _cs.TOTAL_MAX
# 🔴 꼬리 정지도 계약에서 읽는다 — 같은 값이 `TAIL_STILL_MAX`(계약) / `TAIL_MAX`(여기)로
#    **이름만 다르게** 두 곳에 있었다. 이름이 다르면 검사도 못 짝짓는다.
TAIL_MAX, IN_CUT_RATIO = _cs.TAIL_STILL_MAX, 0.15
# 🔴 임계는 **실측으로 골랐다** (2026-08-18). freezedetect 의 n 은 감도가 아니라 «허용 오차»라
#    크게 잡을수록 정지로 센다. n=0.003 은 Kling 클립의 저모션까지 정지로 셌다
#    (클립 하나가 5.04초 중 1.83초). n=0.001 에서 클립 6개가 전부 0.00초로 읽힌다.
# 🔴 «컷 안 정지 0» 은 이 소재로 불가능하다 — 클립 자체가 컷 합의 ~10% 를 저모션으로 채운다.
#    그래서 상한은 0 이 아니라 15% 다. 병(tpad)은 21%(옛 F3)였고 바닥은 9.8%(새 규격)다.
N, DMIN = 0.001, 0.4
warn = []
mp4 = f"{D}/reel.mp4"

tot = float(subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
      "-of", "csv=p=0", mp4], capture_output=True, text=True).stdout.strip() or 0)
out = subprocess.run(["ffmpeg", "-hide_banner", "-nostdin", "-i", mp4,
      "-vf", f"freezedetect=n={N}:d={DMIN}", "-map", "0:v", "-f", "null", "-"],
      capture_output=True, text=True).stderr

# 🔴 **끝에서 안 끝난 정지 구간을 반드시 더한다.** freezedetect 는 스트림 끝에서 종료되지
#    않은 구간의 freeze_duration 을 안 찍는데 그게 하필 **CTA 전체**다. 이 처리를 빼면
#    게이트가 CTA 를 통째로 못 본다 — 실제로 첫 계산이 4편 모두 5초씩 과소 집계였다.
spans, st = [], None
for m in re.finditer(r"freeze_(start|duration): ([0-9.]+)", out):
    kind, val = m.group(1), float(m.group(2))
    if kind == "start":
        st = val
    else:
        spans.append((st, val)); st = None
if st is not None:
    spans.append((st, max(0.0, tot - st)))

land = 2.5 if str(meta.get("landing") or "resolved") == "open" else 0.0
tail_len = land + float(cta.get("sec") or 0)
tail_from = tot - tail_len
cuts_len = sum(float(c.get("sec") or 0) for c in d.get("cuts", [])) or max(0.1, tail_from)

# 🔴 **연구 구간은 «정지»가 아니라 «카드»다** (2026-08-23 · ADR-0046).
#    `rcard` 컷은 카드가 화면을 채우므로(ADR-0043 §2) 클립이 없고 당연히 정지다 —
#    꼬리(착지·CTA)를 빼는 것과 같은 논리로 뺀다. 이 예산(ADR-0032)은 연구 구간이
#    F3 에만 있던 때 만들어져서, 드라마에 연구 카드가 들어오자 34% 로 튀어 막았다.
#    (같은 구멍이 S4 · R11-5 에서도 났다 — 편 단위 규칙이 새 구간을 모른다)
_acc, _card = 0.0, []
for _c in d.get("cuts", []):
    _sec = float(_c.get("sec") or 0)
    if _c.get("rcard"):
        _card.append((_acc, _acc + _sec))
    _acc += _sec
def _in_card(a):
    return any(x - 0.05 <= a <= y + 0.05 for x, y in _card)

# 🔴 연구 구간 정지는 **양쪽에서 다 뺀다.** in_cut 에서만 빼면 `tail = still - in_cut` 이라
#    그만큼 꼬리로 옮겨가서 이번엔 «꼬리 정지 초과»가 난다 (첫 수정에서 실제로 그랬다).
card_still = round(sum(v for a, v in spans if _in_card(a)), 2)
still = round(sum(v for _, v in spans), 2)
in_cut = round(sum(v for a, v in spans if a < tail_from - 0.05 and not _in_card(a)), 2)
tail = round(still - in_cut - card_still, 2)
ratio = in_cut / cuts_len

# ── 🔴 S63. 훅 3초 — 첫 3초에 «시각 변화»가 있어야 한다 (2026-08-24 신설) ──────
# 근거 (EXTERNAL-FACTS 2026-08-23):
#   · 3초 리텐션이 2026 알고리즘 **1순위 신호**다. 첫 3초에서 25% 넘게 빠지면
#     («Hook Drop Delta») 도달이 눌린다.
#   · 페이싱 목표는 «1.5~2초마다 시각 변화» — 컷만이 아니라 줌·카메라·텍스트 교체를 다 센다.
# 실측 대조 (2026-08-23 · 표본 3편):
#     @benchmark_bs ①  훅 전환 2회 (0.0s부터)   좋아요 N
#     @benchmark_bs ②  훅 전환 3회 (0.0s부터)   좋아요   N
#     @benchmark_i 훅 전환 1회 (2.75s)      좋아요 N
#     우리      훅 전환 **0회**          — 커버 + 미세 동작이 3초를 정지로 만들었다
# 🔴 우리 계약에는 **3초를 재는 규칙이 아예 없었다.** S4(컷 수)·TOTAL_MAX(길이)는 있는데
#    제일 중요한 자리가 비어 있었다. 그래서 넣는다.
#
# 🔴 **경고(🔺)로 시작한다.** 문턱 «1회 이상»은 표본 3편에서 나온 값이라 하드로 걸 근거가
#    아직 없다 — 로드맵 P0(표본 12편)이 분포를 주면 그때 하드로 올린다.
#    ⚠️ 이 값은 «변화»라 0.0초엔 비교 대상이 없다. 화면이 처음부터 있는 것과 별개로,
#       **3초 동안 아무것도 안 바뀌면** 0회가 된다.
HOOK_SEC, HOOK_SOFT, HOOK_MIN = 3.0, 0.08, 1
_hk = subprocess.run(["ffmpeg", "-i", mp4, "-t", str(HOOK_SEC), "-filter:v",
                      "select='gte(scene,0)',metadata=print:file=-", "-f", "null", "-"],
                     capture_output=True, text=True).stdout
_ht, _hn, _hat = None, 0, []
_last = -1.0
for _l in _hk.split("\n"):
    if _l.startswith("frame:") and "pts_time:" in _l:
        try:
            _ht = float(_l.split("pts_time:")[1].split()[0])
        except (IndexError, ValueError):
            _ht = None
    elif "lavfi.scene_score=" in _l and _ht is not None:
        try:
            _v = float(_l.split("=")[1])
        except ValueError:
            continue
        if _v >= HOOK_SOFT and _ht - _last >= 0.25:
            _hn += 1; _hat.append(round(_ht, 2)); _last = _ht

bad = []
if _hn < HOOK_MIN:
    print(f"   🔺 S63 훅 {HOOK_SEC:.0f}초에 시각 변화가 **{_hn}회** — 표본은 1~3회다. "
          f"3초 리텐션이 1순위 신호이고 25% 넘게 빠지면 도달이 눌린다(EXTERNAL-FACTS). "
          f"커버를 줄이거나 첫 컷의 동작을 크게 잡아라")
else:
    print(f"   ✓ S63 훅 {HOOK_SEC:.0f}초 시각 변화 {_hn}회 "
          f"({', '.join('%.1fs' % t for t in _hat)})")

cap = TOTAL_MAX.get(fmt)
if cap and tot > cap + 0.05:
    bad.append(f"총 길이 {tot:.2f}초 > {fmt} 상한 {cap}초")
if tail > TAIL_MAX + 0.05:
    bad.append(f"꼬리 정지 {tail:.2f}초 > {TAIL_MAX}초 (착지 {land} + CTA {cta.get('sec')})")
# 🔴 **컷 안 정지는 «경고»로 내린다** (2026-08-24 · 사용자 확정). 반려는 «꼬리 정지»만 한다.
#    둘은 다른 병이다:
#      · 꼬리 정지 = 마지막 프레임을 고정해 시간을 때우는 것 — ADR-0032 가 잡으려던 진짜 병
#        (실측 48~67%). 이건 그대로 **반려**다.
#      · 컷 안 정지 = **연출로서의 고정 카메라**. 우리가 클립 프롬프트에
#        「Camera is LOCKED — no pan, no zoom, no dolly」라고 **일부러 시킨 결과**다.
#    🔴 벤치마크가 정반대를 말한다(data/trends/2026-08-24-reel-cohort.md):
#      표본 최고 성과 편 `DcHvuIVTDtu`(♡N)는 **83초에 하드컷 1개 · 컷밀도 0.012/초**로
#      우리(0.29/초)보다 24배 정적이다. 코호트 컷밀도 중앙값도 0.031/초다.
#    ADR-0048 이 `S4`(장면 5~8개)를 고친 것과 **같은 자리**다 — 실패에서 역산한 규칙이
#    성공 표본과 어긋난다. 다만 «정말 죽은 화면»은 사람이 봐야 하므로 경고는 남긴다.
if ratio > IN_CUT_RATIO + 0.001:
    where = ", ".join(f"{a:.1f}s({v:.1f}초)" for a, v in spans
                      if a < tail_from - 0.05 and not _in_card(a))[:160]
    warn.append(f"컷 안 정지 {in_cut:.2f}초 = 컷 합의 {ratio:.0%} (참고선 {IN_CUT_RATIO:.0%}) — "
                f"고정 카메라는 우리가 시킨 것이고 표본 최고 성과 편은 이보다 24배 정적이다. "
                f"👤 그래도 **죽은 화면인지는 눈으로** 본다 — {where}")

for w in warn:
    print("   🔺", w)
if bad:
    print("   ❌ 길이·정지 예산 초과:")
    for b in bad:
        print("      -", b)
    print("      → 자막을 줄이거나(폭 13) 컷을 쪼개세요. 슬로모·정지 보정은 폐지됐습니다(ADR-0032)")
    raise SystemExit(1)
print(f"   ✓ 총 {tot:.2f}/{cap}초 · 정지 {still:.2f}초 "
      f"(꼬리 {tail:.2f}/{TAIL_MAX} · 컷 안 {in_cut:.2f} = {ratio:.0%}/{IN_CUT_RATIO:.0%})")
BUDGET

step "③-3 한 프레임 «번쩍임» — 오버레이가 겹쳤나 (2026-08-26 신설)"
# 🔴 왜 생겼나: 사용자가 완성본에서 「2개 자막이 섞여 있고 빛의 강도도 다르다 ·
#    많은 부분에서 이런 현상이 발생 중」을 잡아냈다. 원인은 `compose-reel.sh` 의
#    `enable='between(t,a,b)'` 였다 — ffmpeg 의 `between` 은 **양끝을 다 포함**하는데
#    자막 칸이 맞닿아 있어(`voSec` 합 == `sec`) 경계 프레임에서 **두 자막 PNG 가 같이**
#    얹혔다. 자막 PNG 는 화면 전체 스크림을 품고 있어 겹치면 스크림이 두 번 먹는다.
# 🔴 **이걸 보는 기계가 하나도 없었다.** `check-render.py` 는 프레임 **PNG** 를 보고,
#    ③-2 는 길이와 **정지**를 본다 — 「한 프레임만 어둡다」는 둘 다 안 보이는 자리다.
#    화면은 멀쩡히 나오고 게이트는 전부 통과했다. CLAUDE.md §9 의 그 병이다.
# 🔴 판정: **앞뒤 두 프레임보다 «둘 다» 어두운** 프레임만 잡는다. 평균과 비교하면
#    크로스페이드(단조 감소)와 컷 전환(계단)이 전부 걸린다 — 실측으로 확인하고 버린 방법이다.
#    단조 수열은 «양쪽보다 낮은» 점이 생길 수 없으므로 이 판정은 그것들을 원천 배제한다.
# 🔴 **전수여야 한다 — 자막 경계만 골라 재면 못 잡는다** (2026-08-26 옆 세션 실측).
#    `voSec` 으로 경계 시각을 구해 ±0.05초를 뜨는 방식을 먼저 시도했는데 **10곳 전부 0**
#    이 나왔다. 0.05초는 30fps 에서 1.5프레임이라 **문제의 그 한 프레임을 건너뛴다.**
#    전 프레임을 훑고 나서야 울컥편 40.43초가 나왔다. 「어디를 볼지 안다」는 가정이
#    이 병에서는 틀린다 — 한 프레임짜리 사고는 표본으로 못 잡는다.
# 🔴 **장면 영역까지 어두워지는 것**이 스크림 두 겹의 결정적 증거다 (같은 실측).
#    울컥편 40.43초: 자막영역 126.1 → 104.9 → 128.4, **장면영역 192.7 → 182.7 → 192.7**.
#    자막 상자만 바뀐 거라면 장면은 안 움직인다. 여기서는 스크림이 제일 진한 자막 자리만
#    재도 충분히 잡히므로(실측 -5.2 ~ -24.5) 한 번만 훑는다 — 애매한 건이 나오면
#    같은 프레임의 장면 영역을 같이 재서 가른다.
python3 - "$DIR" <<'FLICKER' || FAIL=1
import json, os, subprocess, sys
D = sys.argv[1]
W, H = 108, 46          # 자막 자리만 축소 회색으로 — 스크림이 제일 진한 곳이다
CROP = "crop=1080:460:0:1290"
DROP = 1.0              # 이만큼 어두우면 겹친 것으로 본다 (실측: 겹침 5.8~25.3 · 정상 <1.0)
# 🔴 fps 는 **실물에서 읽는다.** compose-reel.sh 가 이미 `FPS=30` 을 갖고 있어 여기 30 을
#    적으면 같은 수치가 두 곳이 된다 — 이 파일 ③-2 가 그 병으로 네 번 앓고 「맞추지 말고
#    하나를 없앤다」고 적어 둔 자리다. 상한·꼬리값을 계약에서 읽는 것과 같은 이유다.
_fr = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0",
                      "-show_entries", "stream=r_frame_rate", "-of", "csv=p=0",
                      f"{D}/reel.mp4"], capture_output=True, text=True).stdout.strip()
try:
    _num, _den = (_fr.split("/") + ["1"])[:2]
    FPS = float(_num) / float(_den or 1)
except Exception:
    FPS = 30.0
if not FPS or FPS != FPS:
    FPS = 30.0
raw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{D}/reel.mp4",
                      "-vf", f"{CROP},scale={W}:{H},format=gray", "-f", "rawvideo", "-"],
                     capture_output=True).stdout
n = len(raw) // (W * H)
if n < 3:
    print("   ⚠️ 프레임을 못 읽었습니다 — 건너뜁니다"); raise SystemExit(0)
m = [sum(raw[i*W*H:(i+1)*W*H]) / (W*H) for i in range(n)]

# 🔴 **컷이 바뀌는 자리는 뺀다** (실측으로 오탐 2건을 잡고 넣었다). 컷 경계에서는
#    자막이 바뀌는 **동시에** 클립 크로스페이드(stills-to-clips CROSSFADE=0.25초)가
#    시작한다 — 두 변화가 겹치면 그 프레임이 앞뒤보다 어두울 수 있다(실측 15.00초:
#    앞 67.1 / 이 프레임 63.3 / 뒤 71.7). 정상 전환이다.
#    이 검사가 찾는 것은 **컷 «안»에서 그림이 정지인데 한 프레임만 어두운** 자리다.
#    자막 첫 칸은 늘 0.7초 이상이라 크로스페이드(0.25초) 안에 자막 경계가 안 들어온다.
_d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
# 🔴 **머리(커버·커튼)만큼 밀어서 센다** (2026-09-12 · ADR-0362). 이 산식은 t=0 부터
#    `cuts[].sec` 을 더해 컷 경계를 찾는데, `prepend-cover.sh` 가 앞에 붙인 머리를
#    안 세고 있었다. 머리가 0.4초이던 시절엔 1~2프레임 어긋나 눈에 안 띄었는데,
#    커튼이 생기며 머리가 **1.2초**가 되자 경계가 통째로 36프레임 밀렸다 —
#    실측: 동생만좋아하잖아 14.10초가 «컷 안»으로 읽혀 정상 전환이 반려됐다.
#    🔴 메타로 다시 계산하지 않는다(`curtainSec + coverSec` 사본이 는다). **잰다** —
#    머리 = 완성본 길이 − 합성 직후 길이(`.reel.pre-cover.mp4`). 없으면 0 이다.
_head = 0.0
_pre = f"{D}/.reel.pre-cover.mp4"
if os.path.exists(_pre):
    def _dur(p):
        r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration",
                            "-of", "csv=p=0", p], capture_output=True, text=True).stdout.strip()
        try: return float(r)
        except ValueError: return 0.0
    _head = max(0.0, _dur(f"{D}/reel.mp4") - _dur(_pre))
# 🔴 **컷이 아니라 «줄» 경계를 뺀다** (2026-09-12 · ADR-0362). 자막이 아래에서
#    떠오르게 되면서(`meta.capPop`) **줄이 바뀔 때마다** 첫 몇 프레임은 자막 흰
#    상자가 아직 옅다 — 앞 줄(자막 있음)보다 어둡다. 실측: 동생만좋아하잖아 11.07초가
#    컷4 **안**의 둘째 줄 시작이었다. 옛 산식은 컷 경계만 뺐으니 이 자리가 남았다.
#    창 = 팝인 시간 + 크로스페이드 여유. 팝인이 꺼진 편은 예전 0.30초 그대로다.
_m = _d.get("meta") or {}
_pop = 0.0
if str(_m.get("series") or "").strip() if _m.get("capPop") is None else bool(_m.get("capPop")):
    _pop = float(_m.get("capPopSec", 0.14))
_win = max(0.30, _pop + 0.20)
skip, _t = set(), _head
skip.update(range(0, int(round(_head * FPS)) + 3))   # 머리(커튼·썸네일)는 통째로 뺀다
# 🔴 **줄이 뜨는 시각은 «합성이 남긴 영수증»에서 읽는다** (2026-09-23 · CLAUDE.md §9).
#    여기서 `voSec` 을 더해 다시 계산하면 합성이 넣은 것(`meta.beat` 의 숨 0.45초 등)을
#    모르는 채 같은 값을 «두 번째로» 재게 된다 — 그러면 조용히 갈린다. 실측: 물줘 9.43초가
#    멀쩡한 줄 경계인데 ❌ 로 반려됐다(자막 두 장이 겹친 게 아니라 **한 장도 없는**
#    프레임이었고, 그건 떠오름(fade-in)의 구조적 비용이다).
#    영수증이 없는 옛 편은 아래 옛 산식으로 떨어진다 — 그 편들엔 숨이 없다.
_ct = f"{D}/.cap-times.json"
_starts = None
if os.path.exists(_ct):
    try:
        _starts = [float(x) for x in (json.load(open(_ct, encoding="utf-8")).get("lineStarts") or [])]
    except Exception:
        _starts = None
if _starts:
    for _st in _starts:
        _f = int(round((_head + _st) * FPS))
        skip.update(range(_f - 2, _f + int(round(_win * FPS)) + 1))
    # 장면 구간의 끝 = 착지·CTA 가 시작하는 자리. 그 이음매도 영수증이 들고 있다.
    _t = _head + float((json.load(open(_ct, encoding="utf-8")).get("sceneEnd")
                        or (max(_starts) if _starts else 0.0)))
else:
    for _c in _d.get("cuts", []):
        _sec = float(_c.get("sec") or 0)
        _vs = _c.get("voSec")
        _vs = [float(x) for x in _vs] if isinstance(_vs, list) and _vs else [_sec]
        _o = 0.0
        for _ls in _vs:                       # 줄마다 시작 자리를 뺀다
            _f = int(round((_t + _o) * FPS))
            skip.update(range(_f - 2, _f + int(round(_win * FPS)) + 1))
            _o += _ls
        _t += _sec
skip.update(range(int(round(_t * FPS)) - 2, n))          # CTA 이음매·끝 페이드

bad = [(i/FPS, min(m[i-1], m[i+1]) - m[i])
       for i in range(1, n-1)
       if i not in skip and m[i] < m[i-1] - DROP and m[i] < m[i+1] - DROP]

# 🔴 **애매한 건은 장면 영역으로 가른다** — 이 파일 머리말이 처방으로 적어 두고
#    코드로는 안 심겨 있던 자리다(2026-10-16에 심었다).
#    스크림 두 겹은 **자막 자리만** 크게 어두워진다 — 울컥편 40.43초 실측:
#      자막 126.1 → 104.9 (**-16.8%**) · 장면 192.7 → 182.7 (**-5.2%**) = 3.2배 차이.
#    반대로 클립 자체가 어두워지는 순간은 **둘이 같은 비율로** 내려간다 —
#    2026-10-16 EP.34 6.00초 실측: 자막 -1.2(-3.4%) · 장면도 같은 비율. 그건 Kling
#    클립의 조명 변화지 겹침이 아니다(클립 원본에서 같은 딥을 확인했다: 54.2→52.1→53.1).
#    👉 자막 쪽 낙폭이 장면 쪽의 **2배를 못 넘으면** 겹침이 아니다.
if bad:
    _SCN = "crop=1080:900:0:300"          # 자막 띠 위 — 그림만 있는 자리
    _sraw = subprocess.run(["ffmpeg", "-v", "error", "-i", f"{D}/reel.mp4",
                            "-vf", f"{_SCN},scale={W}:{H},format=gray", "-f", "rawvideo", "-"],
                           capture_output=True).stdout
    _sn = len(_sraw) // (W * H)
    if _sn >= n:
        _sm = [sum(_sraw[i*W*H:(i+1)*W*H]) / (W*H) for i in range(n)]
        _kept = []
        for _t, _dv in bad:
            _i = int(round(_t * FPS))
            if not (0 < _i < n - 1):
                _kept.append((_t, _dv)); continue
            _cap_pct = _dv / max(m[_i], 1e-6)
            _scn_drop = min(_sm[_i-1], _sm[_i+1]) - _sm[_i]
            _scn_pct = _scn_drop / max(_sm[_i], 1e-6)
            if _cap_pct > 2.0 * max(_scn_pct, 0.0):
                _kept.append((_t, _dv))
            else:
                print(f"   ✓ {_t:.2f}초 딥은 겹침이 아니다 — 자막 {_cap_pct*100:.1f}% ·"
                      f" 장면 {_scn_pct*100:.1f}% 로 **같이** 내려간다(클립 조명)")
        bad = _kept
if bad:
    print(f"   ❌ 앞뒤보다 어두운 프레임 {len(bad)}개 — 오버레이가 겹쳤습니다")
    for t, dv in bad[:8]:
        print(f"      {t:6.2f}초  -{dv:.1f} 밝기")
    if len(bad) > 8:
        print(f"      … 외 {len(bad)-8}개")
    print("      → compose-reel-v2.sh 의 overlay `enable` 이 시간이 아니라 «프레임 번호»로")
    print("        끊는지 보세요. `between` 은 양끝을 포함하므로 맞닿은 구간은 반드시 겹칩니다")
    raise SystemExit(1)
print(f"   ✓ 겹친 프레임 없음 ({n}프레임 전수)")
FLICKER

step "③-4b 커버가 «실물 머리»에 붙어 있나 (2026-09-02 신설)"
# 🔴 왜 생겼나: 사용자가 완성본을 보고 「왜 훅 썸네일은 없어?」를 잡아냈다. 실제로 없었다 —
#    `prepend-cover.sh` 를 안 돌린 채 인계 직전까지 왔다.
# 🔴 **이 파일 머리말(줄 10)이 「커버를 만들어놓고 영상에 안 넣었다」를 잡겠다고 적어 놓고
#    정작 그 검사가 없었다.** ⑦ 은 `cover.png` 가 **폴더에 있나**만 보고, 아래 요약줄은
#    `meta.coverSec` 을 그대로 되뇐다 — 사람이 읽으면 «커버 0.4초 ✓» 로 보인다.
# 🔴 **이 검사 자체가 두 번 헛돌았다** (같은 자리에서 배운 것):
#      1차 PIL 판 → `PY: unbound variable` 로 죽고 그 죽음이 «커버 없다»로 보고됐다.
#           붙어 있는데(실측 차이 1.4) **반려**했다 — 거짓 반려.
#      2차 ffmpeg 판 → `signalstats` 출력이 안 잡혀 빈 값이 됐고, 없는 `warn` 함수를
#           불러 스텝이 통째로 죽었는데 **ship-check 는 통과**했다 — 거짓 통과.
#    둘 다 «안전한 척하는 가드»다(CLAUDE.md §8 과 같은 병). 그래서 3차는
#    **못 재면 못 쟀다고 말하고 실패로 센다** — 조용히 넘어가지 않는다.
# 🔴 **커튼만큼 뒤에서 뜬다** (2026-09-12 · ADR-0362). 이 검사는 «머리 한가운데»
#    프레임을 커버와 대조하는데, 그 자리를 `coverSec/2` 로 잡고 있었다. 커튼이 생긴
#    뒤 그 지점은 **닫힌 빨간 커튼**이라 커버와 안 닮았다 — 실측 차이 21.8·25.5(문턱 18).
#    커버가 빠진 게 아니라 **재는 자리가 틀렸다.** 커튼 길이를 더해 썸네일 구간을 본다.
COVSEC="$(python3 -c "import json;print((json.load(open('$SB',encoding='utf-8')).get('meta') or {}).get('coverSec') or 0)" 2>/dev/null || echo 0)"
COVAT="$(python3 -c "
import json
try: m=json.load(open('$SB',encoding='utf-8')).get('meta') or {}
except Exception: m={}
cur = float(m.get('curtainSec') or 0) if str(m.get('series') or '').strip() else 0.0
print('%.2f' % (cur + float('$COVSEC') / 2))" 2>/dev/null || echo 0)"
if [ -f "$DIR/cover.png" ] && [ -f "$DIR/reel.mp4" ] && awk -v c="$COVSEC" 'BEGIN{exit (c>0)?0:1}'; then
  _COVPY="$(python3 -c "
import glob, os, subprocess, sys
for q in ['python3'] + sorted(sum((glob.glob(os.path.expanduser(p)) for p in
        ('~/*conda*/bin/python3', '~/opt/*conda*/bin/python3', '/opt/*conda*/bin/python3')), [])):
    try:
        subprocess.run([q, '-c', 'import PIL, numpy'], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print(q); break
    except Exception:
        pass
")"
  if [ -z "$_COVPY" ]; then
    bad "커버 대조를 못 쟀다 — PIL·numpy 가 있는 python 을 못 찾았다. 못 재는 것을 통과로 세지 않는다"
  else
    _OUT="$("$_COVPY" - "$DIR" "$COVAT" <<'COVPY'
import os, subprocess, sys, tempfile
from PIL import Image
import numpy as np
d, at = sys.argv[1], float(sys.argv[2])   # `at` = 커튼 뒤 썸네일 한가운데 (위 COVAT)
tmp = tempfile.mkdtemp(); shot = os.path.join(tmp, "head.png")
subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "%.2f" % at, "-i",
                os.path.join(d, "reel.mp4"), "-frames:v", "1", shot], check=True)
def small(p):
    return np.asarray(Image.open(p).convert("RGB").resize((64, 114))).astype(float)
diff = float(np.abs(small(shot) - small(os.path.join(d, "cover.png"))).mean())
print("%.1f" % diff)
COVPY
)" || _OUT=""
    if [ -z "$_OUT" ]; then
      bad "커버 대조가 실패했다 (측정값 없음) — 못 재는 것을 통과로 세지 않는다"
    elif awk -v x="$_OUT" 'BEGIN{exit (x>18)?0:1}'; then
      bad "커버가 영상 머리에 없다 (평균 차이 $_OUT > 18) — ./scripts/prepend-cover.sh $DIR 를 돌려라"
    else
      ok "커버가 머리 ${COVSEC}초에 실제로 붙어 있다 (평균 차이 $_OUT)"
    fi
  fi
fi

step "③-4c 머리·간판이 «실물»에서 규격대로인가 (2026-09-24 신설 · ADR-0520)"
# 🔴 **훅 박스 v2 는 머리가 없다** (2026-10-02 · ADR-0607). 앞 커버를 안 붙이고
#    0.0초부터 본편이 나오므로 «커버가 머리에 붙어 있나»는 물을 것이 없는 질문이 된다.
#    지우지 않고 **갈라서 건너뛴다** — 재고 51편은 이 검사가 계속 봐야 한다.
#    대신 v2 에서는 **훅 박스가 0.0초에 서 있나**를 본다(없으면 그 편은 제목이 없는 편이다).
if python3 -c "
import json,sys
m=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8')).get('meta') or {}
raise SystemExit(0 if str(m.get('layout') or '')=='hookbox-v2' else 1)" "$DIR" 2>/dev/null; then
  # 🔴 고정 이름은 세션끼리 부딪힌다 — `$$` 로 가른다 (CLAUDE.md §커밋위생 4)
  _v2first="${TMPDIR:-/tmp}/lt-v2first.$$.png"
  ffmpeg -v error -i "$DIR/reel.mp4" -vf "select='eq(n\,0)'" -vsync 0 -frames:v 1 "$_v2first" -y 2>/dev/null
  _v2ok="$(LT_PY=1 python3 -c "
import sys
try:
    from PIL import Image
except ImportError:
    print('skip'); raise SystemExit
import numpy as np
a=np.array(Image.open(sys.argv[1]).convert('RGB')).astype(int)
# 훅 박스 = 화면 맨 위 25.5% 의 먹색 판. 그 띠의 중앙값이 어두운가 + 흰 글자가 있는가
band=a[:int(a.shape[0]*0.255)]
lum=(0.299*band[...,0]+0.587*band[...,1]+0.114*band[...,2])
print('ok' if (np.median(lum)<40 and (lum>200).mean()>0.01) else 'bad')" "$_v2first" 2>/dev/null)"
  case "$_v2ok" in
    ok)   ok "0.0초에 훅 박스가 서 있다 (커버 없음 · v2)" ;;
    skip) note "PIL 이 없어 훅 박스를 못 쟀다 — 눈으로 보라" ;;   # 🔴 `warn` 은 이 파일에 없는 이름이다
    *)    bad "0.0초에 훅 박스가 없다 — v2 는 커버 없이 **훅 박스 + 본편**으로 연다. 프레임을 다시 렌더·합성하라" ;;
  esac
else
# 🔴 진단 §6-1 의 테스트 변수는 **머리 하나**다. 그게 실물에서 안 지켜지면 EP.17~19 의
#    숫자는 아무것도 말해 주지 않는다 — 「바꿨다고 적고 안 바꾼 편」으로 원장이 오염된다.
# 🔴 **③-4b 의 거울상이자 보충이다.** 저건 `coverSec > 0`(커튼 뒤 썸네일) 편만 도는데
#    이 규격은 `coverSec` 이 0 이고 머리를 `coverLeadSec` 이 든다 — 그래서 저 검사가
#    **한 번도 안 돌고** 나갈 수 있었다. 여기서 그 자리를 잰다.
#      · coverLeadSec > 0 → 그 한가운데가 **커버여야** 한다 (그리드 타일이 그 프레임이다)
#      · coverLeadSec = 0 → 머리 0.05초가 **커버가 아니어야** 한다 (0초부터 본편)
_LEADS="$(python3 -c "import json;m=(json.load(open('$SB',encoding='utf-8')).get('meta') or {});v=m.get('coverLeadSec');print('' if v is None else v)" 2>/dev/null || echo "")"
_BUGT="$(python3 -c "import json;m=(json.load(open('$SB',encoding='utf-8')).get('meta') or {});print(1 if m.get('bugTitle') is False else 0)" 2>/dev/null || echo 0)"
if [ "$_BUGT" = "1" ] && [ -n "$_LEADS" ] && [ -f "$DIR/cover.png" ] && [ -f "$DIR/reel.mp4" ]; then
  # 잴 자리 — 커버가 있으면 그 한가운데, 없으면 0.05초
  _AT="$(python3 -c "
l = float('$_LEADS')
print('%.3f' % (l / 2 if l > 0 else 0.05))")"
  _OPY="$(python3 -c "
import glob, os, subprocess
for q in ['python3'] + sorted(sum((glob.glob(os.path.expanduser(p)) for p in
        ('~/*conda*/bin/python3', '~/opt/*conda*/bin/python3', '/opt/*conda*/bin/python3')), [])):
    try:
        subprocess.run([q, '-c', 'import PIL, numpy'], check=True,
                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        print(q); break
    except Exception:
        pass
")"
  if [ -z "$_OPY" ]; then
    bad "머리 대조를 못 쟀다 — PIL·numpy 가 있는 python 을 못 찾았다. 못 재는 것을 통과로 세지 않는다"
  else
    _ODIFF="$("$_OPY" - "$DIR" "$_AT" <<'OPENPY'
import os, subprocess, sys, tempfile
from PIL import Image
import numpy as np
d, at = sys.argv[1], float(sys.argv[2])
tmp = tempfile.mkdtemp(); shot = os.path.join(tmp, "head.png")
subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", "%.3f" % at, "-i",
                os.path.join(d, "reel.mp4"), "-frames:v", "1", shot], check=True)
def small(p):
    return np.asarray(Image.open(p).convert("RGB").resize((64, 114))).astype(float)
print("%.1f" % float(np.abs(small(shot) - small(os.path.join(d, "cover.png"))).mean()))
OPENPY
)" || _ODIFF=""
    if [ -z "$_ODIFF" ]; then
      bad "머리 대조가 실패했다 (측정값 없음) — 못 재는 것을 통과로 세지 않는다"
    elif awk -v l="$_LEADS" 'BEGIN{exit (l>0)?0:1}'; then
      if awk -v x="$_ODIFF" 'BEGIN{exit (x>18)?0:1}'; then
        todo "그리드용 커버가 머리에 없다 (${_AT}초에서 평균 차이 $_ODIFF > 18) — "\
"meta.coverLeadSec=${_LEADS} 인데 그 자리가 커버가 아니다. "\
"🔴 이 프레임이 곧 **인스타 그리드 타일**이다 (publish-buffer 가 ${_AT}초를 오프셋으로 준다)" \
             "./scripts/prepend-cover.sh $DIR"
      else
        ok "그리드용 커버가 머리 ${_LEADS}초에 붙어 있다 (${_AT}초 · 평균 차이 $_ODIFF)"
      fi
    else
      if awk -v x="$_ODIFF" 'BEGIN{exit (x<=18)?0:1}'; then
        bad "머리 0.05초가 아직 **커버 정지 그림**이다 (평균 차이 $_ODIFF ≤ 18) — "\
"coverLeadSec=0 인 편은 0초부터 이미 움직이는 장면이어야 한다 (ADR-0520 D3)"
      else
        ok "머리에 커버가 안 붙어 있다 — 0.05초가 본편이다 (평균 차이 $_ODIFF)"
      fi
    fi
  fi
fi
fi   # ③-4c 의 v2 갈래 닫기 (위 「훅 박스 v2 는 머리가 없다」 주석)
# 🔴 여는 판(`meta.openCuts`)을 쓰는 편은 그 영수증도 본다 — 지금 규격은 안 쓴다(옵트인)
_OPENW="$(python3 -c "import json;print((json.load(open('$SB',encoding='utf-8')).get('meta') or {}).get('openCuts') or 0)" 2>/dev/null || echo 0)"
if awk -v x="$_OPENW" 'BEGIN{exit (x>0)?0:1}'; then
  if [ ! -f "$DIR/.open-at.json" ]; then
    bad "meta.openCuts=$_OPENW 인데 .open-at.json 이 없다 — compose-reel-v2.sh 를 다시 돌려라"
  else
    _ON="$(python3 -c "import json;print(len(json.load(open('$DIR/.open-at.json',encoding='utf-8')).get('openCutNs') or []))")"
    _BA="$(python3 -c "import json;d=json.load(open('$DIR/.open-at.json',encoding='utf-8'));print('' if d.get('bugAt') is None else d['bugAt'])")"
    if [ "$_ON" != "$_OPENW" ]; then
      bad "여는 구간이 컷 ${_ON}개다 — 대본은 ${_OPENW}개다. 합성이 컷을 못 찾았습니다"
    else
      ok "여는 구간 컷 ${_ON}개 · 간판 ${_BA:-0}초부터"
    fi
  fi
fi

step "③-4 지우라고 한 것이 «실물»에서 없어졌나 (2026-08-27 신설 · ADR-0100)"
# 🔴 왜 생겼나: 사용자가 완성본에서 「저 옛날 훅 섬네일이 0.1초 컷 프레임으로 나온다 …
#    계속 이런 식으로 내가 삭제하라는 거를 제대로 삭제 안 하는 경우가 있다」를 잡아냈다.
#    실측(위험한물건): 커버(f0~11) → **f12 옛 covov 제목 한 장** → 본문(f13~).
# 🔴 원인이 «못 고쳤다»가 아니다 — **이미 고쳐져 있었다.** `compose-reel.sh` 는
#    `COVER_FRAMES = 0` 이었고(커밋 b30b69f · ADR-0097) 주석에 그 지시와 실측까지
#    적혀 있었다. 소스를 고치고 **마스터를 다시 안 구운 채 내보낸 것**이다.
# 🔴 위 ③ 이 이 자리를 못 본다. ③ 의 파생 사슬은 «대본 → 프레임 → mp4» 뿐이라
#    **스크립트를 고쳤다는 사실이 사슬에 없다** — 스크립트가 바뀌어도 프레임도 mp4 도
#    낡아지지 않으므로 ③ 은 초록불을 켠다. ③-3 은 «앞뒤보다 어두운» 프레임만 잡는데
#    제목판은 밝고, ③-2 는 길이·정지를 보는데 한 장은 33ms 다. 전부 통과했다.
# 👉 그래서 여기서는 **파생이 아니라 결과**를 본다 — 지우라고 한 판이 마스터 어느
#    프레임에도 없다는 것을 픽셀로 증명한다. CLAUDE.md §9.
if OUT="$(python3 scripts/check-deleted.py "$DIR" 2>&1)"; then
  printf '%s\n' "$OUT" | sed 's/^ */   /'
else
  printf '%s\n' "$OUT" | sed 's/^ */   /'; bad "지우라고 한 것이 마스터에 남아 있다"
fi

step "③-9 moov 가 앞에 있나 — 미리보기가 깨지는 자리 (2026-09-20 신설)"
# 🔴 왜 생겼나: 사장님 「버퍼에 올라간 거 **폰에서 깨지게 나온다**. 클릭하면 영상은 열리지만」.
#    `compose-reel-v2.sh` 의 **마지막 먹스에만** `-movflags +faststart` 가 빠져 있었고
#    (중간 산출물엔 있었다), 그래서 `moov` 가 파일 **맨 뒤**로 갔다.
#    썸네일·미리보기는 앞머리만 range 로 받아 메타데이터를 읽으므로 **읽을 게 없어 깨진다.**
#    통째로 받는 재생은 멀쩡해서 「열리니까 괜찮다」로 넘어가기 쉬운, 전형적인 «조용히 틀린»
#    자리다(CLAUDE.md §9). ③-7 이 같은 증상(인스타 검은 화면)을 다른 원인으로 이미 겪었다.
if [ -f "$DIR/reel.mp4" ]; then
  _MOOV="$(python3 - "$DIR/reel.mp4" <<'PYFS'
import struct, sys
order = []
with open(sys.argv[1], "rb") as fh:
    off = 0
    while True:
        fh.seek(off)
        hdr = fh.read(8)
        if len(hdr) < 8:
            break
        size = struct.unpack(">I", hdr[:4])[0]
        typ = hdr[4:8].decode("latin1", "replace")
        if size == 1:
            size = struct.unpack(">Q", fh.read(8))[0]
        order.append(typ)
        if size <= 0:
            break
        off += size
print("ok" if ("moov" in order and "mdat" in order
               and order.index("moov") < order.index("mdat")) else " ".join(order))
PYFS
)"
  if [ "$_MOOV" = "ok" ]; then
    ok "moov 가 앞에 있다 (faststart)"
  else
    bad "미리보기가 깨진다 — moov 가 앞에 없다 (상자 순서: ${_MOOV}). 마지막 먹스에 -movflags +faststart 를 붙이고 다시 합성하세요. 고치려면: ffmpeg -i <입력> -c copy -movflags +faststart <출력>"
  fi
fi

step "③-7 머리에 «영상 없는 한 프레임»이 있나 (2026-09-04 신설 · ADR-0294)"
# 🔴 왜 생겼나: 사용자가 Buffer 웹에서 영상을 직접 갈아 끼우면 **인스타에서 검은 화면**이
#    떴다. 파일은 멀쩡했다 — 첫 프레임 밝기 73/255(커버), 인코딩·faststart 다 정상.
#    갈린 자리는 **타임스탬프**였다: 컨테이너는 0 초부터인데 **영상 스트림만 0.033초
#    (1프레임)에 시작**한다. 그 사이엔 그림이 없다.
# 🔴 왜 아무도 안 터졌나: 소리는 0 초부터라 재생은 멀쩡하고, ffmpeg 도 `-ss 0` 에서
#    프레임을 잘 뽑는다(elst 를 읽으니까). **t=0 을 정직하게 집는 쪽**만 빈손이 된다 —
#    인스타 커버 추출 · Buffer 웹 업로드 미리보기. CLAUDE.md §9 의 그 자리다.
# 🔴 실측(2026-09-04): 보관함 41편 중 `prepend-cover.sh` 를 거친 17편이 **전부** 0.033008,
#    거치지 않은 옛 편들은 0.000000 이고 같은 증상이 없었다. 합성 직후
#    (`.reel.pre-cover.mp4`)도 0.000000 이라 결함은 커버 붙이는 단계가 만든다.
# 🔴 **반려(fail)다.** 재고 면제를 안 둔다 — 이건 «그 시절 규칙»이 아니라 결함이고,
#    고치는 값이 remux 한 번(0원·10초)이다.
if [ -f "$DIR/reel.mp4" ]; then
  _VST="$(ffprobe -v error -select_streams v:0 -show_entries stream=start_time \
          -of csv=p=0 "$DIR/reel.mp4" 2>/dev/null)"
  if [ -z "$_VST" ]; then
    bad "③-7 영상 시작 시각을 **못 쟀다** — ffprobe 가 값을 안 냈다. 못 쟀으면 못 쟀다고 센다"
  elif awk -v v="$_VST" 'BEGIN{exit (v>0.001)?0:1}'; then
    bad "③-7 영상 스트림이 ${_VST}초에 시작한다 — 머리에 **그림이 없는 구간**이 있다. \
인스타 커버·Buffer 웹 미리보기가 거기서 검은 화면을 만든다. 고치는 법(0원): \
ffmpeg -y -ignore_editlist 1 -i reel.mp4 -c copy -movflags +faststart 새.mp4 \
→ 새 파일로 바꾼다 (prepend-cover.sh 는 2026-09-04 부터 이 단계를 자동으로 밟는다)"
  else
    ok "영상·소리가 둘 다 0 초에 시작한다 (머리 빈 칸 없음)"
  fi
fi

step "③-5 캡션 · 착지 질문 (2026-08-31 신설 · ADR-0144)"
# 🔴 왜 생겼나 — 2026-08-31 까지 이 게이트는 **인계 전 한 명령에 없었다**(실측:
#    ship-check.sh 가 check-comment.py 를 부른 적이 0회). docs/CAPTION-COMMENT.md 에
#    규격이 적혀 있고 check-comment.py 도 있었지만, 그걸 부르는 자리가 파이프라인
#    어디에도 없어서 **규칙은 있는데 기계가 한 줄도 없는** 상태였다 — CLAUDE.md §6·§8 이
#    두 번 경고한 바로 그 모양이다. Q1~Q3(캡션 착지 질문이 맘카페 실측 근거를 가지는가·
#    두 갈래가 아닌가)는 이 브랜치(feat/caption-question-mining)가 새로 세운 조항이다.
# 🔴 **하드 게이트가 아니라 `--warn-only` 다.** 실측(전수 · 2026-08-31 · **이 브랜치
#    워크트리** `.claude/worktrees/caption-question-mining`): `output/drafts/*` **22편 중
#    7편**이 이미 실패한다. 🔴 첫 판의 「19편 중 10편」은 **본 체크아웃**(다른 브랜치)
#    값이었다 — 편이 4개 적고 몇 편은 캡션 내용도 달랐다(전체 리뷰 I8 에서 정정.
#    결정 기록에 남는 수는 그 결정을 담은 트리에서 잰다 — 절대룰 7).
#    그런데 그 7편의 실패는 전부 Q1~Q3 이 아니라 **기존 캡션 규칙**(A3 독자호명·A6 팔로우·
#    A8 인용부호·A9 줄바꿈·B5 열린질문·B6 문단수·G5 투표골격·이모지 개수·편 교차 중복)
#    위반이다 — 이 브랜치가 만든 회귀가 아니라 원래 있던 밀린 빚이다.
#    지금 하드로 걸면 큐의 3분의 1이 인계 단계에서 막힌다.
#    남은 위반은 docs/audits/2026-08-31-caption-gate-baseline.md 에 감사로 남겼다
#    (편 이름·위반 이유만 — 감사는 파일을 고치지 않는다, PRINCIPLES P8).
# 🔴 `--warn-only` 는 **규격 위반이 있어도** 종료코드 0 이다(`check-comment.py:842`) —
#    그래서 성공·경고는 출력에 `❌` 헤더 줄이 있는지로 가른다. 🔴 **그런데 종료코드
#    자체가 0 이 아닐 수 있다** — 캡션에 깨진 UTF-8 바이트가 있으면 `check-comment.py`
#    가 `open(...).read()` 에서 `UnicodeDecodeError` 로 죽고, `--warn-only` 의
#    `return 0` 에 닿기도 전에 그냥 죽는다(2026-09-01 리뷰 1라운드 실증). 첫 판은 이걸
#    안 보고 grep 결과로만 갈랐다 — 크래시는 출력에 `❌` 가 없으니 **`ok` 를 찍었다.**
#    이 배선이 막으려던 바로 그 병(CLAUDE.md §9 「실패가 아니라 헛돌았다」)을 배선
#    자신이 다시 만든 것이다. **규격 위반(경고 대상)과 검사기가 못 돈 것(하드 실패
#    대상)은 다른 사건**이므로 종료코드를 먼저 본다 — 이 파일의 다른 다섯 곳(①·②-3·
#    ③-4·④·⑥)과 같은 `if OUT="$(...)"; then` 꼴이다.
if ! OUT="$(python3 "$ROOT/scripts/check-comment.py" --warn-only "$DIR" 2>&1)"; then
  bad "캡션 검사기 자체가 죽었다 — 규격 위반이 아니라 검사가 못 돌았다"
  printf '%s\n' "$OUT" | sed 's/^/      /'
elif printf '%s' "$OUT" | grep -q '^❌'; then
  note "캡션 규격 경고 — 고치는 건 별건입니다 (docs/audits/2026-08-31-caption-gate-baseline.md)"
  printf '%s\n' "$OUT" | sed 's/^/      /'
else
  ok "캡션 규격"
fi

step "③-6 소리가 풀스케일을 넘나 (2026-09-02 신설 · ADR-0183)"
# 🔴 왜 생겼나 — 사용자 판정: 「연구 선생님 목소리에서 발달의 단계 말할 때 지직거린다」.
#    실측: 그 편 선생님 원테이크의 **트루 피크가 +0.5 dBFS**, 완성본이 +0.2 dBFS 였다.
#    0 을 넘은 소리는 재생 장치와 **인스타의 AAC 재인코딩**에서 잘리고, 치찰음이 센
#    자리(「발달의 맨 마지막」)가 «지직»으로 들린다.
#    🔴 파이프라인 어디에도 소리 크기를 재는 자가 없었다 — 음성은 «자막과 1:1 인가»,
#    합성은 «무음이 아닌가»만 봤다. 실패하지 않고 조용히 틀리는 자리다(CLAUDE.md §9).
#    샘플 피크가 아니라 **트루 피크**를 잰다: mp3·AAC 는 샘플 사이에서 더 높이 솟는다.
if [ ! -f "$DIR/reel.mp4" ]; then
  bad "reel.mp4 가 없다 — 소리를 잴 수 없다"
else
  TP="$(ffmpeg -hide_banner -i "$DIR/reel.mp4" -af ebur128=peak=true -f null - 2>&1 \
        | awk '/True peak/{g=1} g&&/Peak:/{print $2; exit}')"
  LU="$(ffmpeg -hide_banner -i "$DIR/reel.mp4" -af ebur128 -f null - 2>&1 \
        | awk '/Integrated/{g=1} g&&/I:/{print $2; exit}')"
  if [ -z "$TP" ]; then
    note "트루 피크를 못 쟀다 (ffmpeg ebur128) — 귀로 들어 보세요"
  elif awk -v t="$TP" 'BEGIN{exit !(t > -0.5)}'; then
    bad "소리가 풀스케일에 붙었다 — 트루 피크 ${TP} dBFS (천장 -0.5). 지직거림이 들린다. \
gen-voice-onetake.py 가 게인을 거는데(ADR-0183) 그 뒤 단계가 다시 올렸을 수 있다"
  elif [ -n "$LU" ] && awk -v l="$LU" 'BEGIN{exit !(l < -17.0)}'; then
    # 🔴 **천장만 보고 바닥을 안 봤다** (2026-09-19 보강 · 새 규칙이 아니라 같은 ③-6 이다).
    #    사용자 신고: 「음성이 이상하고 **잘 안 들리고**」. 위 트루 피크는 멀쩡했다
    #    (②·③ 은 −1.9 / −2.7 dBFS) — 그런데 통합 라우드니스가 **−18 LUFS** 였다.
    #    인스타는 재생할 때 −14 LUFS 안팎으로 맞춘다. 4 LU 조용하면 앞뒤 릴스보다
    #    작게 들리고, 사람은 볼륨을 올리는 게 아니라 **넘긴다.**
    #    이 자리는 수치를 **재고도 판정을 안 했다** — `ok` 줄에 찍어만 놨다(CLAUDE.md §9).
    bad "소리가 너무 작다 — 음량 ${LU} LUFS (인스타 기준 −14). 트루 피크는 ${TP} dBFS 로 \
멀쩡하니 피크만 보면 안 잡힌다. 2패스로 올려라: ffmpeg -i <입력> -af \
loudnorm=I=-14:TP=-1.5:LRA=11:measured_*=<1패스값>:linear=true -ar 48000 (48k 를 빼면 96k 로 나온다)"
  elif [ -n "$LU" ] && awk -v l="$LU" 'BEGIN{exit !(l < -15.5)}'; then
    note "음량 ${LU} LUFS — 인스타 기준(−14)보다 조금 작다. 트루 피크 ${TP} dBFS"
  else
    ok "트루 피크 ${TP} dBFS · 음량 ${LU} LUFS"
  fi
fi

step "④ 픽셀 — 여기서 board.png 가 구워진다"
if OUT="$(python3 scripts/check-render.py --reel "$DIR" 2>&1)"; then
  printf '%s\n' "$OUT" | grep -E '✅|🔺|🖼' | sed 's/^ *//;s/^/   /'
else printf '%s\n' "$OUT" | sed 's/^/   /' | head -8; bad "픽셀 게이트 실패"; fi

step "⑤ 사람이 «봐야» 하는 것이 굽어져 있나"
# 🔴 **픽셀 게이트 뒤에 와야 한다** — board.png 를 굽는 게 그쪽이다.
#    처음엔 이 검사가 앞에 있어서 «board.png 가 대본보다 낡았다»가 늘 떴다(2026-08-18 자체 발견).
# 🔴 지시로 「확인하라」를 적어두면 안 본다 — 파일이 있어야 본다 (규칙 ⑨·⑯).
FMT="$(python3 -c "import json;print((json.load(open('$SB',encoding='utf-8')).get('meta') or {}).get('format') or '')")"
if [ "$FMT" = "F3" ]; then
  if [ ! -f "$DIR/board.png" ]; then bad "board.png 없음 — 판을 안 봤다 (check-render.py --reel 이 굽는다)"
  elif [ -n "$LATEST_FRAME" ] && ! newer "$DIR/board.png" "$SB"; then bad "board.png 가 대본보다 낡았다"
  else ok "board.png — 👤 다 찬 판이 목록으로 읽히나"; fi
fi
CUTS="$(ls "$DIR"/scenes/cut*.png 2>/dev/null | grep -vc -- "-a\.png" || echo 0)"
FACES="$(ls "$DIR"/faces/cut*.png 2>/dev/null | wc -l | tr -d ' ')"
if [ "$FACES" -lt "$CUTS" ]; then todo "표정 대조표가 $FACES/$CUTS 뿐이다" "./scripts/face-sheet.sh $DIR"
else ok "표정 대조표 ${FACES}컷 — 👤 섞인 감정은 전환에만 있다"; fi   # ⚠️ 중괄호 필수 — bash 3.2 는 "$FACES컷" 을 변수명으로 읽는다 (daily-run.sh 와 같은 함정)

step "⑥ 층 2 검수"
if OUT="$(python3 scripts/check-layer2.py "$DIR" 2>&1)"; then
  printf '%s\n' "$OUT" | sed 's/^/   /' | head -8
else printf '%s\n' "$OUT" | sed 's/^/   /' | head -6; bad "층 2 미완"; fi

step "⑦ 인계 묶음"
for f in reel.mp4 cover.png caption.txt comment.txt reel.srt; do
  [ -f "$DIR/$f" ] && ok "$f" || note "$f 없음"
done
python3 - "$DIR" <<'PY'
import json, subprocess, sys
D = sys.argv[1]; d = json.load(open(f"{D}/storyboard.json", encoding="utf-8"))
m = d.get("meta") or {}
h = next((c for c in d["cuts"] if c.get("seg") == "H"), None)
dur = float(subprocess.run(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",
      f"{D}/reel.mp4"], capture_output=True, text=True).stdout.strip() or 0)
print(f"   · 길이 {dur:.1f}초 · 커버 {m.get('coverSec',0)}초 · 훅 {h.get('sec') if h else '?'}초 "
      f"· 착지 {m.get('landing','resolved')} · 형식 {m.get('format')}")
PY

echo
if [ "$FAIL" = 0 ]; then
  echo "✅ 게시 전 점검 통과 — 👤 board.png·faces/ 를 **눈으로 본 뒤** 인계하세요"
  echo "   AT=\$(python3 scripts/next-slot.py --kind reel)          # 슬롯 계산 (ADR-0029)"
  echo "   ./scripts/publish-buffer.sh $DIR --at \"\$AT\"          # Buffer 큐 적재"
  echo "   ./scripts/send-telegram.sh $DIR --stage queued   # 그 전까지는 이쪽"
else
  # 🔴 **끝에서 «아직 안 한 일»을 한 덩어리로 모은다** (2026-10-01 · ADR-0586).
  #    위에서 `todo()` 로 잡힌 것에 더해, **파이썬 블록이 직접 찍는 자리**는 여기서
  #    다시 물어 채운다 — 그 블록들을 고치려면 heredoc 을 손대야 해서 값이 안 맞는다.
  #    되묻는 비용은 파일 존재 확인 두 번이다.
  # 🔴 **CTA 가 없는 편에는 꺼낼 그림이 없다** (2026-10-05 · ADR-0626). 위 ①-4 는
  #    `if not cta.get("sec")` 로 갈라서 「CTA 없는 편 — 해당 없음」이라고 **옳게** 찍는데,
  #    여기서 그걸 다시 물으면서 그 갈래를 **안 물려받았다** — 그래서 펀치 편이 ①-4 는
  #    통과하고 이 줄에서 할 일 하나를 받아 **발행이 막혔다.** 같은 질문을 두 곳에서
  #    다른 자로 재던 자리다(CLAUDE.md §9 「조용히 틀리는」의 모양 그대로).
  if [ ! -f "$DIR/scenes/.cta-src" ] && [ -f "$DIR/storyboard.json" ] \
     && python3 -c "import json,sys
try: d=json.load(open(sys.argv[1]+'/storyboard.json',encoding='utf-8'))
except Exception: sys.exit(0)
sys.exit(0 if (d.get('cta') or {}).get('sec') else 1)" "$DIR"; then
    todo "CTA 그림을 은행에서 안 꺼냈다 (scenes/.cta-src 가 없다)" "./scripts/use-cta.sh $DIR" >/dev/null
  fi
  if [ ! -f "$DIR/layer2.md" ]; then
    todo "layer2.md 가 없다 — 층 2 검수를 아직 안 썼다" "" >/dev/null
  fi

  _DEF=$((0))
  if [ "$TODO_N" -gt 0 ]; then
    printf '\n🔧 **아직 안 한 일 %s건** — 결함이 아니라 «순서가 안 끝났다»입니다\n' "$TODO_N"
    printf "$TODO_LIST"
    if [ -n "$TODO_CMDS" ]; then
      printf '\n   붙여넣어 한 번에 돌리세요:\n'
      printf "$TODO_CMDS" | sed 's/^/     /'
      printf '     ./scripts/compose-reel-v2.sh "%s" \\\n       && ./scripts/prepend-cover.sh "%s"\n' "$DIR" "$DIR"
      printf '\n   또는: ./scripts/ship-check.sh %s --fix\n' "$DIR"
      if [ "$LT_FIX" = 1 ]; then
        printf '\n🔧 --fix — 위 명령을 돌립니다 (결함은 안 건드립니다)\n'
        printf "$TODO_CMDS" | while IFS= read -r _c; do
          [ -z "$_c" ] && continue
          printf '   ▶ %s\n' "$_c"
          eval "$_c" </dev/null 2>&1 | sed 's/^/     /' | tail -3 || true
        done
        printf '\n   ✅ 돌렸습니다 — 합성·커버는 손으로 이어 가세요:\n'
        printf '     ./scripts/compose-reel-v2.sh "%s" && ./scripts/prepend-cover.sh "%s"\n' "$DIR" "$DIR"
        printf '   그다음 다시: ./scripts/ship-check.sh %s\n' "$DIR"
      fi
    fi
  fi
  echo ""
  echo "❌ 게시 전 점검 실패 — 🔧 는 돌리면 되고, ❌ 는 고쳐야 합니다"
fi
exit "$FAIL"
