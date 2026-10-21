#!/usr/bin/env bash
# `gen-say-clips.py` 짝 시험 — **자르는 자리를 재는가** (ADR-0725)
#
# 🔴 왜 생겼나 (2026-10-21). 사장님이 완성본을 보고 두 번 잡으셨다:
#      「그런말하면과 못써 사이에 너무 공백이 길다」(EP.36 컷2)
#      「첫클립에서 왜 나만혼내 다음 그다음 클립까지 너무 공백이 길다」(EP.37 컷1)
#    둘 다 **돌아온 클립 안**의 쉼이라 ADR-0662 D3(「안쪽은 손 안 댐」)이 막고 있었다.
#    사장님 판정은 「그냥 자르면 되잖아」였고 ADR-0725 가 그 두 칸을 열었다.
#
# 🔴 이 시험이 보는 것은 **산수 하나**다 — `_keep_spans` 가 어디를 남기나.
#    ffmpeg 을 돌리지 않는다: 자르는 «자리»가 틀리면 영상이 틀리고, 자리가 맞으면
#    이어 붙이는 쪽은 ffmpeg 의 일이다. 자리를 재는 것이 우리 몫이다.
#    🔺 칸이 없으면 **통짜 하나**여야 한다 — 그게 재고 51편이 한 프레임도 안 바뀐다는 뜻이다.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
fail=0
ok()  { printf '  ✓ %s\n' "$1"; }
bad() { printf '  ❌ %s\n' "$1"; fail=1; }

run() {   # run <trim_pause|none> → "x,y x,y …"
  python3 - "$1" <<'PY'
import importlib.util, sys, pathlib
spec = importlib.util.spec_from_file_location("_g", pathlib.Path("scripts/gen-say-clips.py"))
g = importlib.util.module_from_spec(spec)
# 모듈을 통째로 실행하면 higgsfield 를 찾는다 — 함수 하나만 떼어 온다.
src = pathlib.Path("scripts/gen-say-clips.py").read_text(encoding="utf-8")
i = src.index("def _keep_spans"); j = src.index("\ndef conform", i)
ns = {}
exec(compile(src[i:j], "_keep_spans", "exec"), ns)
tp = None if sys.argv[1] == "none" else float(sys.argv[1])
# EP.36 컷2 실측: 말 0.16~1.06 · 쉼 0.22초 · 말 1.28~2.04 · 전체 2.43
spans = [(0.16, 1.06), (1.28, 2.04)]
print(" ".join(f"{x:.2f},{y:.2f}" for x, y in ns["_keep_spans"](spans, 0.04, 2.19, tp)))
PY
}

echo "▶ 칸이 없으면 통짜 하나 (재고 불변)"
got="$(run none)"
[ "$got" = "0.04,2.19" ] && ok "통짜 — $got" || bad "통짜여야 한다 — $got"

echo "▶ 쉼보다 큰 값을 주면 아무것도 안 들어낸다"
got="$(run 0.40)"
[ "$got" = "0.04,2.19" ] && ok "0.22초 쉼 < 0.40 → 그대로 — $got" || bad "안 잘라야 한다 — $got"

echo "▶ 쉼을 0.08 초로 줄이면 한가운데 0.14 초가 빠진다"
got="$(run 0.08)"
[ "$got" = "0.04,1.10 1.24,2.19" ] && ok "두 토막 — $got" || bad "0.04,1.10 1.24,2.19 여야 한다 — $got"
# 0.22 − 0.08 = 0.14 초가 사라진다. 남는 길이로 한 번 더 확인한다(산수가 뒤집히면 여기서 터진다).
left="$(python3 -c "
xs='''$got'''.split()
print(round(sum(float(b)-float(a) for a,b in (p.split(',') for p in xs)), 2))")"
[ "$left" = "2.01" ] && ok "남는 길이 2.01초 (= 2.15 − 0.14)" || bad "2.01 이어야 한다 — $left"

echo "▶ 창 밖(b 뒤)의 쉼은 안 센다"
got="$(run 0.08)"
case "$got" in *2.19) ok "끝은 언제나 b" ;; *) bad "끝이 b 가 아니다 — $got" ;; esac

echo
[ "$fail" = 0 ] && echo "✅ gen-say-clips 짝 시험 통과" || echo "❌ 실패"
exit "$fail"
