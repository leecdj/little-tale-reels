#!/usr/bin/env python3
"""렌더 뷰 사본의 언어를 대본에 맞춘다.

🔴 **공유 템플릿을 안 고친다.** render-reel-frames.sh 가 템플릿을 brand/$RUN/_rfview.html
   로 복사하므로, 그 사본만 고치면 원본은 그대로다 (CLAUDE.md §2 — 다른 세션이
   템플릿을 만지고 있다).
"""
import json, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import _locale_loader as _locale                           # noqa: E402

view, sb_path = sys.argv[1], sys.argv[2]
lang = _locale.resolve(json.load(open(sb_path, encoding="utf-8")).get("meta"))
if lang == "ko":
    sys.exit(0)                                            # 회귀 0 — 한국어는 손대지 않는다
html = open(view, encoding="utf-8").read()
assert '<html lang="ko">' in html, "템플릿의 lang 앵커를 못 찾았다"
html = html.replace('<html lang="ko">', f'<html lang="{lang}">', 1)
link = f'<link rel="stylesheet" href="../reel-frame-{lang}.css">'
anchor = '<link rel="stylesheet" href="../reel-frame.css">'
assert anchor in html, "reel-frame.css 링크 앵커를 못 찾았다"
html = html.replace(anchor, anchor + "\n" + link, 1)       # 뒤에 얹어 덮어쓰게 한다
open(view, "w", encoding="utf-8").write(html)
print(f"✓ 뷰 언어 {lang}")
