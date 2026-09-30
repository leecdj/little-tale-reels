#!/usr/bin/env bash
# check-voice-align.py 의 **숫자 정규화** 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반)
#
# 🔴 왜 생겼나 (2026-08-29 · ADR-0137): 이 파일에 테스트가 0건이었다. 그 사이 `norm()` 의
#    «숫자를 한자어 한 갈래로만 편다»가 감도를 **뒤집어** 놓았다 — 틀리게 읽힌 「삼 살」은
#    자막 「3살」과 1.00 으로 겹쳐 통과하고, 바르게 읽힌 「여섯 살」은 「6살」과 0.84 로 깎였다.
#    사용자가 완성본을 듣고서야 잡았다.
#
# 🔴 **API 를 안 부른다.** 여기서 재는 건 전사문과 자막을 견주는 «자» 하나다 —
#    STT 호출은 비결정적이라 테스트에 넣으면 실패가 코드 탓인지 모델 탓인지 못 가른다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0

t() { if echo "$2" | grep -qE "$3"; then echo "  ✓ $1"; else echo "  ✗ $1 — 받음: '$2'"; FAIL=1; fi; }

# sim <자막> <들림> → 소수 둘째 자리 유사도
sim() { python3 - "$1" "$2" <<'PY'
import importlib.util as u, sys
s = u.spec_from_file_location("va", "scripts/check-voice-align.py")
m = u.module_from_spec(s); s.loader.exec_module(m)
print(f"{m.similarity(sys.argv[1], sys.argv[2]):.2f}")
PY
}
kn() { python3 - "$@" <<'PY'
import importlib.util as u, sys
s = u.spec_from_file_location("kn", "scripts/_korean_num.py")
m = u.module_from_spec(s); s.loader.exec_module(m)
print(eval(sys.argv[1], {"kn": m, "__builtins__": {}}))
PY
}

echo "▶ _korean_num — 수사 표는 여기 하나뿐이다"
t "한자어 3 → 삼"        "$(kn 'kn.sino(3)')"    "^삼$"
t "한자어 268 → 이백육십팔" "$(kn 'kn.sino(268)')" "^이백육십팔$"
t "고유어 3 → 세"        "$(kn 'kn.native(3)')"  "^세$"
t "고유어 16 → 열여섯"    "$(kn 'kn.native(16)')" "^열여섯$"
t "고유어 20 → 스무"      "$(kn 'kn.native(20)')" "^스무$"
t "고유어 21 → 스물한 (스무가 아니다)" "$(kn 'kn.native(21)')" "^스물한$"
t "100 이상은 고유어가 없다" "$(kn 'kn.native(100)')" "^None$"
t "「3살」은 고유어 자리다"   "$(kn "kn.hits('3살')")" "세 살"
t "「3세」는 한자어 자리다 (안 잡는다)" "$(kn "kn.hits('3세')")" "^\[\]$"

echo "▶ 숫자는 «두 읽기»를 다 받는다 (오탐 제거)"
t "「1위는」 ~ 「일위는」"           "$(sim '1위는' '일위는')"                       "^1\.00$"
t "「268명」 ~ 「이백육십팔 명」"     "$(sim '268명을' '이백육십팔 명을')"            "^1\.00$"
# 🔴 여기가 2026-08-29 에 뒤집혀 있던 자리다 — 바르게 읽힌 쪽이 깎이고 있었다 (0.84)
t "「6살」 ~ 「여섯 살」 (옛날 0.84)"  "$(sim '6살 아이들을 엄마와' '여섯 살 아이들을 엄마와')" "^1\.00$"
t "「1시간」 ~ 「한 시간」"           "$(sim '1시간 떨어뜨려 봤어요' '한 시간 떨어뜨려 봤어요')" "^1\.00$"
t "자막이 풀어 써 있어도 STT 가 숫자로 적으면 받는다" \
  "$(sim '세 살 아이 열여섯 명에게' '3살 아이 16명에게')"                         "^1\.00$"

