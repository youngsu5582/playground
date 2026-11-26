import java.lang.management.BufferPoolMXBean;
import java.lang.management.ManagementFactory;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.List;

import io.netty.buffer.ByteBuf;
import io.netty.buffer.PooledByteBufAllocator;
import io.netty.buffer.PooledByteBufAllocatorMetric;

/**
 * 레슨 2 — Direct memory 가 어떻게 동작하나 (JDK 의 계산 + Netty 풀).
 *
 * 실행: JAVA_OPTS="-XX:MaxDirectMemorySize=64m" ./run.sh Lesson02DirectMemory [1|2|3]   (인자가 없으면 전부)
 *
 * 세 파트
 *   파트 1) JDK: 직접 버퍼 하나하나가 "한도"에 계상된다. 넘기면 OOM, 그 실패에는 시간이 걸린다.
 *   파트 2) Netty 풀: 버퍼가 아니라 "청크(상자)" 단위로 한도에 계상된다. 칸 하나가 상자를 묶는다.
 *   파트 3) 우리 사건의 재현: 풀이 한도까지 차면 "Cannot reserve 524288 bytes" 로 실패한다.
 */
public class Lesson02DirectMemory {

	static final BufferPoolMXBean DIRECT = ManagementFactory.getPlatformMXBeans(BufferPoolMXBean.class)
			.stream().filter(b -> b.getName().equals("direct")).findFirst().orElseThrow();

	static String mib(long bytes) {
		return String.format("%.2f MiB", bytes / 1024.0 / 1024.0);
	}

	/** JDK 가 "직접 메모리로 예약했다"고 세는 양 (한도와 비교되는 값). */
	static String jdkReserved() {
		return mib(DIRECT.getMemoryUsed());
	}

	static void title(String s) {
		System.out.println();
		System.out.println("=== " + s + " ===");
	}

	public static void main(String[] args) throws Exception {
		// Netty 풀 설정: 상자(청크)를 512 KiB 로, 구역(arena)은 1개로, 스레드 캐시는 끈다 (관찰하기 쉽게)
		System.setProperty("io.netty.allocator.maxOrder", "6");
		System.setProperty("io.netty.allocator.numDirectArenas", "1");
		System.setProperty("io.netty.allocator.numHeapArenas", "0");
		System.setProperty("io.netty.allocator.smallCacheSize", "0");
		System.setProperty("io.netty.allocator.normalCacheSize", "0");

		String limit = ManagementFactory.getRuntimeMXBean().getInputArguments().stream()
				.filter(a -> a.startsWith("-XX:MaxDirectMemorySize")).findFirst().orElse("(지정 안 함: 기본값)");
		System.out.println("JVM 옵션: " + limit);

		String which = args.length > 0 ? args[0] : "all";
		if (which.equals("1") || which.equals("all")) {
			part1();
		}
		if (which.equals("2") || which.equals("all")) {
			part2();
		}
		if (which.equals("3") || which.equals("all")) {
			part3();
		}
	}

	// ---------------------------------------------------------------------------------------
	static void part1() {
		title("파트 1: JDK 의 계산 — 직접 버퍼 하나마다 한도에 계상된다");
		System.out.println("시작   | JDK 예약량 = " + jdkReserved());

		List<ByteBuffer> hold = new ArrayList<>();
		for (int i = 1; i <= 3; i++) {
			hold.add(ByteBuffer.allocateDirect(8 * 1024 * 1024));
			System.out.println("8 MiB 버퍼 " + i + "개 할당 | JDK 예약량 = " + jdkReserved());
		}

		System.out.println("-- 한도를 넘을 때까지 8 MiB 씩 계속 할당 (참조를 쥐고 있다)");
		long failedNs = 0;
		String message = "";
		try {
			while (true) {
				hold.add(ByteBuffer.allocateDirect(8 * 1024 * 1024));
			}
		}
		catch (OutOfMemoryError e) {
			message = e.getMessage();
		}
		System.out.println("할당 성공 개수 = " + hold.size() + "  (" + mib((long) hold.size() * 8 * 1024 * 1024) + ")");
		System.out.println("OOM 메시지     = " + message);

		// 실패 한 번에 얼마나 걸리나: 한도가 찬 상태에서 다시 한 번 시도해서 잰다
		long t = System.nanoTime();
		try {
			ByteBuffer.allocateDirect(8 * 1024 * 1024);
		}
		catch (OutOfMemoryError e) {
			failedNs = System.nanoTime() - t;
		}
		System.out.println("실패한 할당 1회에 걸린 시간 = " + failedNs / 1_000_000 + " ms  (JDK 가 GC 를 한 번 돌리고 잠깐씩 기다린 뒤 포기한다)");

		System.out.println("-- 참조를 모두 놓고 GC 를 돌리면?");
		hold.clear();
		System.gc();
		sleepQuietly(300);
		System.out.println("참조 해제 + GC 후 | JDK 예약량 = " + jdkReserved() + "  (JDK 직접 버퍼는 GC 가 회수한다)");
	}

