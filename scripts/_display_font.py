#!/usr/bin/env python3
"""표시 폰트(Jua)가 그릴 수 있는 글자 — 순수 파이썬 cmap 리더.

🔴 왜 여기 있나 (2026-08-27 사용자 「이거 왜 중간에 폰트가 바껴, 지난번에도 이런 실수
   했던데, 앞으로 절대 이런 실수 하지 않도록 다음 세션 새로운 세션에서도」).
   브라우저는 글리프가 없으면 **에러를 내지 않고 다른 폰트로 바꿔 그린다.** 한 줄 안에서
   서체가 갈리는데 렌더는 성공이고 게이트도 통과한다 — 이 레포가 §9 라고 부르는 자리다.
   실측: `2026-08-25-울컥하는순간` 컷13 자막에 «»(U+00AB·U+00BB)가 들어 있고 Jua 에
   그 글리프가 없다. 그 편은 이미 그렇게 나갔다.

🔴 **의존성을 안 쓴다.** `check-storyboard.py` 는 맨 python3 로 도는데 거기엔 PIL 도
   fontTools 도 없다. 「있으면 재고 없으면 넘어가는」 검사는 환경 따라 판정이 갈린다 —
   그래서 cmap(format 4·12)을 struct 로 직접 읽는다. 60줄이면 된다.
"""
import os
import struct

# 🔴 폰트는 레포 안(`brand/fonts/Jua-Regular.ttf`)이 먼저다 (2026-09-13). 맥 홈 경로만 보면
#    원격 세션에서 `supported()` 가 None 을 내고 S68 이 **조용히 통과**했다(시험 두 건이 그렇게 빨갰다).
_REPO_FONT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "brand", "fonts", "Jua-Regular.ttf")
FONT = os.environ.get("LT_DISPLAY_FONT") or (
    _REPO_FONT if os.path.exists(_REPO_FONT) else os.path.expanduser("~/Library/Fonts/Jua-Regular.ttf"))
_CACHE = {}


def _tables(d):
    n = struct.unpack(">H", d[4:6])[0]
    out = {}
    for i in range(n):
        tag, _, off, ln = struct.unpack(">4sIII", d[12 + 16 * i:28 + 16 * i])
        out[tag] = (off, ln)
    return out


def supported(path=FONT):
    """그 폰트가 그릴 수 있는 코드포인트 집합. 폰트를 못 읽으면 None."""
    if path in _CACHE:
        return _CACHE[path]
    try:
        with open(path, "rb") as f:
            d = f.read()
        off = _tables(d)[b"cmap"][0]
    except (OSError, KeyError, struct.error):
        _CACHE[path] = None
        return None
    cnt = struct.unpack(">H", d[off + 2:off + 4])[0]
    best = None
    for i in range(cnt):
        pid, eid, so = struct.unpack(">HHI", d[off + 4 + 8 * i:off + 12 + 8 * i])
        if (pid, eid) in ((3, 10), (0, 4), (3, 1), (0, 3)):
            best = off + so
            if (pid, eid) in ((3, 10), (0, 4)):
                break
    if best is None:
        _CACHE[path] = None
        return None
    chars = set()
    fmt = struct.unpack(">H", d[best:best + 2])[0]
    if fmt == 4:
        seg2 = struct.unpack(">H", d[best + 6:best + 8])[0]
        endo = best + 14
        starto = endo + seg2 + 2
        for s in range(seg2 // 2):
            end = struct.unpack(">H", d[endo + 2 * s:endo + 2 * s + 2])[0]
            sta = struct.unpack(">H", d[starto + 2 * s:starto + 2 * s + 2])[0]
            if sta == 0xFFFF:
                continue
            chars.update(range(sta, min(end, 0xFFFE) + 1))
    elif fmt == 12:
        ng = struct.unpack(">I", d[best + 12:best + 16])[0]
        for g in range(ng):
            s0, e0, _ = struct.unpack(">III", d[best + 16 + 12 * g:best + 28 + 12 * g])
            chars.update(range(s0, e0 + 1))
    _CACHE[path] = chars or None
    return _CACHE[path]


def missing(text, path=FONT):
    """이 글에서 폰트가 못 그리는 글자들 (중복 없이, 나온 순서대로)."""
    cs = supported(path)
    if not cs:
        return []
    out, seen = [], set()
    for ch in str(text or ""):
        if ch.isspace() or ch in seen:
            continue
        if ord(ch) not in cs:
            seen.add(ch)
            out.append(ch)
    return out