echo "▶ 이 검사가 **못 하는 것** — 알고 비워 둔 자리 (S71 이 원천에서 막는다)"
# 🔴 이 두 줄은 «버그»가 아니라 **경계선**이다. 숫자는 두 가지로 읽히므로 «어느 쪽으로
#    읽혔나»는 자막과 전사문을 견줘서는 알 수 없다. 여기를 «고치려» 들면 반대쪽(바르게
#    읽힌 음성)이 하드 실패로 나간다 — 2026-08-22 에 「1위는」으로 이미 겪었다.
t "틀린 읽기도 통과한다 (자막에 숫자가 있으면)"  "$(sim '3살 아이' '삼 살 아이')" "^1\.00$"
t "바른 읽기도 통과한다 (같은 값이어야 한다)"    "$(sim '3살 아이' '세 살 아이')" "^1\.00$"
# 🔴 재고 폴더를 읽지 않는다 — 그 대본은 고쳐지는 물건이라 테스트가 내용에 매달리면 썩는다.
#    여기서 지킬 계약은 하나다: **표가 두 곳에 있지 않다.**
t "그래서 자막에 숫자를 못 쓰게 한다 (S71 이 있다)" \
  "$(grep -c 'S71' scripts/check-storyboard.py)" "^[1-9]"
t "S71 과 이 검사가 **같은 표**를 쓴다" \
  "$(grep -l '_korean_num' scripts/check-storyboard.py scripts/check-voice-align.py | wc -l | tr -d ' ')" "^2$"

echo "▶ 숫자가 아닌 자리는 안 건드린다 (회귀)"
t "STT 오인식은 그대로 낮다"  "$(sim '보이거든요' '보이셨더냐')"     "^0\.[0-4]"
t "다른 문장은 그대로 낮다"    "$(sim '백 번은 읽은 책이라' '어휘가 안 늘까 봐 걱정했어요')" "^0\.[0-3]"
t "같은 문장은 1.00"          "$(sim '백 번은 읽은 책이라' '백 번은 읽은 책이라')" "^1\.00$"
t "소수점은 한 뭉치로 안 쪼갠다" "$(sim '1.2배로 늘었어' '일 점 이 배로 늘었어')" "^0\.[5-9]"

# ── 프라임 누출 (2026-09-03 · ADR-0242) ────────────────────────────────────
#    🔴 유사도로는 **구조적으로** 못 잡는 자리다 — 짧은 줄에 3글자가 붙어도 문턱 위다.
#    그래서 서명 둘을 함께 본다. 시험이 그 둘을 각각 고정한다:
#      ① 프라임 꼬리를 안 닮으면 안 잡는다   ② 떼도 안 좋아지면 안 잡는다(오인식)
leak() { python3 - "$1" "$2" <<'PY'
import importlib.util as u, sys
s = u.spec_from_file_location("va", "scripts/check-voice-align.py")
m = u.module_from_spec(s); s.loader.exec_module(m)
print(m.prime_leak(sys.argv[1], sys.argv[2], m.prime_text() or "자, 시작할게요.") or "없음")
PY
}

echo "▶ 프라임 누출"
t "굽는 쪽에서 PRIME 을 가져온다 (베낀 게 아니다)" \
  "$(python3 -c "
import importlib.util as u
s=u.spec_from_file_location('va','scripts/check-voice-align.py')
m=u.module_from_spec(s); s.loader.exec_module(m)
print(repr(m.prime_text()))")" "시작할게요"
t "실측 그대로의 누출을 잡는다" \
  "$(leak '"오늘 진짜 재밌었어!"' '갈게요 오늘 진짜 재밌었어')" "갈게요"
t "깨끗한 줄은 안 잡는다" \
  "$(leak '오늘 진짜 재밌었어' '오늘 진짜 재밌었어')" "^없음$"
t "STT 오인식은 안 잡는다 (떼도 안 좋아진다)" \
  "$(leak '취침 거부의 핵심 원인은 소외감이었어요' '퇴진 요구의 핵심 원인은 소외감이었어요')" "^없음$"
t "자막이 원래 그렇게 시작하면 안 잡는다" \
  "$(leak '할게요 라고 말했어요' '할게요 라고 말했어요')" "^없음$"

# ── 원장 정렬 (2026-09-23) ──────────────────────────────────────────────────
#    🔴 「이럴 땐, 이 한마디」가 `say` 로 들어오자 정렬이 **ValueError 로 터졌다.**
#       판정이 아니라 크래시라 ship-check 가 편 8개를 막았는데 화면엔 ❌ 한 줄도 없었다.
#       «컷-줄»이 아닌 id 도 받아서 **뒤로** 보내야 한다(그 줄도 검사는 받는다).
echo "▶ 원장에 «컷-줄» 아닌 id 가 섞여도 안 터진다"
t "say 가 섞인 원장이 정렬된다 (뒤로 간다)" \
  "$(python3 -c "