	// ---------------------------------------------------------------------------------------
	static void part2() {
		title("파트 2: Netty 풀 — 한도에는 '상자(청크)' 단위로 계상된다");
		PooledByteBufAllocator alloc = new PooledByteBufAllocator(true);
		PooledByteBufAllocatorMetric m = alloc.metric();
		System.out.println("청크(상자) 크기 = " + mib(m.chunkSize()) + " , 직접 구역(arena) 수 = " + m.numDirectArenas());
		System.out.println("시작   | JDK 예약량 = " + jdkReserved() + " | Netty 가 가진 상자 총량 = " + mib(m.usedDirectMemory()));

		System.out.println();
		System.out.println("-- 시나리오 2-A: 상자의 25% 도 안 쓴 채 모두 반납하면?");
		ByteBuf a = alloc.directBuffer(1024);
		System.out.println("1 KiB 버퍼 1개 할당 | JDK 예약량 = " + jdkReserved() + " | 상자 총량 = " + mib(m.usedDirectMemory())
				+ "  <- 1 KiB 가 아니라 상자 한 개(" + mib(m.chunkSize()) + ")가 예약됐다");
		ByteBuf b = alloc.directBuffer(1024);
		ByteBuf c = alloc.directBuffer(1024);
		System.out.println("1 KiB 버퍼 3개째    | JDK 예약량 = " + jdkReserved() + " | 상자 총량 = " + mib(m.usedDirectMemory())
				+ "  <- 같은 상자의 다른 칸을 썼으므로 늘지 않는다");
		b.release();
		c.release();
		a.release();
		sleepQuietly(100);
		System.out.println("3개 모두 release    | JDK 예약량 = " + jdkReserved() + " | 상자 총량 = " + mib(m.usedDirectMemory())
				+ "  <- 상자가 완전히 비었는데도 반납되지 않았다 (!)");

		System.out.println();
		System.out.println("-- 시나리오 2-B: 작은 버퍼(1 KiB)를 쓰다 반납하면 상자가 반납될까? (2-A 의 결과 이유)");
		System.out.println("   Netty 는 '작은 버퍼' 를 쓰는 페이지(subpage)를 크기 등급마다 하나는 반납하지 않고 남겨 둔다 (PoolSubpage.free).");
		System.out.println("   그 페이지가 상자 안에 남아 있어서 상자가 '완전히 비는' 일이 없다.");

		System.out.println();
		System.out.println("-- 시나리오 2-C: 큰 버퍼(64 KiB)로 상자를 쓰고 모두 반납하면?");
		PooledByteBufAllocator alloc2 = new PooledByteBufAllocator(true);
		PooledByteBufAllocatorMetric m2 = alloc2.metric();
		long before = DIRECT.getMemoryUsed();
		List<ByteBuf> hold = new ArrayList<>();
		for (int i = 0; i < 4; i++) { // 64 KiB x 4 = 256 KiB = 상자(512 KiB)의 50%
			hold.add(alloc2.directBuffer(64 * 1024));
		}
		System.out.println("64 KiB 버퍼 4개 할당(상자의 50%) | 이 풀이 예약한 양 = " + mib(DIRECT.getMemoryUsed() - before)
				+ " | 상자 총량 = " + mib(m2.usedDirectMemory()));
		for (int i = 1; i < 4; i++) {
			hold.get(i).release();
		}
		sleepQuietly(100);
		System.out.println("3개 release (1개는 쥐고 있음)     | 이 풀이 예약한 양 = " + mib(DIRECT.getMemoryUsed() - before)
				+ " | 상자 총량 = " + mib(m2.usedDirectMemory()) + "  <- 칸 하나가 상자를 묶고 있다");
		hold.get(0).release();
		sleepQuietly(100);
		System.out.println("마지막 1개도 release              | 이 풀이 예약한 양 = " + mib(DIRECT.getMemoryUsed() - before)
				+ " | 상자 총량 = " + mib(m2.usedDirectMemory()) + "  <- 큰 버퍼만 쓴 상자는 비면 반납된다");

		System.out.println();
		System.out.println("-- 시나리오 2-D: 큰 버퍼 1개(64 KiB = 상자의 12.5%)만 쓰고 반납하면? (소스의 qInit 규칙 확인)");
		PooledByteBufAllocator alloc3 = new PooledByteBufAllocator(true);
		long before3 = DIRECT.getMemoryUsed();
		ByteBuf only = alloc3.directBuffer(64 * 1024);
		System.out.println("64 KiB 버퍼 1개 할당 | 이 풀이 예약한 양 = " + mib(DIRECT.getMemoryUsed() - before3));
		only.release();
		sleepQuietly(100);
		System.out.println("release              | 이 풀이 예약한 양 = " + mib(DIRECT.getMemoryUsed() - before3)
				+ "  <- 상자를 25% 도 쓴 적 없으면 비어도 남는다 (새 상자가 놓이는 qInit 은 비워도 반납하지 않는다)");

		System.out.println();
		System.out.println("-- 참고: 풀을 가리키는 변수를 버리고 GC 를 돌리면 남은 상자가 돌아올까?");
		alloc = null;
		m = null;
		alloc2 = null;
		m2 = null;
		System.gc();
		sleepQuietly(300);
		System.out.println("풀 변수를 모두 버린 뒤 GC | JDK 예약량 = " + jdkReserved()
				+ "  <- GC 를 돌려도 남은 상자는 돌아오지 않았다 (이유는 확인하지 않았다. 풀은 앱 수명 동안 산다고 보는 것이 안전하다)");
	}

