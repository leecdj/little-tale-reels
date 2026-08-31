# 탐침 — Kling duration 이 실물로 나오는가 (2026-08-28)

**방법:** `higgsfield generate create kling3_0` 로 `output/drafts/2026-08-18-깜깜한방/scenes/cut1-a.png` →
`cut1.png` 스타트/엔드 이미지, `--duration 3 --aspect-ratio 9:16 --mode pro --sound off` 로 클립 1개를
실제로 굽고, 결과 mp4 를 다운받아 `ffprobe` 로 길이·치수를 직접 쟀다. 잔액은 생성 전후
`higgsfield account status` 로 비교했다.

| 무엇 | 기대 | 실측 |
|---|---|---|
| 요청 duration | 3 | 3 |
| 산출 길이 | 3.0~3.1초 | **3.041667초** |
| 치수 | 1076x1924 | **1076x1924** |
| 견적 | 5.25cr | (별도 견적 API 호출 안 함 — 아래 참고) |
| 잔액(생성 전) | — | 4.73cr |
| 잔액(생성 후) | — | 0.23cr |
| 실청구 | 4.5크레딧 | **4.50크레딧** |

**결론: 통과.**

`--duration 3` 이 요청한 대로 정수초 클립을 실물로 만들어냈다 — 5초 고정이 아니었다.
응답 JSON 의 `params.duration` 도 `3` 으로 echo 되었고(무시되거나 서버가 반올림한 흔적 없음),
`status: "completed"` 로 정상 종료됐다. 실청구 4.50크레딧은 Task 1 브리핑이 가정한
「견적 5.25cr × 0.857 ≈ 4.5cr」가설과 정확히 일치한다(견적 API 를 별도로 호출하지 않았지만,
실청구 값 자체가 가설이 맞다는 강한 근거다).

**Task 4 로 넘기는 결론:** `CLIP_MIN`/`CLIP_MAX` 설계는 «정수초 duration 이 실물로 반영된다」는
전제 위에 그대로 서도 된다. 사다리를 5초 고정 2단으로 축소할 필요가 없다.

**원본 증거:**
- CLI 응답: `id: 79398045-b1c3-4752-bf88-365d4c599689`, `job_type: kling3_0`,
  `result_url: https://d8j0ntlcm91z4.cloudfront.net/user_39lN9C4bcbljMXZBPjNbuM3jq6c/hf_20260828_121602_79398045-b1c3-4752-bf88-365d4c599689.mp4`
- `ffprobe -show_entries format=duration` → `3.041667`
- `ffprobe -show_entries stream=width,height` → `1076x1924`
- 다운로드본은 `/tmp` 임시 파일이었고 검증 후 정리했다(레포에 커밋 안 함).
