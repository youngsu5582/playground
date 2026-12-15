"""CloudWatch filter-log-events JSON → 한 줄씩 (KST 시각 · 로그 스트림 끝 6자리 · 메시지)"""
import datetime
import json
import sys

KST = datetime.timezone(datetime.timedelta(hours=9))
for e in json.load(sys.stdin)["events"]:
    t = datetime.datetime.fromtimestamp(e["timestamp"] / 1000, KST).strftime("%H:%M:%S.%f")[:-3]
    stream = e["logStreamName"][-6:]
    for i, line in enumerate(e["message"].rstrip().splitlines()):
        print(f"  {t if i == 0 else ' ' * 12}  {stream}  {line[:260]}")
