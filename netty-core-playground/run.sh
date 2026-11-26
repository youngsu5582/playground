#!/usr/bin/env bash
# 사용: [JAVA_OPTS="-XX:MaxDirectMemorySize=64m"] ./run.sh <클래스명(src 아래 .java)> [인자…]
#   예) JAVA_OPTS="-XX:MaxDirectMemorySize=64m" ./run.sh Lesson02DirectMemory 2
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")"
: "${JAVA_HOME:?JAVA_HOME 을 JDK 21 경로로 지정한다}"
[[ -f classpath.txt ]] || { echo "classpath.txt 가 없다. README 의 '준비' 를 먼저 실행"; exit 2; }
mkdir -p target/classes
"$JAVA_HOME/bin/javac" -nowarn -cp "$(cat classpath.txt)" -d target/classes src/*.java
exec "$JAVA_HOME/bin/java" ${JAVA_OPTS:-} -cp "target/classes:$(cat classpath.txt)" "$@"
