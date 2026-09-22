#!/bin/bash
# 폰트 설치 (npm 레지스트리 사용 — CDN이 막힌 환경에서도 동작). cards/와 reels/ 양쪽에 fonts 링크 생성
set -e; cd "$(dirname "$0")"; mkdir -p fonts && cd fonts
npm pack pretendard@1.3.9 @fontsource/black-han-sans @fontsource/gaegu >/dev/null 2>&1
for f in *.tgz; do mkdir -p x && tar -xzf $f -C x && rm -rf "x_${f%.tgz}" && mv x/package "x_${f%.tgz}"; done; rm -rf x *.tgz; cd ..
for d in cards/ep01 cards/ep02 cards/ep03 reels; do ln -sfn "$(pwd)/fonts" $d/fonts; done
python3 -c "import playwright" 2>/dev/null || pip install playwright --break-system-packages
which ffmpeg >/dev/null || echo "ffmpeg 설치 필요"
echo "setup 완료. 새 회차 카드 폴더를 만들면: ln -sfn \$(pwd)/fonts cards/epNN/fonts"
