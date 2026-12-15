# TESTING — lambda-freeze-playground

T-ID 하나 = 스크립트 하나. **통과 여부보다 "예상과 무엇이 달랐나" 가 기록의 목적이다.**
아래 "문서대로라면" 칸은 AWS 문서 기준 예상일 뿐이다. 로컬 에뮬레이터는 Lambda 와 다르게 움직일 수 있다.

---

## 테스트 매트릭스

| T-ID | 스크립트 | 하는 일 | 문서대로라면 (Lambda) | 로컬이 말해 주는 범위 |
|---|---|---|---|---|
| **T0** | `02-verify.sh` | 장치 확인 — 기본 호출 · 얼린 채 보낸 요청이 녹인 뒤 처리되는가 | — | 장치가 동작하는지만 |
| **T1** | `10-leak-no-freeze.sh` | #1 이 2초 타이머를 남기고 응답 → **얼리지 않고** 10초 → #2 | (Lambda 는 늘 얼리므로 해당 없음) | 얼리기가 없으면 남은 콜백이 **요청 사이**에 터진다 |
| **T2** | `11-leak-with-freeze.sh` | 같은 #1 → **즉시 얼림** → 10초 뒤 #2 를 보내며 녹임 | 콜백이 #2 안에서 깨어나 #2 가 죽는다 (`Uncaught Exception` · exit 129) | 핸들러 · 런타임은 진짜, 얼리기는 흉내 |
| **T3** | `12-await-with-freeze.sh` | 대조군 — #1 이 같은 대기를 `await` 하고 응답 | #2 는 정상, 같은 프로세스(counter 2) | 대조군으로 충분 |
| **T4** | `13-tmp-global-after-crash.sh` | `/tmp` 표식 2개 → #3 이 요청 안에서 크래시 → #4 | #4 는 새 프로세스(counter 1)지만 **`/tmp` 표식은 남는다** | RIE 의 재시작 방식 — Lambda 와 다를 수 있다 |
| **T5-2** | `21-aws-leak.sh` | 실제 Lambda 에서 T2 — 얼리기는 Lambda 가 한다 | #2 가 죽는다 | 권위 있는 확인 |
| **T5-3** | `22-aws-await.sh` | 실제 Lambda 에서 T3 | #2 정상 · 같은 환경 | 권위 있는 확인 |
| **T5-4** | `23-aws-crash.sh` | 실제 Lambda 에서 T4 | 새 프로세스 · `/tmp` 남음 | 권위 있는 확인 |
| **T5-5** | `24-aws-concurrency.sh` | 3초 요청 3개 동시 → 이어서 하나씩 3개 | 동시면 환경 3개, 순차면 한 환경 재사용 | 로컬로는 못 보는 것 |
| **T5-6** | `25-aws-http.sh` | 웹 요청을 남기고 응답 — A1 보내자마자 · A2 다 보낸 뒤 · B 연결 뒤부터 재는 타임아웃 · C 보낸 순간부터 재는 타임아웃 | 얼어 있는 동안 요청은 나아가지 않고, 녹을 때의 상태대로 콜백이 불린다 | 로컬로는 못 보는 것 (실제 네트워크) |
| **T5-7** | `26-aws-lib.sh` | 사건과 같은 웹훅 라이브러리(slack-node 0.1.8)로 한 번 녹이기 — D1 #2 짧음 · D2 #2 2초 | (문서에 없음) | 권위 있는 확인 |
| **T5-8** | `27-aws-lib-chain.sh` | 같은 라이브러리 · 실제 웹훅 · 12초 간격 짧은 요청을 여러 번 | 재시도가 녹을 때마다 잘려 몇 요청 뒤에 exit 129 | 사건 재현 |

T5 는 개인 AWS 계정에 Terraform 으로 함수를 만든다 — `AWS_PROFILE=<개인 프로필> ./scripts/20-aws-up.sh` → 21~27 → `98-aws-down.sh`. 만들면 안 되는 계정(예: 회사 계정)은 `FORBIDDEN_ACCOUNTS` 환경변수로 넘기면 `lib-aws.sh` 가 멈춘다.

---

## 결과 보는 곳

1. **응답 줄** — `[#2 ping] HTTP 200 {...}`
   - `pid` · `bootedAt` 이 #1 과 같으면 같은 프로세스, 다르면 새 프로세스
   - `counter` 는 핸들러 밖 변수 — 재사용이면 이어서 오르고, 새 프로세스면 1
   - 실패하면 본문이 `{"errorType": …, "errorMessage": …}` 꼴이다
