---
adr: 0025
status: superseded
date: 2026-08-18
topic: pipeline
supersedes:
superseded-by: 0029 (부분 — 릴스 발행 주체 조항만)
archived-why: superseded
archived: 2026-10-02
---

# ADR-0025: 게시 경로를 «R2 공개 URL → Buffer 큐»로 연다 — 인스타 앱 검수를 안 기다린다

## Context

만드는 쪽은 다 돌아가는데(트렌드→대본→장면→합성→캡션) **나가는 쪽이 막혀 있었다.**
원인은 우리 코드가 아니라 남의 심사다 — `publish-instagram.sh` 는 Meta 의
`instagram_business_content_publish` 권한을 요구하고, 그 앱 검수가 **2~4주**다
(`AUTOMATION.md` 준비물 4번). 그동안 릴스는 만들어놓고 폰으로 받아 손으로 올렸다.

Buffer 는 그 심사를 **이미 통과한 앱**이다. 2026-05-27 에 공개 API·MCP·CLI 를 열었고
무료 플랜에서도 열려 있다. 채널 연결과 API 키 발급만 하면 오늘 큐에 꽂을 수 있다.

걸림돌은 하나였다: **Buffer API 에는 파일 업로드 엔드포인트가 없다.** 미디어는 공개 HTTPS
직링크여야 하고, Buffer 는 예약 시점이 아니라 **발행 시점**에 그 URL 을 가지러 온다
(`EXTERNAL-FACTS.md`). 즉 presigned 같은 만료 URL 은 못 쓴다. 그런데 이 요구는
인스타 Content Publishing API 의 `PUBLIC_IMAGE_BASE` 와 **똑같다** — 호스팅을 한 번 붙이면
Buffer 경로와 인스타 직접 경로가 **같이** 풀린다.

## Decision

**로컬 산출물 → R2 공개 URL → Buffer 큐** 순서로 연다.

1. `scripts/upload-r2.py` — Cloudflare R2(S3 호환)에 올려 공개 URL 을 돌려준다.
   - 키는 `<슬러그>/<이름>-<내용해시8><확장자>` — **판본마다 URL 이 다르다.**
   - 올린 뒤 그 URL 을 **직접 열어 확인**한다. 버킷이 안 열려 있으면 업로드는 성공하고
     발행만 조용히 실패하는데, 그 실패는 하루 뒤 Buffer 큐에서야 드러난다.
2. `scripts/publish-buffer.sh` — 승인 폴더를 받아 업로드하고 `createPost` 로 큐에 넣는다.
   - 릴스는 `reel.mp4`(video 에셋), 카드뉴스는 `slide-*.png`(image 에셋 최대 10장).
   - 캡션은 `jq -Rs` 로 감싸 GraphQL 리터럴로 만든다 — 따옴표·개행·이모지가 들어간다.
   - 기본 `mode: addToQueue`, `--at` 을 주면 `customScheduled` + `dueAt`.
3. `.mcp.json` 에 Buffer 공식 MCP 서버를 등록한다 — 채널 조회·큐 확인·초안 작성을
   대화에서 한다. **미디어 업로드는 MCP 가 못 한다**(파일→URL 은 위 스크립트 몫).

**이건 «게시»가 아니라 «큐 적재»다.** 발행 버튼은 사람이 Buffer 에서 누른다 —
대외 노출물의 되돌리기 비용이 다르다(PRINCIPLES **P8**). 적재 이력은 `output/queued.log`
에 쌓고, 실제 게시 원장인 `output/posted.log` 는 **건드리지 않는다** — 한 원장에 두 뜻이
섞이면 `daily-run.sh` 의 중복 게시 방지가 어느 한쪽을 놓친다.

## Consequences

**쉬워지는 것**
- 앱 검수를 안 기다리고 오늘부터 예약 발행이 된다. 폰으로 받아 손으로 올리던 구간이 사라진다.
- 호스팅이 생겨서 `publish-instagram.sh` 의 `PUBLIC_IMAGE_BASE` 도 같은 R2 로 채워진다.
- 내용 해시 키 덕에 **재렌더가 예약본을 덮지 않는다.** 이건 이 저장소에서 이미 한 번 밟은
  종류의 사고다 — 2026-08-18 에 두 세션이 «고정 이름»을 공유해 한 편의 CTA 가 다른 편
  내용으로 나갔다(CLAUDE.md §커밋 위생 4). 같은 함정을 URL 층에서 막는다.

**어려워지는 것 · 비용**
- 의존이 둘 늘었다(Cloudflare R2 · Buffer). 둘 다 무료 구간이지만 계정이 죽으면 발행이 멈춘다.
- **무료 플랜에서 첫 댓글이 자동으로 안 붙는다**(유료 + 프로페셔널 + 자동발행 릴스 전용).
  우리는 토론형 답과 질문을 첫 댓글로 내리므로(절대룰 3 — CTA 최대 2개), **발행 직후 사람이
  손으로 붙여야 한다.** 스크립트가 `comment.txt` 를 꺼내 주는 것으로 대신한다.
- 채널당 동시 대기 10개 — 하루 1편이면 여유지만 몰아서 예약하면 걸린다.
- R2 오브젝트가 판본마다 쌓인다(해시 키의 대가). 10GB 무료 구간이라 당분간 무시한다.

## Alternatives

- **Meta 앱 검수를 기다린다** — 2~4주 동안 발행이 계속 손이다. 검수는 계속 진행하되
  기다리는 동안 비워두지 않는다. Buffer 경로는 검수 통과 후에도 «예약·큐» 용도로 남는다.
- **Buffer 유료 플랜으로 첫 댓글까지 자동화** — 지금 병목은 첫 댓글이 아니라 발행 자체다.
  월 구독을 붙일 근거가 아직 없다. 발행이 매일 돌기 시작하면 그때 다시 본다.
- **GitHub 공개 레포 + raw URL 로 호스팅** — 가장 싸지만 raw URL 은 리다이렉트·캐시가 끼고
  영상 대용량에서 신뢰가 낮다. 인스타 API 도 같은 URL 을 쓸 것이므로 S3 호환을 택했다.
- **미디어까지 MCP 로 넘긴다** — 불가능하다. Buffer API 자체에 업로드 엔드포인트가 없다.
- **`posted.log` 에 큐 적재를 같이 기록** — 「큐에 있다」와 「나갔다」가 섞여 중복 게시
  방지가 깨진다. `queued.log` 로 가른다.
