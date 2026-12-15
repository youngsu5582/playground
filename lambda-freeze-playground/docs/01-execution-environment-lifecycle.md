# Lambda 실행 환경 수명주기와 얼리기

> 정정(2026-12-15) — 이 노트는 "바로 앞 요청 B 의 웹훅 콜백이 C 를 죽였다" 로 썼지만, 터진 콜백은 **요청 4개 앞(70초 전) 실패의 웹훅**이었다. 웹훅 라이브러리가 재시도(3번 · 시도마다 10초)를 하는데, 녹을 때마다 지난 타임아웃이 시도를 하나씩 끊어 몇 요청 뒤에 바닥났다. 로그 ID 가 B 인 건 "마지막으로 등록된 요청" 이라서다. 근거는 [TESTING.md](../TESTING.md) T5-8 · [README](../README.md) 배경.

```mermaid
sequenceDiagram
    participant L as Lambda
    participant R as 런타임 (프로세스 1개)
    participant H as 핸들러 · 남은 콜백
    L->>R: Init (확장 → 런타임 → 핸들러 밖 코드, 10초 제한)
    R->>L: next 요청 대기
    L->>R: 요청 B
    R->>H: 핸들러 실행 — 웹훅 발사(기다리지 않음)
    H-->>R: 응답
    R->>L: B 응답 → next 대기
    Note over L,R: ❄ freeze — 웹훅 요청도 그대로 멈춘다
    L->>R: 12초 뒤 요청 C — thaw 하고, 대기 중이던 next 의 응답으로 C 를 보낸다
    H--xR: (런타임이 C 를 등록하기 전에) B 의 웹훅 콜백이 깨어나 TypeError
    R->>L: 아직 B 앞으로 에러 보고 → 400 거절 → exit(129)
    L-->>L: C 를 넘긴 프로세스가 죽었다 → C 실패
```

단계별 그림 · 코드 · 로그: [next-invocation-walkthrough.html](next-invocation-walkthrough.html) (브라우저로 연다)

## 1. 환경은 재사용되는 프로세스다

