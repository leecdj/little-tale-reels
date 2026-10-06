---
adr: 0580
status: archived
date: 2026-10-01
topic: harness
supersedes:
superseded-by:
archived: 2026-10-06
archived-why: absorbed
lives-in: scripts/check-harness.py (C8-b) · scripts/_rule_number.sh
---

# ADR-0580: 한 번호는 한 규칙이다 — 파일을 건넌 겹침 13개

## Context

[ADR-0193](../0193-rule-numbers-are-claimed-not-counted.md) 이 「규칙 번호는 세지 말고
**받는다**」를 세웠고 `check-harness` **C8** 이 그걸 지킨다. 그런데 C8 은
**«한 파일 안»**만 본다.

2026-10-01 전수 실측으로 **파일을 건넌 겹침 13개**가 나왔다.

| 번호 | 한쪽 | 다른 쪽 |
|---|---|---|
| `P1`~`P9` | `check-prompts.py` — 그림 프롬프트 | `check-profile.py` — 간판 |
| `R1`~`R4` | `check-render.py` — 픽셀 | `check-comment.py` — 캡션 출처 |
| `S1`~`S5` | `check-storyboard.py` — 대본 | `check-scene-subtitle.py` — 자막·장면 대조 |

🔴 **`P` 는 세 가지 뜻이었다.** 위 둘에 더해 `docs/PRINCIPLES.md` 의 문서 원칙
`P0`~`P8` 이 있다 — 그래서 문서에서 `P2` 를 보면 셋 중 무엇인지 알 수 없다.

### 왜 이게 비싼가 — 이미 한 번 치렀다

`S61` 이 같은 병을 앓았고 **열흘 넘게 아무도 못 봤다**(ADR-0193 Context).
시험이 규칙을 **번호로 grep** 하므로 번호가 같으면 **남의 시험이 내 규칙의
증거**가 된다 — 양쪽 다 초록이다. 반려 메시지를 받은 사람도 어느 규칙인지 못 가른다.

## Decision

### D1. 접두어를 갈라 준다

| 검사기 | 전 | 후 |
|---|---|---|
| `check-profile.py` (간판) | `P0`~`P9` | **`N0`~`N9`** |
| `check-comment.py` (캡션 출처) | `R1`~`R4` | **`A25`~`A28`** |
| `check-scene-subtitle.py` (자막·장면) | `S1`~`S5` | **`D1`~`D5`** |

`N` 과 `D` 를 `scripts/_rule_number.sh` 의 `lt_rule_file` 에 등록해 **`rule-claim.sh`
가 그 접두어를 알게** 했다 — 안 그러면 다음 사람이 또 남의 접두어를 빌린다.

🔴 **코드와 짝 시험만 바꿨다.** 문서는 손대지 않았다 — `P` 가 `PRINCIPLES.md` 의
문서 원칙과도 겹쳐서, 일괄 치환하면 **다른 뜻의 번호까지 망가진다.**
`check-profile.py` 를 이름으로 부르는 문서 줄만 따로 고친다.

### D2. C8 을 **파일 건너**까지 넓힌다 (C8-b)

메시지 앞머리(`err.append("XX1 …")`)로 센다 — 머리글(`# ── SNN.`)로 보면
이 절이 조용히 0건이 된다. 실측: `check-storyboard.py` 는 규칙 92개에 **머리글이 둘뿐**이다.

🔴 **짝 시험은 «일부러 충돌을 만들어» 잡는지를 먼저 본다.** 「지금 겹침 0」만
시험하면 이 절이 헛돌아도 초록이기 때문이다. 임시 검사기 둘을 `scripts/` 에
잠깐 두고 `trap` 으로 반드시 치운다 — 사본으로는 못 잰다(`check-harness.py` 가
`_repo_files` 를 들여오고 `repo_root()` 로 자리를 잡는다).

## Consequences

- 파일을 건넌 겹침 **13 → 0**. 새로 생기면 C8-b 가 머지에서 막는다.
- 🔺 `check-profile.py` 의 짝 시험 **2건이 원래부터 실패 중**이다(`N6` 링크 규칙).
  이번 이름 바꾸기 **전에도 같은 2건**이었다 — 따로 고칠 자리다.
- 🔺 문서의 `P` 번호는 그대로다. 「`check-profile.py` N5」처럼 **검사기 이름과 같이**
  적어야 뜻이 선다.
