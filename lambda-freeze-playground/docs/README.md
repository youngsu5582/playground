# 학습 지도 — lambda-freeze-playground

**3줄 요약**
1. Lambda 실행 환경은 프로세스 하나다. Init 은 한 번, 그 뒤로는 얼렸다 녹이며 재사용한다
2. 응답 전에 끝내지 못한 콜백 · 타이머 · 소켓은 얼었다가 **다음 요청 안에서** 이어서 돈다
3. 거기서 미처리 예외가 나면 런타임은 `exit(129)` 로 끝나고, 그 순간 환경에 넘어와 있던 **무관한 요청이 실패**한다

**권장 읽는 순서**
0. [next-invocation-walkthrough.html](next-invocation-walkthrough.html) — "next() 에 C 를 돌려준다" 를 11단계 그림 · 실제 런타임 코드 · 로그로 (브라우저로 연다)
1. [01-execution-environment-lifecycle.md](01-execution-environment-lifecycle.md) — 수명주기와 얼리기, 공식 문장 · 런타임 소스
2. [02-local-emulator-limits.md](02-local-emulator-limits.md) — 이 실험이 어디까지 진짜인가

**그림 (Excalidraw)** — `asset/` · 정의 파일 [`asset/lambda-freeze.diagram.mts`](asset/lambda-freeze.diagram.mts) 를 다시 돌리면 7장이 새로 만들어진다
| 번호 | 그림 | 한 줄 |
|---|---|---|
| 01 | 실행 환경 구조 | Lambda 가 프로세스를 다루는 세 방법 — Runtime API · freeze/thaw · reset |
| 02 | 런타임 루프 | next 롱 폴링 → 핸들러 → 결과 보고 → 다시 next |
| 03 | 일을 남기고 응답 | 핸들러는 끝났다고 보고했지만 대기열에 일이 남는다 |
| 04 | 얼리기 타임라인 | T2 를 시간 축으로 — 얼어 있는 동안 타이머 시각만 지나간다 |
| 05 | 녹는 순간 | #2 를 받기 전에 #1 의 일이 터지고 exit 129 |
| 06 | 두 장부의 어긋남 | Lambda 는 #2, 프로세스 안은 #1 — 그래서 #2 가 누명 |
| 07 | 고치기 전과 후 | await 하면 다음 요청에 넘어가는 것이 없다 |

실험을 돌린 뒤 [../TESTING.md](../TESTING.md) 에 결과를 남긴다.
