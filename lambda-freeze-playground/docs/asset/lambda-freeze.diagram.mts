// Lambda 얼리기 — 그림 8장. 실행: node lambda-freeze.diagram.mts [출력 폴더]
// 근거: AWS 실행 환경 수명주기 문서 · 운영 베이스 이미지 /var/runtime/index.mjs · T2 · T5-2 · T5-8 실행 로그(2026-12-15) · 사건 로그
import { Drawing } from '/Users/iyeongsu/.claude/skills/excalidraw-diagram/lib/excalidraw.ts';

const OUT = process.argv[2] ?? import.meta.dirname;
const file = (n: string, title: string) => `${OUT}/Lambda 얼리기 그림 ${n} - ${title}.excalidraw.md`;

// ───────────────────────── 01 실행 환경 구조 ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 실행 환경 구조', 'Lambda 는 프로세스 안을 들여다보지 않는다. 세 가지 방법으로만 다룬다');

    const caller = d.box(40, 190, '호출자\nAPI 서버', 'actor');
    const api = d.box(300, 190, '① Runtime API\nnext 의 응답으로\n이벤트를 건넨다', 'existing');
    const freeze = d.box(300, 360, '② freeze / thaw\nCPU 를 끊는다 · 다시 준다', 'existing');
    const reset = d.box(300, 540, '③ reset\n프로세스를 죽이고\n다음 요청 때 다시 띄운다', 'risk');
    d.frame('Lambda 서비스', 'existing', [api, freeze, reset]);

    const runtime = d.box(860, 190, '런타임 루프\n/var/runtime/index.mjs\nnext → 핸들러 → 결과 보고', 'added');
    const handler = d.box(1280, 190, '핸들러\n우리 코드 (index.js)', 'added', { w: 400 });
    const queue = d.box(1280, 380, '이벤트 루프 대기열\n타이머 · 소켓 · 콜백', 'event', { w: 400 });
    const memory = d.box(860, 380, '메모리 · 전역 변수 · /tmp\n요청이 바뀌어도 남는다', 'plain');
    const env = d.frame('실행 환경 = 프로세스 1개', 'added', [runtime, handler, queue, memory]);

    d.connect(caller, api, { label: 'invoke' });
    d.connect(api, runtime, { label: '요청 전달 / 결과 받기' });
    d.connect(runtime, handler, { label: 'handler(event)' });
    d.connect(handler, queue, { kind: 'muted', label: '기다리지 않은 일 등록' });
    d.connect(freeze, env, { label: '프로세스 전체 정지 · 재개' });
    d.connect(reset, env, { kind: 'risk', label: '크래시 · 타임아웃이면', from: 'right', to: 'bottom' });

    d.note(40, 720, [
        '· 한 환경은 한 번에 요청 하나만 받는다. 동시에 오면 Lambda 가 환경을 더 띄운다',
        '· 얼려도 메모리 · 소켓 · 대기열은 그대로 남는다 — 실행만 멈춘다',
        '· 로컬 실험은 같은 AWS 이미지 + 에뮬레이터(①) + docker pause(②) 로 이 구조를 흉내 낸다',
    ].join('\n'));
    d.save(file('01', '실행 환경 구조'));
}

// ───────────────────────── 02 런타임 루프 ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 런타임 루프', 'next() 는 함수가 아니라 HTTP GET 이다. 이벤트는 그 응답 본문으로 온다');

    const s = d.sequence(40, 150, [
        ['호출자', 'actor'],
        ['Lambda 서비스\nRuntime API', 'existing'],
        ['런타임 루프\nindex.mjs', 'added'],
        ['핸들러\n우리 코드', 'added'],
    ], { gap: 150 });
    s.msg(2, 1, 'GET /runtime/invocation/next');
    s.note(1, '요청이 생길 때까지\n답하지 않고 붙잡아 둔다 (롱 폴링)', 'event');
    s.msg(0, 1, 'invoke (요청 #1)');
    s.reply(1, 2, '200 OK — 본문 = #1 이벤트');
    s.msg(2, 2, '현재 요청 = #1\n로그 ID · 에러 보고 대상');
    s.msg(2, 3, 'handler(#1 이벤트)');
    s.reply(3, 2, 'return 결과');
    s.msg(2, 1, 'POST /invocation/#1/response');
    s.reply(1, 0, '#1 응답');
    s.msg(2, 1, 'GET /runtime/invocation/next');
    s.note([1, 2], '다시 붙잡혀 대기 — 이 상태에서\nLambda 가 환경을 얼린다', 'existing');
    const bottom = s.end();

    d.note(40, bottom + 30, [
        '· 코드: /var/runtime/index.mjs 1166 (next) · 1168 (로그 ID) · 1171 (에러 보고 대상) · 1173 (핸들러) — nodejs:22.2025.04.03.11',
        '· "현재 요청" 표시는 next 응답을 받은 직후에만 바뀐다. 이것이 그림 05 · 06 의 열쇠다',
    ].join('\n'));
    d.save(file('02', '런타임 루프'));
}

