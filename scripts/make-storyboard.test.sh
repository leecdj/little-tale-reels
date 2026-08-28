#!/usr/bin/env bash
# make-storyboard.sh 격리 검증 — **두 편을 동시에 구워도 각자 자기 편이 나오는가.**
#
# 🔴 왜 생겼나 (2026-08-18): 이 스크립트는 공유 자원을 전부 **고정 이름**으로 잡고 있었다.
#      ① 포트 4599        ② brand/_sbview.html · _sb.json · _sbscenes/
#      ③ /tmp/lt-sb (Chrome 프로파일)   ④ /tmp/lt-srv.log
#    게다가 서버는 `pgrep` 으로 **남이 띄운 것을 재사용**했다. 두 렌더가 겹치면 늦게 들어온
#    쪽이 상대의 _sb.json 을 읽는다 — 그런데 **렌더는 성공하고 잘림 게이트도 통과한다.**
#    조용히 섞인다. 실제 피해: 한 편의 착지 카드·CTA 가 다른 편 내용으로 나갔다.
#
# 🔴 **순차로 돌리면 절대 안 잡힌다.** 하나씩 도는 한 고정 이름은 아무 문제를 안 일으킨다.
#    그래서 이 테스트는 두 편을 진짜로 동시에 띄운다. 이게 이 파일의 존재 이유다.
#
# 사고 재현: SB=<옛 스크립트 경로> ./scripts/make-storyboard.test.sh
#   ⚠️ 옛 스크립트를 그대로 돌리지 마라 — 포트 4599·/tmp/lt-sb 는 **전역**이라
#      지금 굽고 있는 남의 렌더를 같이 망가뜨린다. 이름만 옮겨서 돌린다:
#        sed -e 's#/tmp/lt-sb#/tmp/lt-sbX#g' -e 's#/tmp/lt-srv\.log#/tmp/lt-srvX.log#g' \
#            -e 's#4599#4597#g' <옛것> > scripts/_legacy.sh   # scripts/ 안에 둬야 ROOT 가 맞는다
#      옮겨도 **두 실행 사이에서는 여전히 공유**라 버그는 그대로 재현된다.
set -uo pipefail
cd "$(dirname "$0")/.."
SB="${SB:-scripts/make-storyboard.sh}"
FAIL=0
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

t()  { if [ "$2" = "$3" ]; then echo "  ✓ $1"; else echo "  ✗ $1 — 기대 «$3» · 받음 «$2»"; FAIL=1; fi; }

# ── 판정 도구 ────────────────────────────────────────────────────────────────
# 🔴 **완전 일치로는 못 잰다.** tokens.css 가 웹폰트를 네트워크에서 받아온다(줄 6). 프로파일을
#    매번 새로 파므로 캐시가 없고, 폰트 도착이 스크린샷과 경주한다 — 같은 대본을 두 번 구워도
#    대체 글꼴로 찍히면 **2.6%** 가 달라진다(실측). 반면 편이 통째로 바뀌면 **31.9%** 다.
#    12배 벌어지므로 «어느 기준선에 더 가까운가» 로 편을 가른다.
#
# dist <그림> <그림> → 16단계 넘게 다른 픽셀의 비율(%). 크기가 다르거나 파일이 없으면 100.
dist() {
  python3 - "$1" "$2" <<'PY'
import subprocess, sys
def raw(p):
    return subprocess.run(["ffmpeg", "-v", "error", "-i", p, "-f", "rawvideo", "-pix_fmt", "gray", "-"],
                          capture_output=True).stdout
a, b = raw(sys.argv[1]), raw(sys.argv[2])
if not a or not b or len(a) != len(b):
    print("100.00"); raise SystemExit
n = len(a)
print(f"{100.0 * sum(1 for i in range(0, n, 7) if abs(a[i] - b[i]) > 16) / (n // 7):.2f}")
PY
}

# tint <그림> → 장면 자리에 깔린 색. A 는 빨강, B 는 파랑 그림을 넣어 두었다.
# `brand/_sbscenes/` 도 겹치는 자리라 **글자만이 아니라 그림도 섞인다** — 이건 글꼴과 무관하게
# 결정적이라, 섞였을 때 무엇이 섞였는지 한 단어로 말해 준다.
tint() {
  python3 - "$1" <<'PY'
import subprocess, sys
d = subprocess.run(["ffmpeg", "-v", "error", "-i", sys.argv[1], "-f", "rawvideo", "-pix_fmt", "rgb24", "-"],
                   capture_output=True).stdout
r = b = 0
for i in range(0, len(d) - 2, 33):          # 33 = 3의 배수 → 픽셀 경계가 안 어긋난다
    R, G, B = d[i], d[i + 1], d[i + 2]
    if R > 120 and G < 90 and B < 90: r += 1
    elif B > 120 and R < 90 and G < 90: b += 1
print("빨강" if r > b * 2 else "파랑" if b > r * 2 else "없음")
PY
}

