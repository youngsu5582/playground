// requestretry 의 시도마다 시작 · 끝을 로그로 남긴다 — 동작은 바꾸지 않는다.
// requestretry 는 시도할 때마다 Request.request 를 다시 찾아 부르므로, 그 자리를 한 번 감싸 두면 재시도까지 잡힌다.
// 프로세스당 한 번만 감싼다 (되돌리지 않는다 — 녹은 뒤의 재시도도 로그에 남아야 한다)
export function traceRetry(requestretry, onStep) {
  if (requestretry.Request.request.traced) return;
  const original = requestretry.Request.request;
  let attempt = 0;
  const traced = function (options, callback) {
    const n = ++attempt;
    onStep(`attempt ${n} start`);
    return original.call(this, options, function (err, res) {
      const why = err ? `${err.code ?? ''}${err.connect ? '(connect)' : ''} ${err.message}` : null;
      onStep(`attempt ${n} end err=${why} status=${res?.statusCode}`);
      return callback.apply(this, arguments);
    });
  };
  traced.traced = true;
  requestretry.Request.request = traced;
}
