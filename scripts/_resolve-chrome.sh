#!/usr/bin/env bash
# 렌더용 크롬 실행 파일 하나를 찍는다 — 맥(Google Chrome) → 리눅스 원격 세션(Playwright 크로미움) 순.
# 왜: 렌더 스크립트 다섯 개가 맥 경로를 하드코딩해서 폰(원격 세션)에서는 스토리보드·프레임을 못 구웠다
#     (2026-09-13 실측). `CHROME` 환경변수가 있으면 그게 이긴다.
set -u
for c in "${CHROME:-}" \
         "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
         /opt/pw-browsers/chromium /usr/bin/chromium /usr/bin/chromium-browser /usr/bin/google-chrome; do
  [ -n "$c" ] && [ -x "$c" ] && { printf '%s' "$c"; exit 0; }
done
echo "❌ 크롬을 못 찾았습니다 — CHROME=<실행 파일> 로 알려 주세요" >&2
exit 1