// ───────────────────────── 03 일을 남기고 응답 ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 일을 남기고 응답하면', '핸들러는 끝났다고 보고했지만, 대기열에는 아직 할 일이 남아 있다');

    const handler = d.box(40, 200, '핸들러 #1\n실패 처리 중', 'added');
    const runtime = d.box(400, 200, '런타임 루프\n#1 결과 보고 → next 대기', 'added');
    const lambda = d.box(1120, 200, 'Lambda 장부\n#1 — 끝', 'result');
    const queue = d.box(400, 420, '이벤트 루프 대기열 (남은 일)\n운영: Slack 소켓 + 10초 타임아웃 타이머\nT2: 2초 뒤 throw 하는 타이머', 'event');
    const cb = d.box(400, 620, '콜백\n(err, res) => res.status …\nerr 를 보지 않는다', 'risk');
    d.frame('실행 환경 (프로세스)', 'added', [handler, runtime, queue, cb]);

    d.connect(handler, runtime, { label: 'return 결과' });
    d.connect(runtime, lambda, { label: 'POST response' });
    d.connect(handler, queue, { kind: 'muted', label: 'slack.webhook(…)\n기다리지 않음', from: 'bottom', to: 'left' });
    d.connect(queue, cb, { kind: 'muted', label: '나중에 실행될 것' });

    d.note(40, 800, [
        '· Lambda 가 보는 "끝" = 핸들러가 응답한 순간. 대기열이 비었는지는 보지 않는다',
        '· async 핸들러는 응답이 곧 끝이다 (이벤트 루프를 기다리는 옵션은 콜백 방식 핸들러 전용)',
        '· 이 상태 그대로 얼려진다 → 남은 일은 다음 요청 시간에 실행된다',
    ].join('\n'));
    d.save(file('03', '일을 남기고 응답'));
}

// ───────────────────────── 04 얼리기 타임라인 ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 타임라인', '얼어 있는 동안 타이머 시각은 지나가지만, 실행할 주체가 없다 (실제 Lambda T5-2 · 단위: 초)');

    const t = d.timeline(40, 150, {
        lanes: ['Lambda 장부', '프로세스 실행', '남은 타이머', '"현재 요청" 표시'],
        from: 0,
        to: 12,
        ticks: [0, 2, 4, 6, 8, 10, 12],
        unit: 's',
        width: 1300,
    });
    t.bar(0, 0, 0.6, '#1', 'result');
    t.bar(0, 10.6, 12, '#2', 'existing');
    t.bar(1, 0, 0.6, '실행', 'added');
    t.bar(1, 0.6, 10.6, '얼어 있음 — 코드가 한 줄도 돌지 않는다', 'existing');
    t.bar(1, 10.6, 12, '크래시', 'risk');
    t.bar(2, 0, 2, '2초 대기', 'plain');
    t.bar(2, 2, 10.6, '시각은 지났지만 실행할 주체가 없다', 'event');
    t.bar(2, 10.6, 12, '실행', 'risk');
    t.bar(3, 0, 12, '#1 — 끝까지 바뀌지 않는다 (#2 를 등록하기 전에 죽음)', 'event');
    t.marker(0.6, 'freeze (Lambda 가 얼림)', 'muted');
    t.marker(10.6, '10.6s: thaw + #2 도착 → 밀린 타이머 실행 → exit 129', 'risk');

    d.note(40, t.bottom + 90, [
        '· #1 은 실제로 8ms 였다. 보기 좋게 늘려 그렸다 (타이머는 #1 안에서 걸렸다)',
        '· 타이머는 2초에 터져야 했지만 #2 가 시작한 1ms 뒤에 터졌다',
        '· 로컬에서 docker pause 로 얼려도 같은 모양이다',
    ].join('\n'));
    d.save(file('04', '얼리기 타임라인'));
}

