# Lambda freeze playground

Lambda 는 요청마다 프로세스를 새로 띄우지 않는다. 응답하면 실행 환경을 **얼리고(freeze)**, 다음 요청 때 **녹여서(thaw)** 같은 프로세스를 다시 쓴다.
그래서 응답 전에 끝내지 못한 콜백은 사라지지 않고 **다음 요청 안에서 깨어난다.** 그 콜백이 예외를 던지면 아무 잘못 없는 다음 요청이 `exit status 129` 로 죽는다.

이 playground 는 그 장면을 로컬 도커로 직접 보는 실험실이다.

## 완료 기준

T2 에서 "앞 요청이 남긴 콜백이 다음 요청을 죽이는" 장면을 로그로 보고, T1 과 **터지는 시점이 갈린 이유**(얼리기 유무)를 한 문장으로 설명할 수 있으면 끝.

> 2026-12-15 완료 — 로컬 T1~T4 · 실제 Lambda T5-2~5 결과는 [TESTING.md](TESTING.md) 기록 절.
> 같은 날 덧붙임 — 웹 요청(T5-6) · 사건과 같은 웹훅 라이브러리(T5-7) · 여러 번 녹이기(T5-8)로 사건을 그대로 재현했다.

## 배경 — 업무에서 본 사례 (일반화)

실패 알림을 HTTP 웹훅으로 보내는 Lambda 가 있었다. 웹훅 콜백은 `(err, res) => { if (res.status != 'ok') … }` 였고, 핸들러는 그 응답을 기다리지 않고 바로 에러를 던졌다.

웹훅 라이브러리는 시도마다 10초 타임아웃을 두고, 실패하면 최대 3번까지 다시 보낸다 (slack-node 0.1.8 기본값).

1. 앞선 요청이 실패 → 웹훅 발사 → 기다리지 않고 응답 → 환경이 얼었다
2. 그 뒤 요청이 들어올 때마다 환경이 녹고, 웹훅 시도는 그 잠깐만 나아갔다. 요청 간격이 10초를 넘어서 녹을 때마다 지난 타임아웃이 시도를 하나씩 끊었다
3. 70초 · 요청 4개 뒤 무관한 요청 C 가 녹이는 순간 3번째 시도까지 끊겨 콜백이 `res` 없이 불렸다 → `TypeError` → 미처리 예외
4. 런타임이 C 를 등록하기도 전이라 예외는 마지막으로 등록된 요청 B 앞으로 보고돼 거절되고, 런타임은 `exit(129)` → Lambda 는 C 를 넘긴 프로세스가 죽었으니 **C 를 실패** 처리했다

> 처음엔 "바로 앞 요청 B 의 콜백" 으로 봤다. 같은 라이브러리로 한 번만 녹여서는 재현되지 않아(T5-7) 로그를 다시 보고 고쳤다 (T5-8).

단계별 그림 · 코드 · 로그: [docs/next-invocation-walkthrough.html](docs/next-invocation-walkthrough.html) (처음 이해한 대로 쓴 것 — 맨 앞의 정정을 먼저 본다)

## 사전 준비

- Docker (Rancher Desktop 로 확인: docker 29, arm64)
- `curl`, `python3`
- 첫 실행 때 AWS 공식 베이스 이미지 `public.ecr.aws/lambda/nodejs:22` 를 받는다

## 실행

```bash
./scripts/00-preflight.sh             # 준비물 확인
./scripts/01-up.sh                    # 빌드 + 기동
./scripts/02-verify.sh                # 장치 확인 (실험 아님)

./scripts/10-leak-no-freeze.sh        # T1
./scripts/11-leak-with-freeze.sh      # T2  ← 핵심
./scripts/12-await-with-freeze.sh     # T3  대조군
./scripts/13-tmp-global-after-crash.sh # T4

./scripts/99-down.sh                  # 정리
```

실제 Lambda (T5, 개인 AWS 계정 · Terraform):