2. **컨테이너 로그** (스크립트 끝에 자동 출력, 또는 `docker logs lambda-freeze`)
   - `START` / `END` / `REPORT` 줄 — 요청 경계
   - `Uncaught Exception` 과 `leftover callback from <requestId>` — **어느 요청이 남긴 콜백인지** 메시지에 들어 있다
   - 그 로그 줄 **맨 앞의 요청 ID** 가 #1 이면 런타임이 #2 를 등록하기 **전**에 터진 것, #2 면 등록 **뒤**에 터진 것 (로그 ID 는 `next()` 응답을 받은 직후에만 바뀐다 — [walkthrough](docs/next-invocation-walkthrough.html) 9단계)
   - 런타임 종료 줄의 exit 코드

---

## 결과 기록

### T_ — 날짜

- 실행: `GAP=… DELAY_MS=… ./scripts/…`
- 응답 (#1 · #2 …):
- 로그에서 본 것 (`Uncaught Exception` 이 몇 번째 요청 경계 안에 찍혔나):
- 문서 예상과 같았나 / 달랐나:
- 막힌 곳 → 배운 것:

---

## 기록 (2026-12-15)

### T2 — 로컬 · 실행: 영수님
- 응답: #1 200 (2ms) · #2 502 `Runtime.ExitError` "exit status 129"
- 로그: 녹은 직후 `Uncaught Exception` — 줄 맨 앞 ID 가 #1 → #2 등록 전에 터짐. #1 앞으로 보고 → 400 `InvalidRequestID` → exit 129 → `InvokeID=#2` 실패 → Reset
- 예상과: 같다. 운영 사건(11:02 B→C)과 메시지 형식까지 일치

### T1 — 로컬 · 실행: 영수님
- 응답: #1 200 (5ms) · #2 502 `Runtime.ExitError` exit 129
- 로그: #1 + 2초(요청 없음)에 `Uncaught Exception`(ID #1) → 400. 8초 조용 → #2 도착 때 "Process runtime-1 exited: exit status 129" → #2 실패
- 예상과: **다름.** "#2 는 새 프로세스에서 정상" 으로 예상했으나, 에뮬레이터는 죽은 런타임을 다음 요청 때 알아채고 그 요청을 실패시켰다
- 배운 것: 얼리지 않으면 남은 일은 **원래 시각**에 터진다(T2 는 녹는 순간). 실제 Lambda 는 늘 얼리므로 대조용

### T3 — 로컬 · 실행: 영수님
- 응답: #1 200 (2003ms) · #2 200 — pid 14 동일, counter 2
- 배운 것: 얼리기는 무해하고 문제는 남겨 둔 일뿐. 대가는 기다린 시간만큼 그 요청이 길어지는 것

### T4 — 로컬 · 실행: Claude
- 응답: #1·#2 200 (`/tmp` 표식 2개) · #3 502 `{"errorType":"Error","errorMessage":"crash inside #3"}` · #4 200 — pid 15 → 26, counter 1, **표식 2개 그대로**
- 로그: #3 안에서 `Uncaught Exception` → exit 129 → Reset → #4 때 `INIT START(phase: invoke)` 로 다시 초기화
- 배운 것: **자기 크래시는 호출자가 진짜 오류를 받는다**(자기 ID 앞으로 보고 성공). T2 처럼 남의 일로 죽으면 일반 문구 "exit status 129" 만 받는다(끝난 ID 앞 보고가 거절되니까)

### T5-2 — 실제 Lambda (nodejs:22.mainline.v188, arm64) · 실행: Claude
- 응답: #1 200 · #2 200 `Unhandled` `{"errorType":"Runtime.ExitError","errorMessage":"RequestId: ce306235… Error: Runtime exited with error: exit status 129"}` · #3 200 (새 instanceId, counter 1)
- 로그(같은 스트림 `…67f781`): 15:33:56.040 #1 시작 → **타이머 예정 15:33:58** → 15:34:06.610 START #2 → **15:34:06.611 `Uncaught Exception`(ID #1)** → 400 `InvalidRequestID` → #2 `Status: error · Runtime.ExitError`
- 예상과: 같다. 타이머가 예정 시각이 아니라 **#2 시작 1ms 뒤**에 터졌다 = Lambda 가 그사이 얼려 두었다는 직접 증거. 순서(START → 1ms 뒤 크래시)도 운영(3ms)과 같다
- 덧: 리셋 뒤 #3 의 REPORT 에는 `Init Duration` 이 없다(재초기화가 호출 시간에 포함 — 97ms). 운영에서 본 것과 같다

### T5-3 — 실제 Lambda · 실행: Claude
- 응답: #1 200 (2006ms) · 10초 뒤 #2 200 — **instanceId 같음, counter 2**
- 배운 것: 얼렸다 녹여도 같은 프로세스가 그대로 재사용된다

### T5-4 — 실제 Lambda · 실행: Claude
- 응답: #3 200 `Unhandled` `{"errorType":"Error","errorMessage":"crash inside #3"}` (REPORT 는 `Runtime.ExitError`) · #4 새 instanceId, counter 1, **`/tmp` 표식 2개 그대로**
- 배운 것: 문서 "Lambda reset does not clear the /tmp directory content" 를 실측으로 확인. 로컬 T4 와 같다

### T5-5 — 실제 Lambda · 실행: Claude
- 동시 3개: 로그 스트림 3개(`3b59d1` · `20f6ff` · `59d3a4`), instanceId 3개, 셋 다 `INIT_START`(콜드 스타트), counter 1
- 이어서 하나씩 3개: 전부 같은 환경(`1ee4017c`)이 counter 2 → 3 → 4 로 처리
- 배운 것: 한 환경은 한 번에 요청 하나. 동시면 환경이 늘고, 차례로 오면 한 환경을 재사용한다

### T5-6 — 실제 Lambda · 웹 요청을 남기고 응답 · 실행: Claude
상대: `slow.mjs` (3초 뒤 200, 공개 함수 URL) · 간격 10초 · 콜백은 `res.status` 를 바로 읽는다
- A1 보내자마자 응답: 얼기 전 DNS 까지. 그 뒤 **녹을 때마다 한 걸음씩** — #2 때 TCP 연결(로그 ID 는 #2), #3 때 TLS · 전송. 콜백은 끝내 안 불림, #2 · #3 정상
- A2 다 보낸 뒤 응답: 상대는 이쪽이 얼어 있는 동안 200 으로 답했다. #2 가 녹이는 순간 그 응답으로 정상 콜백(로그 ID #1, #2 핸들러 시작 전). #2 정상
- B 연결 뒤부터 재는 타임아웃(`req.setTimeout` 5초): DNS 전에 얼어 타이머가 시작조차 안 했다 → 안 터짐. #2 정상
- C 보낸 순간부터 재는 타임아웃(`AbortSignal.timeout` 5초): 녹는 순간(+12.5초) 지난 타임아웃이 먼저 터짐 → 콜백 `err=ABORT_ERR` → `TypeError: Cannot read properties of undefined (reading 'status')`(로그 ID #1) → 400 → **#2 exit 129**, #3 새 프로세스
- 배운 것: 남긴 웹 요청은 사라지지 않고 미뤄진다. 터지는지는 "녹는 순간의 상태" 와 "타이머가 언제부터 재느냐" 가 정한다

### T5-7 — 실제 Lambda · 사건 라이브러리로 한 번 녹이기 · 실행: Claude
slack-node 0.1.8 → requestretry 1.13.0 → request 2.88.2 (시도마다 10초 · 3번 · 지연 0). 상대 함수(즉시 응답)와 실제 Slack 웹훅 둘 다 같은 결과
- D1 (#2 ping): 녹는 순간 1번째 시도 `ETIMEDOUT(connect)`(로그 ID #1) → 재시도 예약. #2 가 4~7ms 만에 끝나 다시 얼었고, 2번째 시도는 #3 때 시작(로그 ID #2). #2 정상
- D2 (#2 2초 await): 2번째 시도가 #2 안에서 성공(200) → 콜백 `err=null`. #2 정상 (실제 웹훅은 메시지 1건)
- 예상과 달랐다: 한 번 녹여서는 재시도가 받아 내 다음 요청이 죽지 않는다 → 사건을 다시 봤다 (T5-8)

### T5-8 — 실제 Lambda · 같은 라이브러리로 여러 번 녹이기 · 실행: Claude
#1 이 웹훅을 남기고 응답 → 12초 간격으로 짧은 요청을 계속 (실제 Slack 웹훅)
- #3 이 녹일 때 1번째 시도 끊김(로그 ID #2) → #4 때 2번째 시작 → #5 때 2번째 끊김 · 3번째 시작 → **#7 이 녹일 때 3번째 끊김** → 콜백 `err=ETIMEDOUT` → TypeError(로그 ID #6) → 400 → **#7 exit 129**, #8 새 프로세스(counter 1). #1 이 끝나고 75초 뒤
- 운영 대조: 사건 환경의 로그를 처음부터 보니 B 앞에도 같은 실패가 줄줄이 있었다. 11:00:57 웹훅 → 11:01:15 · 11:01:45 녹임 → 11:01:54 B (9.1초, 아직 10초 전) → 11:02:06 C 크래시. 같은 실패 알림이 11:01:15 · 11:01:54 두 번 올라왔다
- 같은 함수의 6개월 콜백 크래시 44건 중 33건이 "녹을 때마다 10초 지난 시도가 끊긴다" 모형으로 크래시 순간과 정확히 맞았다 (대부분 요청 3개쯤 앞의 웹훅)
- 배운 것: C 를 죽인 건 바로 앞 B 가 아니라 요청 4개 앞의 웹훅이었다. 로그 ID 는 "마지막으로 등록된 요청" 일 뿐 남은 일을 만든 요청이 아니다