// ───────────────────────── 05 녹는 순간 ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 녹는 순간', '#2 를 받기도 전에 #1 이 남긴 일이 터지고, 프로세스가 죽는다');

    const s = d.sequence(120, 150, [
        ['Lambda 서비스\nRuntime API', 'existing'],
        ['런타임 루프\nindex.mjs', 'added'],
        ['이벤트 루프\n대기열', 'event'],
        ['#2 핸들러', 'added'],
    ], { gap: 150 });
    s.note([0, 2], 'thaw — 프로세스가 다시 CPU 를 받는다', 'existing');
    s.msg(0, 1, '(a) 200 OK — 본문 = #2 이벤트');
    s.note(1, '(a) 는 아직 처리 전\n"현재 요청" 표시 = #1', 'event');
    s.msg(2, 2, '(b) 시각이 지난 타이머 실행\n→ throw');
    s.fail(2, 1, 'uncaughtException');
    s.msg(1, 1, '로그 Uncaught Exception\n줄 맨 앞 ID = #1');
    s.fail(1, 0, 'POST /invocation/#1/error');
    s.fail(0, 1, '400 InvalidRequestID (#1 은 이미 끝남)');
    s.fail(1, 1, 'process.exit(129)');
    s.note([0, 1], '#2 를 넘긴 프로세스가 죽었다\n→ #2 실패 (Runtime.ExitError) · 환경 리셋', 'risk');
    s.note(3, '한 줄도 실행 못 함', 'plain');
    const bottom = s.end();

    d.note(40, bottom + 30, [
        '· (a) 와 (b) 중 무엇이 먼저 돌지는 보장되지 않는다. T2 와 운영 모두 (b) 가 먼저였다',
        '· 코드: uncaughtException → postInvocationError(현재 요청 ID) → process.exit(129)  (index.mjs 1271 · 1227 · 1228)',
    ].join('\n'));
    d.save(file('05', '녹는 순간'));
}

// ───────────────────────── 06 두 장부의 어긋남 ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 두 흐름의 어긋남', 'Lambda 는 #2 를 맡겼는데 프로세스 안은 아직 #1 이다. 그래서 #2 가 누명을 쓴다');

    const grid = d.table(40, 150, {
        cols: ['Lambda 가 보는\n"지금 요청"', '프로세스 안\n"현재 요청" 표시', '일어난 일'],
        rows: ['#1 응답 직후', '얼어 있는 동안', '녹은 직후 (a) 도착', '(b) 남은 일 실행', 'exit 129'],
        cells: [
            [['#1 종결', 'result'], '#1', 'next 대기 · 얼림'],
            ['없음\n(놀고 있는 환경)', '#1', '아무것도 돌지 않는다'],
            ['#2', ['#1 ← 어긋남', 'risk'], '#2 이벤트는 왔지만\n아직 처리 전'],
            ['#2', ['#1', 'risk'], 'Uncaught Exception\n#1 앞으로 보고 → 400'],
            [['#2 실패', 'risk'], '—', 'Runtime.ExitError\n환경 리셋'],
        ],
    });

    const bottom = grid[grid.length - 1][0].bottom;
    d.note(40, bottom + 40, [
        '· Lambda 는 프로세스 안을 보지 않는다. 죽는 순간 맡겨 둔 요청이 #2 뿐이라 실패가 #2 앞으로 기록된다',
        '· 원인(남은 일)은 Lambda 장부 어디에도 없다 — 로그를 함께 봐야만 보인다',
        '· "현재 요청" 표시는 마지막으로 등록된 요청일 뿐, 남은 일을 만든 요청이 아닐 수 있다 — 사건에서는 4개 앞 요청의 웹훅이었다 (그림 08)',
    ].join('\n'));
    d.save(file('06', '두 장부의 어긋남'));
}