# whose <그림> <자기 기준선> <남의 기준선> → 자기편 / 섞임
# 자기 것보다 남의 것에 가깝거나, 차이가 3배로 벌어지지 않으면 섞였다고 본다.
# (실측 노이즈 2.6% · 실측 신호 31.9% 사이에 문턱을 둔다)
whose() {
  python3 -c "
o, x = $(dist "$1" "$2"), $(dist "$1" "$3")
print('자기편' if o * 3 < x else '섞임')"
}

# ── 픽스처 ───────────────────────────────────────────────────────────────────
# mk <슬러그> <제목> <CTA제목> <색> <자막5개|구분> — 계약을 통과하는 대본 + 그 편만의 장면.
#
# 🔴 픽스처마다 **자기만의 drafts/ 를 판다.** 형식 로테이션(S12)이 형제 폴더를 이력으로
#    읽어서 생긴 규율이다 — 그 규칙은 폐기됐지만(ADR-0077) 격리 자체는 계속 옳다:
#    픽스처가 **진짜 재고**를 읽으면 안 된다.
mk() {
  local dir="$TMP/$1/drafts/2026-08-16-$1" i
  mkdir -p "$dir/scenes"
  for i in 0 1 2 3 4; do
    ffmpeg -y -v error -f lavfi -i "color=c=$4:s=480x480:d=1" -frames:v 1 "$dir/scenes/cut$i.png"
  done
  ffmpeg -y -v error -f lavfi -i "color=c=$4:s=480x480:d=1" -frames:v 1 "$dir/scenes/cta.png"
  TITLE="$2" CTATITLE="$3" VOS="$5" python3 - "$dir" <<'PY'
import json, os, sys
vos = os.environ["VOS"].split("|")
# 🔴 S32 — 자막 한 줄이 화면에 3.0초 넘게 머물면 안 된다 (ADR-0032). 옛 픽스처는
#    4·5·4 초였고 그 규칙이 생긴 뒤로 계약을 못 통과했다.
segs = ["H", "P", "B", "B", "B"]; secs = [2, 3, 3, 3, 3]
mo = ["옷자락을 꽉 쥔다.", "엄마가 몸을 돌린다.", "고개가 내려간다.",
      "손바닥에 하트를 그린다.", "손바닥을 가슴에 붙인다."]
sc = ["현관 앞", "현관", "복도", "다음 날 아침", "교실 앞"]
em = ["이별", "좌절", "좌절", "관계", "기쁨"]
cuts = []
for i in range(5):
    c = {"n": i, "kind": "scene", "seg": segs[i], "sec": secs[i], "motion": mo[i],
         "scene": sc[i], "emotion": em[i], "img": f"cut{i}.png", "vo": [vos[i]]}
    if i == 0: c["mirror"] = True      # 거울 컷 — F1 필수
    if i == 1: c["reveal"] = True      # 어긋나는 컷
    cuts.append(c)
d = {"meta": {"title": os.environ["TITLE"], "pillar": "P2 정서·공감", "theme": "가족",
              # 🔴 S44 — 한 편에 화자는 하나다 (ADR-0033). 이 칸이 비어 있었다.
              # 🔴 S34 — 제목이 «왜»로 약속을 걸면 **갚는 컷 번호**를 적어야 한다.
              #    B 픽스처 제목(「달은 왜 따라오냐고 물어요」)이 그 경우다.
              "payoff": 4,
              "speaker": "child", "casting": "엄마", "format": "F1", "concept": "손바닥 하트로 시간을 눈에 보이게",
              "takeaway": "시계 대신 손바닥에 표시를 남긴다",
              # 🔴 S68 — 화면에 찍히는 칸에는 **표시 폰트(Jua)에 있는 글자만** 쓴다
              #    (2026-08-27 신설). «»·「」·’ 는 Jua 에 글리프가 없어서 브라우저가
              #    조용히 시스템 폰트로 바꿔 그린다 — 렌더는 성공하고 픽셀 게이트도
              #    통과한다. 옛 픽스처는 «나중에» 라 그 규칙이 생긴 뒤로 계약을 못
              #    통과했고, 이 시험이 2초 만에 무너져 **격리를 아예 안 재고 있었다.**
              #    화면 밖 칸(meta.ask 는 캡션·첫 댓글로만 간다)은 이 규칙을 안 탄다.
              "insight": "나중에는 언제인지 몰라요",
              "ask": "우리 아이는 «나중에»를 어떻게 받아들이나요?"},
     "cuts": cuts,
     # 🔴 S47 — CTA 는 2.5초 고정이다 (ADR-0032 ④). 네 덩어리는 그대로 두고 초만 줄였다.
     "cta": {"sec": 2.5, "variant": "R1", "img": "cta.png", "title": os.environ["CTATITLE"],
             "promise": "답할 말을 [[매일 밤 한 장]]씩 올려요.", "follow": "팔로우하고 받기",
             "soft": "아이가 직접 만드는 동화책, 곧 나와요.//[[프로필 링크]]에서 먼저 알려드려요."}}
json.dump(d, open(os.path.join(sys.argv[1], "storyboard.json"), "w", encoding="utf-8"),
          ensure_ascii=False)
PY
  echo "$dir"
}

