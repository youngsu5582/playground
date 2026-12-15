// 웹 요청을 웹훅 라이브러리처럼 (err, res) 콜백 하나로 감싼다 — 실패면 res 없이 err 만 넘긴다.
// onStep 으로 DNS · TCP · TLS · 전송 · 응답 단계를 알린다 (얼기 전에 어디까지 갔는지 보려고)
// timeoutMs     : Node req.setTimeout — TCP 연결이 된 뒤부터, 소켓이 조용한 시간을 잰다
// wallTimeoutMs : AbortSignal.timeout — 요청을 만든 순간부터 벽시계로 잰다 (request 라이브러리의 연결 타임아웃과 같은 종류)
import https from 'node:https';

export function send(url, { timeoutMs, wallTimeoutMs, onStep }, callback) {
  let done = false;
  const finish = (err, res) => {
    if (done) return;
    done = true;
    callback(err, res);
  };
  const signal = wallTimeoutMs ? AbortSignal.timeout(wallTimeoutMs) : undefined;
  signal?.addEventListener('abort', () => onStep(`wall timeout ${wallTimeoutMs}ms`));
  const req = https.get(url, { signal }, (res) => {
    onStep('response headers');
    res.resume();
    res.on('end', () => finish(null, { status: res.statusCode }));
  });
  req.on('socket', (socket) => {
    socket.on('lookup', () => onStep('dns'));
    socket.on('connect', () => onStep('tcp connect'));
    socket.on('secureConnect', () => onStep('tls'));
  });
  req.on('finish', () => onStep('request sent'));
  if (timeoutMs) {
    req.setTimeout(timeoutMs, () => {
      onStep(`timeout ${timeoutMs}ms`);
      req.destroy(Object.assign(new Error(`timeout ${timeoutMs}ms`), { code: 'ETIMEDOUT' }));
    });
  }
  req.on('error', (err) => finish(err));
  return req;
}
