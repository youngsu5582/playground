// Lambda 실행 환경 재사용 · 얼리기(freeze) 관찰용 핸들러.
// event.mode 로 실험을 고른다. 이 파일에는 "각 실험이 무엇을 하는가" 만 둔다 — 프로세스 신원 · 웹 요청 감싸기 · 재시도 로그는 lib/
import fs from 'node:fs';
import { once } from 'node:events';
import { countRequest, snapshot } from './lib/instance.mjs';
import { send } from './lib/send.mjs';
import { traceRetry } from './lib/trace-retry.mjs';

export const handler = async (event = {}, context) => {
  countRequest();
  const mode = event.mode ?? 'ping';
  const delayMs = event.delayMs ?? 2000;
  const base = snapshot(context);
  console.log(`[handler] start mode=${mode} ${JSON.stringify(base)}`);

  switch (mode) {
    // ── 타이머 ──────────────────────────────────────────────
    // 기다리지 않은 비동기 작업: delayMs 뒤에 터지는 타이머만 걸고 바로 응답한다
    case 'leak':
      setTimeout(() => {
        throw new Error(`leftover callback from ${context.awsRequestId}`);
      }, delayMs);
      return { ...base, note: `timer(${delayMs}ms) set, NOT awaited` };

    // 대조군: 같은 대기를 await 한 뒤 응답한다
    case 'await':
      await new Promise((resolve) => setTimeout(resolve, delayMs));
      return { ...base, note: `waited ${delayMs}ms before responding` };

    // ── 프로세스 · /tmp ─────────────────────────────────────
    // /tmp 에 표식 파일을 남긴다 (리셋 뒤에도 남는지 본다)
    case 'tmp-write': {
      const file = `/tmp/marker-${base.counter}-${context.awsRequestId.slice(0, 8)}.txt`;
      fs.writeFileSync(file, context.awsRequestId);
      return { ...snapshot(context), note: `wrote ${file}` };
    }

    // 이 요청 안에서 미처리 예외로 프로세스를 죽인다 (응답하지 않고 기다리는 중에 터진다)
    case 'crash':
      return new Promise(() => {
        setImmediate(() => {
          throw new Error(`crash inside ${context.awsRequestId}`);
        });
      });

    // ── 웹 요청 ─────────────────────────────────────────────
    // 기다리지 않은 웹 요청: 느린 상대에게 요청을 보내고 결과를 기다리지 않고 응답한다.
    // 콜백은 res.status 를 바로 읽는다 — err 로 불리면 res 가 없어 TypeError 로 터진다
    // returnAfter: 'now'(기본, 보내자마자 응답) | 'sent'(요청을 다 보낸 뒤 응답)
    case 'http-leak': {
      const sentAt = Date.now();
      const step = (name) => console.log(`[http-leak] +${Date.now() - sentAt}ms ${name}`);
      const opts = { timeoutMs: event.timeoutMs, wallTimeoutMs: event.wallTimeoutMs, onStep: step };
      const req = send(event.url, opts, (err, res) => {
        step(`callback err=${err ? `${err.code ?? ''} ${err.message}` : null} res=${JSON.stringify(res)}`);
        if (res.status !== 200) console.log('webhook failed');
      });
      if (event.returnAfter === 'sent') await once(req, 'finish');
      return {
        ...base,
        note: `request NOT awaited (returnAfter=${event.returnAfter ?? 'now'}, timeoutMs=${event.timeoutMs ?? 'none'}, wallTimeoutMs=${event.wallTimeoutMs ?? 'none'})`,
      };
    }

    // 사건과 같은 웹훅 라이브러리(slack-node 0.1.8 → requestretry 1.13.0 → request 2.88.2)로 보내고 기다리지 않는다.
    // 라이브러리 기본값: 타임아웃 10초(연결 전부터 재는 타이머) · 시도 3번 · 재시도 지연 0. 콜백 모양도 사건 코드 그대로
    // 실제 Lambda 전용 — 로컬 이미지에는 node_modules 가 없다
    case 'lib-leak': {
      const { default: requestretry } = await import('requestretry');
      const { default: Slack } = await import('slack-node');
      const sentAt = Date.now();
      const step = (name) => console.log(`[lib-leak] +${Date.now() - sentAt}ms ${name}`);
      traceRetry(requestretry, step);
      const slack = new Slack();
      slack.setWebhook(event.url);
      slack.webhook({ text: `lambda-freeze-playground 재현 테스트 ${context.awsRequestId.slice(0, 8)}` }, (err, res) => {
        step(`callback err=${err ? `${err.code ?? ''} ${err.message}` : null} res=${JSON.stringify(res && { status: res.status, statusCode: res.statusCode })}`);
        if (res.status != 'ok') console.log('webhook failed');
      });
      return { ...base, note: 'webhook NOT awaited (slack-node 0.1.8 defaults: timeout 10s, 3 attempts, delay 0)' };
    }

    default:
      return base;
  }
};