echo "▶ make-storyboard.sh — 동시 렌더 격리 (SB=$SB)"

# 자막에 «엄마»(casting)가 들어가야 한다 — S28. 두 편 다 절반 넘게 넣어 둔다.
# 🔴 마지막 자막에 **감정어**를 둔다 — S35(자막 전체에 감정어 ≥1)와 S36(마지막 컷은
#    사건이 아니라 «상태가 바뀌었다»여야 한다)이 둘 다 그걸 본다. 옛 픽스처는 사건으로
#    끝나서 두 규칙이 생긴 뒤로 계약을 못 통과했다.
A="$(mk gapyeon "그림자를 떼고 싶었어요" "이런 질문은 늘 갑자기 와요" red \
     "엄마 그림자가 먼저 왔어|오늘은 엄마 그림자를 뗄래|홱 돌면 못 따라오겠지|그늘에 들어가니 사라졌어|엄마 발밑에도 있어서 좋아")"
B="$(mk napyeon "달은 왜 따라오냐고 물어요" "밤마다 답이 궁색해지죠" blue \
     "달이 자꾸 따라와요|창문을 바꿔 봤는데 그대로야|엄마 쪽으로 뛰어가 봤어|멀면 안 밀린대요|달이 멀리 있어서 이제 좋아")"

# 계약부터 통과해야 렌더 이야기를 할 수 있다 — 픽스처가 틀리면 아래는 전부 무의미하다
#
# 🔴 **이 게이트를 «경고»로 내리려다 실측으로 접었다** (2026-08-27). 논리는 그럴듯했다 —
#    「이 시험이 필요한 전제는 픽스처가 «렌더된다»는 것뿐이고 계약은
#    `check-storyboard.test.sh` 가 잰다, 그러니 여기서 또 막으면 중복이고 그 중복이
#    248초짜리 격리 시험을 볼모로 잡는다」. 내려 보고 **일부러 S68 위반 픽스처로 돌렸더니
#    렌더가 그대로 죽었다**(A·B 단독 렌더 rc=1). 이유는 `make-storyboard.sh:58` 이
#    **굽기 전에 스스로 `check-storyboard.py` 를 돌리기 때문**이다 — 계약을 어긴 대본은
#    애초에 안 구워진다. 프로덕션 쪽에서는 그게 옳은 동작이다.
#    👉 그러니 이 결합은 **떼어낼 수 있는 중복이 아니다.** 픽스처는 계약을 지켜야 한다.
#    이력 다섯 커밋이 같은 이유로 붉어진 건 «잘못된 결합»이 아니라 그냥 그 값이다.
#    줄일 수 있는 건 **발견 시점**뿐이다 — 계약이 자랄 때 2초짜리
#    `check-storyboard.test.sh` 가 먼저 빨개지면, 248초짜리가 이유 모르고 죽는 일이 준다.
#    그래서 같은 날 거기에 S65·S67·S68 단언을 심었다(그 셋은 시험이 0건이었고, 그래서
#    S68 을 «우연히» 잡아 준 게 이 파일이었다 — 우연을 없애는 게 그 작업이었다)..
#
# 🔴 그래서 여기서 **멈추고, 검사기가 한 말을 그대로 찍는다** (2026-08-27 신설).
#    예전엔 ✗ 두 줄만 남기고 렌더로 내려갔다. 렌더는 픽스처를 못 읽으니 뒤가 전부
#    파생 실패로 붉어졌고, 248초짜리 시험이 **2초 만에** 「❌ 실패 있음」으로 끝났다 —
#    그런데 진짜 원인(계약 한 줄)은 로그 어디에도 안 남았다. 읽는 사람은 렌더 격리가
#    깨진 줄 안다. 실제로는 **격리를 아예 안 잰 것**이고, 그게 더 나쁘다:
#    §4 가 지키려던 «두 세션이 동시에 구울 때 한 편 내용이 다른 편으로 나가는» 자리가
#    조용히 무방비가 된다. 안 잰 것을 안 쟀다고 말하는 게 이 블록의 일이다.
gate() {
  local out rc
  out="$(python3 scripts/check-storyboard.py "$2" 2>&1)"; rc=$?
  t "픽스처 $1 계약 통과" "$rc" "0"
  [ "$rc" = "0" ] && return 0
  printf '%s\n' "$out" | sed 's/^/      /'
  return 1
}
gate A "$A" || GATE=1
gate B "$B" || GATE=1
if [ "${GATE:-0}" != "0" ]; then
  echo "🔴 픽스처가 지금 계약을 못 지킨다 — **동시 렌더 격리는 이번 실행에서 재지 않았다.**"
  echo "   렌더가 깨진 게 아니다. 계약이 자란 만큼 픽스처를 따라 올려라"
  echo "   (선례: git log --oneline -- scripts/make-storyboard.test.sh)."
  exit 1
