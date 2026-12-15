// 웹 요청 실험의 상대 — 함수 URL 로 받은 요청을 delayMs 만큼 붙잡았다가 200 으로 답한다.
// 받은 시각 · 답한 시각을 남겨, 보낸 쪽이 얼어 있는 동안 요청이 여기까지 왔는지 본다.
export const handler = async (event = {}) => {
  const delayMs = Number(event.queryStringParameters?.delayMs ?? 3000);
  console.log(`[slow] received delayMs=${delayMs}`);
  await new Promise((resolve) => setTimeout(resolve, delayMs));
  console.log('[slow] responding 200');
  return { statusCode: 200, body: JSON.stringify({ ok: true, delayMs }) };
};
