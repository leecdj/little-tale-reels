#!/usr/bin/env python3
"""higgsfield CLI 출력에서 결과 mp4 URL 을 뽑는다.

🔴 왜 별도 파일인가: bash 3.2 (macOS 기본)는 `$( ... <<'EOF' ... )` 안의 아포스트로피를
   따옴표 시작으로 오독해 닫는 `)` 를 못 찾는다. 파이썬 조각에 `'` 가 하나만 있어도
   스크립트 전체가 «unexpected EOF» 로 죽는다 — 2026-08-27 에 두 번 밟았다.
   명령치환 안에 heredoc 을 두지 않는 게 답이고, 그러려면 파일이어야 한다.

🔴 CLI 출력 형태가 버전마다 다르다 (줄단위 JSON · 통짜 JSON · 사람용 텍스트).
   셋 다 받아서 마지막 mp4 URL 을 낸다. 못 찾으면 빈 줄을 내고 부르는 쪽이 실패시킨다.

사용법:  higgsfield ... --json | _hf-result-url.py
"""
import json
import re
import sys

urls = []


def walk(o):
    if isinstance(o, dict):
        for v in o.values():
            walk(v)
    elif isinstance(o, list):
        for v in o:
            walk(v)
    elif isinstance(o, str) and o.startswith("http") and ".mp4" in o:
        urls.append(o)


raw = sys.stdin.read()

for line in raw.splitlines():
    line = line.strip()
    if line[:1] in ("{", "["):
        try:
            walk(json.loads(line))
        except ValueError:
            pass

if not urls:
    try:
        walk(json.loads(raw))
    except ValueError:
        pass

if not urls:
    urls = re.findall(r'https?://[^\s"\'<>]+\.mp4[^\s"\'<>]*', raw)

print(urls[-1] if urls else "")
