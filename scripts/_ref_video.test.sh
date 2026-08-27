#!/usr/bin/env bash
# _ref_video.py 동작 검증 (이 저장소엔 테스트 프레임워크가 없다 — 실행 기반 검증)
#
# 🔴 왜 있나 (2026-08-27). `fetch-ref.sh` 가 고정 이름 `source.mp4` 를 버리고
#    `<shortcode>.mp4` 로 저장하게 바뀌었는데, **읽는 쪽 둘이 옛 이름을 박아 두고**
#    있었다. 그대로 뒀으면 새로 받은 레퍼런스마다 «영상 레퍼런스에만 쓴다»로 죽는다 —
#    원인은 이름 규칙인데 메시지는 «네 입력이 캐러셀이다»라고 말한다(§9 의 그 모양).
#    이름 규칙이 둘인 동안은 **한 곳에서만 알아야** 하고, 그 한 곳을 여기서 잰다.
set -uo pipefail
cd "$(dirname "$0")/.."
FAIL=0

PY=""
for _c in "$(command -v python3)" ~/opt/*conda*/bin/python3 ~/*conda*/bin/python3 \
          /opt/*conda*/bin/python3 /opt/homebrew/bin/python3 /usr/local/bin/python3; do
  [ -x "$_c" ] && PY="$_c" && break
done
[ -n "$PY" ] || { echo "❌ python3 을 못 찾았다 — 테스트를 돌릴 수 없습니다"; exit 1; }

echo "▶ _ref_video.py"
OUT="$("$PY" - <<'PY'
import pathlib, sys, tempfile
sys.path.insert(0, "scripts")
from _ref_video import ref_video, missing_msg
t = pathlib.Path(tempfile.mkdtemp())
def mk(name, *files):
    d = t / name; d.mkdir()
    for f in files: (d / f).write_bytes(b"x")
    return d
cases = [
    ("새 이름만",          mk("Da483rLoa61", "Da483rLoa61.mp4"),                "Da483rLoa61.mp4"),
    ("옛 이름만(재고 호환)", mk("CzBOQcOJYGk", "source.mp4"),                     "source.mp4"),
    ("둘 다면 새 이름",     mk("DQ6YkRRD0Ce", "DQ6YkRRD0Ce.mp4", "source.mp4"),  "DQ6YkRRD0Ce.mp4"),
    ("엉뚱한 이름 하나뿐",   mk("RefPost0002", "clip.mp4"),                       "clip.mp4"),
    ("캐러셀엔 영상이 없다",  mk("DZHpHlDTBbD", "01.jpg", "meta.json"),            None),
    ("mp4 둘이면 안 고른다", mk("RefPost0010", "a.mp4", "b.mp4"),                 None),
]
bad = 0
for label, d, want in cases:
    g = ref_video(d)
    g = g.name if g else None
    ok = g == want
    bad += (not ok)
    print(("  ✓ " if ok else "  ✗ ") + label + f" → {g}" + ("" if ok else f" (기대 {want})"))
# 🔴 못 찾았을 때 **원인을 바로 말해야** 한다 — 옛 사고가 엉뚱한 원인을 댔다
m = missing_msg(t / "DZHpHlDTBbD")
for needle in ("DZHpHlDTBbD.mp4", "source.mp4", "fetch-ref.sh"):
    ok = needle in m
    bad += (not ok)
    print(("  ✓ " if ok else "  ✗ ") + f"안내에 «{needle}» 가 있다")
sys.exit(1 if bad else 0)
PY
)"
echo "$OUT"
echo "$OUT" | grep -q "✗" && FAIL=1

# 🔴 읽는 쪽이 옛 이름을 다시 박지 않았나 — 이 검사가 이 테스트의 진짜 이유다
for f in scripts/ref-transcript.py scripts/ref-beats.py; do
  if grep -q '"source\.mp4"' "$f"; then
    echo "  ✗ $f 에 고정 이름 «source.mp4» 가 다시 박혔다 — _ref_video.ref_video() 를 쓰세요"; FAIL=1
  else
    echo "  ✓ $f 는 고정 이름을 안 박는다"
  fi
done

[ $FAIL -eq 0 ] && echo "✅ _ref_video.py 통과" || echo "❌ _ref_video.py 실패"
exit $FAIL
