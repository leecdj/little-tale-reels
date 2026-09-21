#!/usr/bin/env python3
"""storyboard.json 의 diff 가 «빌드에 닿나» — premerge-check ⓖ 가 부른다 (ADR-0472).

    python3 scripts/_sb_build_diff.py <base-ref> <경로>
    종료 0 = **빌드 입력이 아니다**(연구 메타만 바뀌었다) · 1 = 빌드 입력이다

🔴 **왜 «연구 메타»만 빼나**: `meta.research` 는 컷에 `rcard` 가 있을 때만 화면이 된다.
   `rcard` 컷이 없는 편에 연구를 적는 것은 **캡션이 지는 연구**이고(ADR-0093 · R1 의 설계),
   그 경우 렌더되는 것이 하나도 없다. `meta.captionResearch` 는 애초에 캡션 전용이다.
🔴 **fail-closed 다.** 둘을 뺀 나머지가 **글자 하나라도** 다르면 빌드 입력으로 본다.
   읽기 실패·파싱 실패도 빌드 입력으로 본다 — 모르면 게이트를 켠다.
🔴 `rcard` 컷이 **하나라도 있으면** 연구 메타도 빌드 입력이다(화면에 나가므로).
"""
import json, subprocess, sys


def _strip(d):
    m = dict((d or {}).get("meta") or {})
    m.pop("research", None)
    m.pop("captionResearch", None)
    out = dict(d or {})
    out["meta"] = m
    return out


def main() -> int:
    if len(sys.argv) != 3:
        return 1
    base, path = sys.argv[1], sys.argv[2]
    try:
        old = subprocess.run(["git", "show", f"{base}:{path}"],
                             capture_output=True, check=True).stdout.decode("utf-8")
        new = open(path, encoding="utf-8").read()
        o, n = json.loads(old), json.loads(new)
    except (subprocess.CalledProcessError, OSError, ValueError, UnicodeDecodeError):
        return 1                      # 모르면 빌드 입력이다
    # 화면에 연구 컷이 있으면 연구 메타도 렌더된다 — 빼 주지 않는다
    for d in (o, n):
        if any((c or {}).get("rcard") for c in (d.get("cuts") or [])):
            return 1
    return 0 if _strip(o) == _strip(n) else 1


if __name__ == "__main__":
    sys.exit(main())
