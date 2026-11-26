# netty-core-playground

JDK Direct memory 와 Netty 풀(`PooledByteBufAllocator`)이 메모리를 잡고 돌려주는 방식을 직접 확인하는 실험.
블로그 글 「Netty 의 Direct memory 는 왜 돌아오지 않나」 에서 쓴 코드와 출력이다.

| 파트 | 확인하는 것 |
|---|---|
| 1 | JDK Direct 버퍼는 하나마다 한도에 잡히고, 한도에 닿은 할당은 GC 와 대기 뒤 `OutOfMemoryError` 로 실패한다 |
| 2 | Netty 풀은 한도에 청크 단위로 잡히고, 청크는 조건이 맞을 때만 해제된다 |
| 3 | 풀이 한도까지 차면 새 청크를 받지 못해 실패한다 |

관찰하기 쉽게 풀 설정을 바꿔 둔다 (`Lesson02DirectMemory.main` 첫머리): 청크 512 KiB(`maxOrder=6`) · direct 구역(arena) 1개 · 스레드 캐시 끔.

## 환경

- JDK 21 (`out/` 의 출력은 21.0.6 · macOS arm64)
- Netty 4.1.135.Final · reactor-netty 1.2.18 · reactor-core 3.7.19 (`pom.xml`)

## 준비 (최초 1회)

```sh
mvn -q org.apache.maven.plugins:maven-dependency-plugin:3.7.1:build-classpath -Dmdep.outputFile=classpath.txt
```

## 실행

`JAVA_HOME` 을 JDK 21 로 지정한 뒤:

```sh
JAVA_OPTS="-XX:MaxDirectMemorySize=64m" ./run.sh Lesson02DirectMemory      # 세 파트 모두
JAVA_OPTS="-XX:MaxDirectMemorySize=64m" ./run.sh Lesson02DirectMemory 2    # 파트 2 만
```

`out/lesson02-part1~3.txt` 가 글에 쓴 실행 결과다. 파트 1 의 실패 시간(539 ms)처럼 실행마다 조금씩 다른 값이 있다.