- Init 은 환경당 한 번: 확장 기동 → 런타임 기동 → 핸들러 밖 코드
- 📖 근거 — *"The `Init` phase is limited to 10 seconds."* · *"Objects declared outside of the function's handler method remain initialized."* ([실행 환경 수명주기](https://docs.aws.amazon.com/lambda/latest/dg/lambda-runtime-environment.html))
- ⚠️ 함정 — 영원하지 않다: *"You should not assume that the execution environment will persist indefinitely."* · *"Lambda terminates execution environments every few hours to allow for runtime updates and maintenance."*
- 한 환경은 한 번에 요청 하나만 처리하고, 동시 요청이 오면 환경을 더 만든다
  - 📖 *"For each concurrent request, Lambda provisions a separate instance of your execution environment."* ([스케일링](https://docs.aws.amazon.com/lambda/latest/dg/lambda-concurrency.html))
  - 📖 *"Lambda execution environments handle one request at a time."* ([Operating Lambda — Performance optimization Part 1](https://aws.amazon.com/blogs/compute/operating-lambda-performance-optimization-part-1/))

## 2. 응답하면 얼리고, 남은 비동기 작업은 다음 재사용 때 이어서 돈다

- 📖 *"Lambda freezes the execution environment when the runtime and each extension have completed and there are no pending events."*
- 📖 *"Background processes or callbacks that were initiated by your Lambda function and did not complete when the function ended resume if Lambda reuses the execution environment."*
- 📖 권고 — *"Make sure that any background processes or callbacks in your code are complete before the code exits."*
- Node.js 는 핸들러가 응답하는 순간 호출을 끝난 것으로 본다
  - 📖 *"Your function runs until the handler returns a response, exits, or times out."* ([Node.js 핸들러](https://docs.aws.amazon.com/lambda/latest/dg/nodejs-handler.html))
- ✗→✓ 오해 — "이벤트 루프가 빌 때까지 기다려 주지 않나?" → `callbackWaitsForEmptyEventLoop` 는 **콜백 방식 핸들러** 얘기다. `async` 핸들러는 응답이 곧 끝이다 ([Node.js context](https://docs.aws.amazon.com/lambda/latest/dg/nodejs-context.html))
- 💡 실무 — 알림처럼 실패해도 되는 작업도 응답 전에 `await` 하고 try/catch 로 감싼다

## 3. 호출 중에 죽으면 리셋, 그래도 `/tmp` 는 남는다

- 📖 *"If the Lambda function crashes or times out during the `Invoke` phase, Lambda resets the execution environment."* · *"Lambda re-initializes the extension and runtime together with the next invocation."*
- 📖 *"Lambda reset does not clear the `/tmp` directory content before the next init phase."*
- 💡 실무 — 시작할 때 `/tmp` 를 정리하는 코드가 필요한 이유. 메모리도 같은 프로세스 것이라 큰 작업을 한 번 처리한 환경은 그 뒤에도 무겁다

## 4. 왜 하필 exit 129, 왜 엉뚱한 요청이 누명을 쓰나 — 런타임 소스

AWS Node.js 런타임 클라이언트 [aws-lambda-nodejs-runtime-interface-client](https://github.com/aws/aws-lambda-nodejs-runtime-interface-client) v3.3.0:

[`src/index.mjs`](https://github.com/aws/aws-lambda-nodejs-runtime-interface-client/blob/v3.3.0/src/index.mjs) 19~31행
```js
process.on('uncaughtException', (error) => {
  LogPatch.structuredConsole.logError('Uncaught Exception', error);
  errorCallbacks.uncaughtException(error);
});
```

[`src/Runtime.js`](https://github.com/aws/aws-lambda-nodejs-runtime-interface-client/blob/v3.3.0/src/Runtime.js) 59~72 · 163~168행
```js
let { bodyJson, headers } = await this.client.nextInvocation();   // 다음 요청을 기다리는 자리
...
this._setErrorCallbacks(invokeContext.invokeId);                   // 지금 요청 ID 에 다시 묶는다

_setErrorCallbacks(invokeId) {
  this.errorCallbacks.uncaughtException = (error) => {
    this.client.postInvocationError(error, invokeId, () => {
      process.exit(129);
    });
  };
```

- 미처리 예외 → **그때 묶여 있는 요청 ID** 로 실패 보고 → `exit(129)`. 처리하지 않은 Promise 거절(`unhandledRejection`)은 `exit(128)`
- 로그의 요청 ID(`global[Symbol.for("aws.lambda.runtime.requestId")]`)와 에러 보고 대상은 **`next()` 응답을 받은 직후에만** 바뀐다(`updateLoggingContext()` · `_setErrorCallbacks()`)
- 📊 측정(2026-12-15 운영 로그) — `Uncaught Exception` 줄에 **B 의 ID** 가 찍혔고 바로 다음 줄이 `Http response code: 400` 이었다 → 녹은 뒤 런타임이 C 의 `next()` 응답을 처리하기 **전에** B 의 콜백이 먼저 돌았다. 보고는 이미 끝난 B 앞으로 가서 거절되고, `exit(129)` 로 프로세스가 죽자 Lambda 는 이미 넘긴 C 를 실패 처리했다
- ✗→✓ 오해 — "에러 콜백이 C 에 묶인 뒤 터져 C 이름으로 보고됐다" 가 아니다. 어느 쪽이든 C 는 죽지만, 이번 로그는 등록 **전** 에 터진 쪽이다. (a) C 의 응답 처리와 (b) B 의 콜백 중 무엇이 먼저 돌지는 보장되지 않는다
- 운영과 같은 베이스 이미지 `public.ecr.aws/lambda/nodejs:22.2025.04.03.11` 의 `/var/runtime/index.mjs` 에도 같은 코드가 있다(1166 · 1168 · 1171 · 1228 · 1272행). 최신 공개 main(v4)은 구조가 바뀌었다

## 5. 실측 — 로컬과 실제 Lambda 에서 같은 결과

📊 측정 (2026-12-15 · 로컬 `scripts/10~13` · 실제 Lambda `scripts/21~24`, nodejs:22.mainline.v188 · arm64)

| | 로컬 (AWS 이미지 + 에뮬레이터 + docker pause) | 실제 Lambda |
|---|---|---|
| 남은 타이머 (T2 · T5-2) | #2 실패 `exit status 129` · 줄 맨 앞 ID #1 · 400 `InvalidRequestID` | 같다. 예정 시각(+2초)이 아니라 **#2 START 1ms 뒤**에 터짐 |
| await 대조 (T3 · T5-3) | #2 정상 · 같은 프로세스 counter 2 | 같다 |
| 크래시 뒤 (T4 · T5-4) | 새 프로세스 counter 1 · `/tmp` 표식 남음 | 같다 |
| 동시 3개 (T5-5) | — | 환경 3개(콜드 스타트 3번), 이어서 순차 3개는 한 환경 재사용 |

💡 실무 — **호출자가 받는 오류로 "누구 탓인지" 가 갈린다**
- 자기 코드가 요청 안에서 크래시: 런타임이 **자기 요청 ID** 앞으로 보고 → 받아들여짐 → 호출자는 진짜 오류(`"errorType":"Error","errorMessage":"crash inside …"`)를 받는다
- 앞 요청이 남긴 일로 크래시: 보고가 **이미 끝난 ID** 앞으로 가서 거절(400) → 호출자는 일반 문구 `Runtime exited with error: exit status 129` 만 받는다
- 그래서 운영 알림(Sentry)에 원인 단서 없이 "exit status 129" 만 찍혔다. 이 문구만 보이면 "남이 남긴 일" 을 먼저 의심한다

## 더 읽을 것

- [Runtime API](https://docs.aws.amazon.com/lambda/latest/dg/runtimes-api.html) — 런타임이 `next` 로 요청을 받아 가는 루프
- [모범 사례](https://docs.aws.amazon.com/lambda/latest/dg/best-practices.html) — *"Take advantage of execution environment reuse"*
- [메모리 설정](https://docs.aws.amazon.com/lambda/latest/dg/configuration-memory.html) — *"Lambda allocates CPU power in proportion to the amount of memory configured."*
- [임시 저장소(/tmp)](https://docs.aws.amazon.com/lambda/latest/dg/configuration-ephemeral-storage.html)
- [Firecracker 논문 (NSDI '20)](https://www.usenix.org/conference/nsdi20/presentation/agache) — 실행 환경 밑의 가상화
