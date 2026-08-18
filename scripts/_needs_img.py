"""🔴 **이 기계에는 파이썬이 여럿이고 PIL/numpy 는 그중 하나에만 있다.**

2026-08-19 하루에 **네 번** 걸렸다 — 그림 생성 · 픽셀 게이트 · 장면 게이트 · BGM.
전부 「ModuleNotFoundError」로 죽었고, 그때마다 사람이 인터프리터를 바꿔 다시 쳤다.

왜 위험한가: **게이트가 «안 돈 것»과 «통과한 것»은 로그로 구분이 안 간다.**
파이프라인에서 이런 스크립트가 조용히 죽으면 다음 단계가 그냥 진행된다.

그래서 사람에게 `pip install` 을 시키는 대신 **가진 인터프리터를 찾아 자신을 다시 실행한다.**

쓰는 법 — numpy/PIL 을 import 하기 **전에** 맨 위에서:

    import _needs_img  # noqa: F401
"""
import glob
import os
import subprocess
import sys


def _ok(py):
    return subprocess.run([py, "-c", "import numpy, PIL"], capture_output=True).returncode == 0


def _ensure():
    try:
        import numpy, PIL  # noqa: F401
        return
    except ImportError:
        pass
    if os.environ.get("_LT_REEXEC") == "1":
        sys.exit("❌ Pillow/numpy 를 가진 파이썬을 못 찾았습니다: pip install pillow numpy")
    cands = [q for pat in ("~/*conda*/bin/python3", "~/opt/*conda*/bin/python3",
                           "/opt/*conda*/bin/python3")
             for q in sorted(glob.glob(os.path.expanduser(pat)))]
    cands += ["/opt/homebrew/bin/python3", "/usr/local/bin/python3"]
    for py in cands:
        if not os.path.exists(py) or os.path.realpath(py) == os.path.realpath(sys.executable):
            continue
        if not _ok(py):
            continue
        print(f"· PIL/numpy 가 없어 {py} 로 다시 실행합니다", file=sys.stderr)
        sys.exit(subprocess.run([py] + sys.argv, env=dict(os.environ, _LT_REEXEC="1")).returncode)
    sys.exit("❌ Pillow/numpy 를 가진 파이썬을 못 찾았습니다: pip install pillow numpy")


_ensure()
