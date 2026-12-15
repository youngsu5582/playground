# 로컬 에뮬레이터(RIE)는 Lambda 가 아니다

AWS 베이스 이미지(`public.ecr.aws/lambda/nodejs:22`)에는 Runtime Interface Emulator 가 들어 있다. 컨테이너를 띄우면 8080 포트로 호출을 받는다.

## 공식 문장

📖 [aws-lambda-runtime-interface-emulator README](https://github.com/aws/aws-lambda-runtime-interface-emulator) "Level of support":
- *"This component does not emulate Lambda's orchestration, or security and authentication configurations."*
- *"The component does not support X-ray and other Lambda integrations locally."*

얼리기 · 환경 재사용 · 리셋을 흉내 내는지는 README 에 직접 적혀 있지 않다. 이것들은 "오케스트레이션" 에 속한다고 보고, 흉내 내지 않는다는 전제로 실험을 짠다.

## 그래서 이 실험은

- **진짜인 것** — 핸들러, AWS 베이스 이미지의 런타임 클라이언트(미처리 예외 처리 · exit 코드 경로)
- **흉내** — 얼리기. `docker pause` 는 컨테이너의 모든 프로세스를 cgroup freezer 로 멈춘다. 멈춘 동안에도 시계는 흐르므로, 녹이는 순간 시각이 지난 타이머가 바로 돈다
- **다를 수 있는 것** — 크래시 뒤 재시작(RIE 방식), `/tmp` 처리, 첫 호출 때 Init 하는 시점
- **재현 안 하는 것** — 메모리 한도 강제 종료, 메모리에 비례한 CPU, 동시 환경 여러 개, 몇 시간마다 교체

⚠️ 함정 — T1 의 결과(얼리지 않았을 때)를 "Lambda 는 이렇다" 로 읽으면 안 된다. Lambda 는 늘 얼린다. T1 은 **얼리기가 없으면 무엇이 달라지는지** 보여 주는 대조다.

💡 실무 — 로컬 RIE 로 "핸들러가 동작하는가" 는 확인할 수 있지만, "환경 재사용 때 무슨 일이 생기는가" 는 실제 Lambda 에서 확인한다 (T5).