// ───────────────────────── 07 고치기 전과 후 ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 고치기 전과 후', '응답 전에 남은 일을 끝내면(await) 다음 요청에 넘어가는 것이 없다');

    const grid = d.table(40, 150, {
        cols: ['응답 뒤\n남는 일', '녹을 때', '다음 요청', 'Slack 알림'],
        rows: ['지금\n안 기다림 + err 무시', '안 기다림 + err 확인', '수정안\nawait + err 확인 + 3초 상한'],
        cells: [
            [['Slack 콜백', 'risk'], ['TypeError\n→ exit 129', 'risk'], ['누명 (실패)', 'risk'], ['유실될 수 있다', 'risk']],
            ['Slack 콜백', '로그만 남김', ['정상', 'result'], ['유실될 수 있다', 'risk']],
            [['없음', 'result'], '해당 없음', ['정상', 'result'], ['응답 전에 전송', 'result']],
        ],
    });

    const bottom = grid[grid.length - 1][0].bottom;
    d.note(40, bottom + 40, [
        '· 대가: 실패한 요청만 Slack 응답 시간만큼(최대 3초) 늦어진다. 성공 요청 · 다른 환경은 그대로',
        '· playground T3 (await 대조군) 이 셋째 줄을 확인하는 실험이다',
    ].join('\n'));
    d.save(file('07', '고치기 전과 후'));
}

// ───────────────────────── 08 재시도가 녹을 때마다 잘린다 (사건) ─────────────────────────
{
    const d = new Drawing();
    d.title('Lambda 얼리기 — 재시도가 녹을 때마다 잘린다', '웹훅 하나가 70초 · 요청 4개를 건너가 C 를 죽였다 (사건 로그 · 11:00:57 = 0초)');

    const t = d.timeline(40, 150, {
        lanes: ['환경을 녹인 요청', '웹훅 시도', '시도의 10초 타이머'],
        from: 0,
        to: 72,
        ticks: [0, 10, 20, 30, 40, 50, 60, 70],
        unit: 's',
        width: 1400,
    });
    // 요청 막대는 보기 좋게 4초로 늘렸다 (실제 0.2~0.6초). 시작 시각은 로그 그대로
    t.bar(0, 0, 4, '실패', 'risk');
    t.bar(0, 18.4, 22.4, '녹임', 'existing');
    t.bar(0, 48.2, 52.2, '녹임', 'existing');
    t.bar(0, 57.5, 61.5, 'B', 'existing');
    t.bar(0, 69.7, 72, 'C', 'risk');
    t.bar(1, 0, 18.4, '1번째 시도 — 얼어서 멈춤', 'event');
    t.bar(1, 18.4, 48.2, '2번째 시도 — 상대에 닿았지만 응답 전에 얼음', 'event');
    t.bar(1, 48.2, 57.5, '3번째 시도', 'event');
    t.bar(1, 57.5, 69.7, '닿았지만 응답 전 얼음', 'event');
    t.bar(2, 0, 10, '10초', 'plain');
    t.bar(2, 18.4, 28.4, '10초', 'plain');
    t.bar(2, 48.2, 58.2, '10초', 'plain');
    t.marker(18.4, '18s 녹음 → 지난 타이머가 1번째를 끊음', 'muted');
    t.marker(48.2, '48s 녹음 → 2번째를 끊음', 'muted');
    t.marker(57.5, '57s B: 아직 10초 전 → 그대로', 'muted');
    t.marker(69.7, '70s C: 3번째까지 끊김 → 콜백 err → exit 129', 'risk');

    d.note(40, t.bottom + 110, [
        '· 시도마다 10초 상한 · 최대 3번 · 재시도 사이 대기 0 (slack-node 0.1.8 기본값)',
        '· 녹는 순간 이미 지난 타이머가 먼저 돌아 그 시도를 끊는다 — 같은 알림이 18s · 57s 에 두 번 올라왔다 (닿고도 응답 전에 얼음, 추정)',
        '· 크래시 줄의 요청 ID 는 B — 마지막으로 등록된 요청일 뿐이다. 요청 막대는 보기 좋게 늘렸다 (실제 0.2~0.6초)',
    ].join('\n'));
    d.save(file('08', '재시도가 녹을 때마다 잘린다'));
}
