# R2 산출물 — 2026-10-02-저리가 (git 이 못 담는 것)

> 🔴 `output/**/*.png`·`*.mp3` 는 gitignore 다. 이 편은 **원격 컨테이너에서 태어났으므로**
> 다른 체크아웃이 fetch 해도 그림·음성이 빈 폴더다 (CLAUDE.md §커밋 위생 8).
> 다시 구우면 $X 가 또 나가고 **음성 테이크가 리롤된다** — 사장님이 확정한 6.00 글자/초
> 테이크가 바뀐다. 그래서 R2 로 넘긴다.

## 맥에서 받는 법 — 레포 루트에서 한 줄

```bash
D=output/drafts/2026-10-02-저리가; mkdir -p $D/scenes $D/voice
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/cut1-483d8fc3.png" -o "$D/scenes/cut1.png"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/cut2-5598194b.png" -o "$D/scenes/cut2.png"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/cut3-7b82feff.png" -o "$D/scenes/cut3.png"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/cut4-bc2542a0.png" -o "$D/scenes/cut4.png"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-1-0-78afdc64.mp3" -o "$D/voice/v-1-0.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-2-0-980a5007.mp3" -o "$D/voice/v-2-0.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-2-1-ab3f20dc.mp3" -o "$D/voice/v-2-1.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-3-0-c4b2cdb9.mp3" -o "$D/voice/v-3-0.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-3-1-a4ee2bc5.mp3" -o "$D/voice/v-3-1.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-4-0-f9930a18.mp3" -o "$D/voice/v-4-0.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-4-1-e9826105.mp3" -o "$D/voice/v-4-1.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-5-0-0c599779.mp3" -o "$D/voice/v-5-0.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-5-1-5a0ddef1.mp3" -o "$D/voice/v-5-1.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-6-0-49e304ca.mp3" -o "$D/voice/v-6-0.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-6-1-ec08571a.mp3" -o "$D/voice/v-6-1.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-7-0-7a62907b.mp3" -o "$D/voice/v-7-0.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/v-7-1-934740b2.mp3" -o "$D/voice/v-7-1.mp3"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/_onetake-1child-633c967d.wav" -o "$D/voice/_onetake-1child.wav"
curl -fsSL "https://pub-78ff13b259aa493f9521e5918d142d1f.r2.dev/2026-10-02-%EC%A0%80%EB%A6%AC%EA%B0%80/_onetake-2teacher-5d484772.wav" -o "$D/voice/_onetake-2teacher.wav"
```

받은 뒤 확인: `ls $D/scenes/*.png $D/voice/*.mp3` → 그림 4 · 음성 13 · 원테이크 2
