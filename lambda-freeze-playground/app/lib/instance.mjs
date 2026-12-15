// 프로세스 하나의 신원 — "지금 어떤 프로세스가 몇 번째 요청을 받았는지" 를 응답에 담는다.
// 모듈 최상단 값은 Init 때 한 번 정해진다. 환경(프로세스)이 재사용되면 이어지고, 새 프로세스면 처음부터 다시 시작한다
import fs from 'node:fs';
import { randomUUID } from 'node:crypto';

let counter = 0;
const bootedAt = new Date().toISOString();
// 실제 Lambda 는 환경마다 pid 가 같은 숫자(2)라서, 프로세스를 구분할 값을 따로 둔다
const instanceId = randomUUID().slice(0, 8);

export function countRequest() {
  counter += 1;
}

export function snapshot(context) {
  return {
    requestId: context.awsRequestId,
    instanceId,
    pid: process.pid,
    bootedAt,
    counter,
    tmp: fs.readdirSync('/tmp').filter((name) => name.startsWith('marker-')),
  };
}