	// ---------------------------------------------------------------------------------------
	static void part3() {
		title("파트 3: 우리 사건의 재현 — 풀을 한도까지 채우면");
		PooledByteBufAllocator alloc = new PooledByteBufAllocator(true);
		PooledByteBufAllocatorMetric m = alloc.metric();
		List<ByteBuf> hold = new ArrayList<>();
		String message = "";
		try {
			while (true) {
				// 각 상자(512 KiB)에 칸을 하나씩이 아니라 전부 채워 가며 할당 (16 KiB 짜리 = TLS 레코드 크기쯤)
				hold.add(alloc.directBuffer(16 * 1024));
			}
		}
		catch (OutOfMemoryError e) {
			message = e.getMessage();
		}
		System.out.println("16 KiB 버퍼 " + hold.size() + "개를 쥔 상태에서 실패");
		System.out.println("Netty 상자 총량 = " + mib(m.usedDirectMemory()) + " , JDK 예약량 = " + jdkReserved());
		System.out.println("OOM 메시지 = " + message);
		System.out.println("-> 새 상자(" + mib(m.chunkSize()) + ")를 예약하려는데 '한도 - 이미 예약량' 이 그보다 작아서 실패한다.");
		System.out.println("   운영 로그의 'Cannot reserve 524288 bytes of direct buffer memory' 와 같은 모양이다.");

		hold.forEach(ByteBuf::release);
	}

	static void sleepQuietly(long ms) {
		try {
			Thread.sleep(ms);
		}
		catch (InterruptedException ignored) {
		}
	}
}