```bash
export AWS_PROFILE=<개인 프로필>
export FORBIDDEN_ACCOUNTS="<회사 계정 번호>"  # 선택 — 이 계정이면 lib-aws.sh 가 멈춘다
./scripts/20-aws-up.sh                # IAM 역할 · 로그 그룹(1일) · 함수(nodejs22.x · arm64 · 256MB)
./scripts/21-aws-leak.sh              # T5-2 남은 콜백
./scripts/22-aws-await.sh             # T5-3 await 대조
./scripts/23-aws-crash.sh             # T5-4 크래시 뒤 /tmp
./scripts/24-aws-concurrency.sh       # T5-5 동시 요청
./scripts/25-aws-http.sh              # T5-6 웹 요청을 남기고 응답 (A1 · A2 · B · C)
./scripts/26-aws-lib.sh               # T5-7 사건 라이브러리로 한 번 녹이기 (D1 · D2)
TARGET=slack ./scripts/27-aws-lib-chain.sh   # T5-8 여러 번 녹이기 — 웹훅 URL 은 ~/.config/lambda-freeze/slack-webhook-url 에서 읽는다
./scripts/98-aws-down.sh              # terraform destroy — 끝나면 반드시
```

무엇을 보고 어떻게 기록하는지는 [TESTING.md](TESTING.md).

## 이 실험이 말해 주는 것과 못 하는 것

로컬 에뮬레이터(RIE)는 Lambda 와 같지 않다. README 에 "Lambda 의 오케스트레이션은 흉내 내지 않는다" 고 적혀 있다.
얼리기는 `docker pause`(cgroup freezer) 로 **흉내** 낸다.

| | 로컬에서 진짜인 것 | 흉내이거나 다른 것 |
|---|---|---|
| 핸들러 · 런타임 클라이언트 | 실제 AWS 베이스 이미지의 코드 그대로 (미처리 예외 → exit 129 경로 포함) | — |
| 얼리기 | — | `docker pause` 로 흉내. Lambda 의 실제 장치와 같다는 보장 없음 |
| 크래시 뒤 리셋 · 재초기화 | — | RIE 의 재시작 방식일 뿐, Lambda 의 리셋과 같다는 보장 없음 |
| 메모리 한도 강제 종료 · CPU 배분 · 동시 환경 여러 개 | — | 재현하지 않는다 |

실제 Lambda(T5)에서 T2 · T3 · T4 를 다시 돌려 **로컬과 같은 결과**를 확인했다(2026-12-15). T1(얼리지 않음)은 실제 Lambda 에 없는 상황이라 대조로만 쓴다.

## 비용

- 로컬: 0
- 실제 Lambda: 실험 한 바퀴 호출 20번 남짓 · 총 실행 수십 초 · 로그 수 KB — 무료 사용량 안. 남겨 둬도 호출이 없으면 0 이지만 규약대로 `98-aws-down.sh` 로 지운다
- T5-6~8 은 상대 함수(`slow.mjs`)를 **공개 함수 URL** 로 잠깐 연다 — 실험이 끝나면 바로 지운다

## 정리

```bash
./scripts/99-down.sh                          # 컨테이너 + 이 실험이 만든 이미지 삭제 (베이스 이미지는 남긴다)
AWS_PROFILE=<개인 프로필> ./scripts/98-aws-down.sh   # 실제 Lambda 리소스 9개 삭제 (함수 2 · 로그 그룹 2 · 함수 URL · 권한 2 · IAM 역할 · 정책 연결)
```

## 구조

```
lambda-freeze-playground/
├── app/index.mjs        핸들러 — 실험마다 mode 하나: ping · leak · await · tmp-write · crash · http-leak · lib-leak
├── app/lib/             실험 밖의 일 — instance(프로세스 신원 · counter) · send(웹 요청 감싸기) · trace-retry(재시도 로그)
├── app/slow.mjs         웹 요청 실험의 상대 — delayMs 만큼 붙잡았다가 200 (공개 함수 URL)
├── app/package.json     lib-leak 전용 — slack-node 0.1.8 · requestretry 1.13.0 · request 2.88.2 (실제 Lambda zip 에만)
├── app/Dockerfile       public.ecr.aws/lambda/nodejs:22 (index.mjs + lib/ — lib-leak 은 로컬에서 안 된다)
├── docker-compose.yml   컨테이너 lambda-freeze, 포트 9000 → 8080
├── scripts/             00~02 준비 · 10~13 로컬 실험 · 20~27 실제 Lambda · 98/99 정리 · lib.sh · lib-aws.sh · fmt-logs.py
├── terraform/           실제 Lambda (IAM 역할 · 로그 그룹 · 함수) — state · tfvars 는 .gitignore
└── docs/                학습 노트 · 그림 8장 (asset/lambda-freeze.diagram.mts 로 다시 만든다)
```