fi

echo "▶ 기준선 — 혼자 구울 때"
"$SB" "$A" >"$TMP/a0.log" 2>&1; t "A 단독 렌더 성공" "$?" "0"
cp "$A/storyboard.png" "$TMP/base-a.png" 2>/dev/null
"$SB" "$B" >"$TMP/b0.log" 2>&1; t "B 단독 렌더 성공" "$?" "0"
cp "$B/storyboard.png" "$TMP/base-b.png" 2>/dev/null
t "A 장면은 빨강" "$(tint "$TMP/base-a.png")" "빨강"
t "B 장면은 파랑" "$(tint "$TMP/base-b.png")" "파랑"

# 🔴 잣대 자체를 먼저 검증한다. 웹폰트 노이즈가 문턱을 넘도록 커지면 이 줄이 먼저 깨져서,
#    아래 판정이 «조용히 다 통과» 하는 일을 막는다.
"$SB" "$A" >"$TMP/a1.log" 2>&1
t "같은 대본을 다시 구우면 자기편으로 읽힌다" \
  "$(whose "$A/storyboard.png" "$TMP/base-a.png" "$TMP/base-b.png")" "자기편"

echo "▶ 동시에 구울 때 — 각자 자기 편이 나오는가"
rm -f "$A/storyboard.png" "$B/storyboard.png"
( "$SB" "$A" >"$TMP/a.log" 2>&1; echo $? >"$TMP/a.rc" ) & PA=$!
( "$SB" "$B" >"$TMP/b.log" 2>&1; echo $? >"$TMP/b.rc" ) & PB=$!
wait "$PA" "$PB"

t "A 동시 렌더 성공" "$(cat "$TMP/a.rc" 2>/dev/null)" "0"
t "B 동시 렌더 성공" "$(cat "$TMP/b.rc" 2>/dev/null)" "0"
t "A 는 A 로 나온다" "$(whose "$A/storyboard.png" "$TMP/base-a.png" "$TMP/base-b.png")" "자기편"
t "B 는 B 로 나온다" "$(whose "$B/storyboard.png" "$TMP/base-b.png" "$TMP/base-a.png")" "자기편"
t "A 장면이 B 그림으로 바뀌지 않았다" "$(tint "$A/storyboard.png")" "빨강"
t "B 장면이 A 그림으로 바뀌지 않았다" "$(tint "$B/storyboard.png")" "파랑"

echo "▶ 실행이 끝나면 자기 흔적만 지웠는가"
# 이 실행의 «방»만 본다 (`_sb-<PID>`). `brand/_sb.json` 같은 옛 고정 이름 잔재는 git 이
# 추적하고 있어서 여기 섞이면 내 스크립트 탓이 아닌 걸로 이 줄이 붉어진다.
t "brand/ 에 이번 실행의 방이 남지 않았다" \
  "$(ls brand 2>/dev/null | grep -cE '^_(sb|rf)-[0-9]+$')" "0"
# /tmp 잔여물은 **전역**이라 남의 세션 것과 구분이 안 된다 — 대신 소스에서 고정 이름을 막는다.
# 누가 다시 공유 이름으로 되돌리면 동시 렌더를 안 돌려도 여기서 걸린다.
# 주석은 뺀다 — 스크립트 머리말이 옛 이름을 **사고 기록으로** 인용하고 있고, 그건 지우면 안 된다.
t "공유 자원에 고정 이름이 남아 있지 않다" \
  "$(grep -vE '^[[:space:]]*#' "$SB" \
     | grep -cE '^PORT=[0-9]+|/tmp/lt-sb($|[^-])|/tmp/lt-srv\.log|pgrep')" "0"

if [ "$FAIL" = "0" ]; then echo "✅ 전부 통과"; else echo "❌ 실패 있음"; fi
exit "$FAIL"