import importlib.util as u
s=u.spec_from_file_location('va','scripts/check-voice-align.py')
m=u.module_from_spec(s); s.loader.exec_module(m)
print(','.join(sorted(['1-0','say','10-1','2-0'], key=m.ledger_sortkey)))")" "1-0,2-0,10-1,say"


# 🔴 **일시적 HTTP 실패가 «편의 결함»으로 읽히던 자리** (2026-09-30 실측)
#    이 검사기는 ship-check 안에서 돌고 ship-check 는 머지 게이트의 **하드**다.
#    Gemini 가 **503** 한 번을 주자 traceback 이 그대로 올라가 「ship-check 실패 1건」이
#    됐고 머지가 막혔다. 편에는 아무 문제가 없었다 — 다시 부르니 통과했다.
#    🔴 나쁜 것은 «막았다»가 아니라 **«내용 결함과 구별이 안 됐다»**는 것이다
#    (로그에 ❌ 가 한 줄도 없어서, 열어 봐도 무엇이 틀렸는지 안 보였다).
#    위 머리말 「API 를 안 부른다」는 그대로다 — 여기서도 **urlopen 을 가짜로 세운다.**
echo "▶ 429·5xx 는 물러서서 다시 묻는다"
OUT_RT="$(python3 - <<'RTPY' 2>/dev/null
import importlib.util as u, urllib.error, urllib.request, sys
sys.argv = ["check-voice-align.py"]
spec = u.spec_from_file_location("cv", "scripts/check-voice-align.py")
cv = u.module_from_spec(spec)
try: spec.loader.exec_module(cv)
except SystemExit: pass
cv._RETRY_WAITS = (0, 0, 0)          # 시험은 안 기다린다
n = {"i": 0}

def flaky(req, timeout=None):
    n["i"] += 1
    if n["i"] <= 2:
        raise urllib.error.HTTPError("u", 503, "Service Unavailable", {}, None)
    class R:
        def __enter__(self): return self
        def __exit__(self, *a): return False
        def read(self): return b'{"ok":true}'
    return R()
urllib.request.urlopen = flaky
got = cv._urlopen_retrying(urllib.request.Request("http://x"))
print("recovered=%s tries=%d" % (got.get("ok"), n["i"]))

n["i"] = 0
def dead(req, timeout=None):
    n["i"] += 1
    raise urllib.error.HTTPError("u", 503, "Service Unavailable", {}, None)
urllib.request.urlopen = dead
try:
    cv._urlopen_retrying(urllib.request.Request("http://x"))
    print("gaveup=False")
except SystemExit as e:
    print("gaveup_tries=%d" % n["i"])
    print("gaveup_msg=%s" % ("편의 결함이 아닙니다" in str(e)))
    print("gaveup_marked=%s" % str(e).startswith("❌"))

n["i"] = 0
def bad(req, timeout=None):
    n["i"] += 1
    raise urllib.error.HTTPError("u", 400, "Bad Request", {}, None)
urllib.request.urlopen = bad
try:
    cv._urlopen_retrying(urllib.request.Request("http://x"))
except urllib.error.HTTPError as e:
    print("nonretry_code=%d nonretry_tries=%d" % (e.code, n["i"]))
RTPY
)"
t "503 두 번을 넘기고 답을 받는다"        "$OUT_RT" "recovered=True tries=3"
t "계속 안 되면 세 번 만에 포기한다"      "$OUT_RT" "gaveup_tries=3"
t "«편의 결함이 아니다»라고 말한다"       "$OUT_RT" "gaveup_msg=True"
t "❌ 로 적어 ship-check 로그에 이유가 남는다" "$OUT_RT" "gaveup_marked=True"
t "400 같은 건 바로 올린다 (세 번 안 묻는다)"  "$OUT_RT" "nonretry_code=400 nonretry_tries=1"

[ $FAIL -eq 0 ] && echo "✅ 전부 통과" || { echo "❌ 실패 있음"; exit 1; }
