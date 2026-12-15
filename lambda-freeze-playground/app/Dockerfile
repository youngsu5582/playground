# AWS 공식 Node.js Lambda 베이스 이미지 — 런타임 클라이언트와 로컬 에뮬레이터(RIE)가 들어 있다
FROM public.ecr.aws/lambda/nodejs:22

COPY index.mjs ${LAMBDA_TASK_ROOT}/
COPY lib/ ${LAMBDA_TASK_ROOT}/lib/

CMD ["index.handler"]
