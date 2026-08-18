#!/usr/bin/env bash
# 🔴 **이 기계에는 파이썬이 여럿이고 PIL 은 그중 하나에만 있다** (2026-08-19 · 하루에 세 번 걸렸다).
#    기본 python3 에 PIL 이 없어서 그림 생성·픽셀 게이트가 「No module named 'PIL'」로 죽었다.
#    게이트가 안 돌면 «통과»가 아니라 «안 본 것»인데 로그만 보면 구분이 안 간다.
#    사람에게 pip install 을 시키는 대신 **가진 인터프리터를 찾는다.**
#    쓰는 법:  . "$(dirname "$0")/_resolve-py.sh"   → $PY 에 «PIL 있는 python3» 이 담긴다
_lt_resolve_py() {
  for c in python3 ~/*conda*/bin/python3 ~/opt/*conda*/bin/python3 \
           /opt/*conda*/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
    for p in $c; do
      command -v "$p" >/dev/null 2>&1 || [ -x "$p" ] || continue
      "$p" -c 'import numpy, PIL' >/dev/null 2>&1 && { printf '%s' "$p"; return 0; }
    done
  done
  echo "❌ Pillow/numpy 를 가진 파이썬을 못 찾았습니다: pip install pillow numpy" >&2
  return 1
}
PY="$(_lt_resolve_py)" || exit 1
