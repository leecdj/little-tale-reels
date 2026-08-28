#!/usr/bin/env python3
"""언어별 상수·어휘의 단일 진입점.

🔴 왜 있나 (설계 §5-3): `--lang` 플래그를 여섯 스크립트에 손으로 넘기면 언젠가
   하나가 어긋난다. 그리고 어긋나도 **안 터진다** — 영문 대본을 한국어 규칙으로
   검사하면 «실패»가 아니라 헛돈다(CLAUDE.md §9 ③).
   그래서 권위는 `storyboard.meta.lang` **하나**다.

🔴 검사기를 포크하지 않는 이유도 같다. 포크하면 규칙이 조용히 갈린다.
   규칙 본체는 공유하고 **표만** 갈아끼운다.

🔴 파일명이 `_locale.py` 가 아니라 `_locale_loader.py` 인 이유: `_locale` 은
   CPython 빌트인 C 확장 모듈 이름이다(표준 라이브러리 `locale` 모듈이 내부적으로
   쓴다 — `sys.builtin_module_names` 에 있다). `BuiltinImporter` 가 `sys.meta_path`
   에서 `PathFinder` 보다 항상 먼저 온다. `sys.path.insert(0, "scripts")` 뒤에
   `import _locale` 를 해도 **절대** `scripts/_locale.py` 를 못 찾는다 — 매번
   빌트인이 이긴다(sys.path 무관). 그 결과는 `ModuleNotFoundError` 가 아니라
   `AttributeError: module '_locale' has no attribute 'resolve'` 로, 바로 이
   레포가 §9 에서 경계하는 «안 터지고 조용히 틀리는» 자리다. 그래서 이름을
   옮겨 충돌 자체를 없앴다(실측: task-1-report.md).
"""
import importlib
import os
import sys

LANGS = ("ko", "en")
DEFAULT = "ko"          # 기존 편은 meta.lang 이 없다 — 마이그레이션 0건

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def resolve(meta, override=None):
    """meta.lang → 언어 코드. `override`(플래그)가 있으면 그게 이긴다."""
    lang = override or (meta or {}).get("lang") or DEFAULT
    if lang not in LANGS:
        raise ValueError(f"모르는 언어: {lang} (아는 것: {', '.join(LANGS)})")
    return lang


def load(lang):
    """언어별 표 모듈."""
    if lang not in LANGS:
        raise ValueError(f"모르는 언어: {lang} (아는 것: {', '.join(LANGS)})")
    return importlib.import_module(f"_locale_{lang}")


def for_storyboard(sb, override=None):
    """대본 dict 하나로 (언어코드, 표 모듈) 을 준다."""
    lang = resolve((sb or {}).get("meta"), override)
    return lang, load(lang)
