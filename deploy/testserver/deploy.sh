#!/usr/bin/env bash
# 테스트 서버 안에서 이미지를 만들고 띄운 뒤 준비 상태를 확인한다. 이 PC에서는 push.sh가 대신 부른다.
#   bash deploy/testserver/deploy.sh <태그>
# 실패하면 앞 이미지로 되돌리고 종료 코드 1로 끝난다. 비밀 값은 출력하지 않는다.
set -euo pipefail
TAG="${1:?이미지 태그를 주세요}"
cd "$(dirname "$0")/../.."
[ -f .env ] || { echo "!! .env가 없다"; exit 1; }
[ -f data/cleaned/LATEST ] || { echo "!! data/cleaned/LATEST가 없다"; exit 1; }
EMBED="" # 개인용 구성(make_env.py --personal)은 임베딩 서버 없이 뜬다
if grep -q '^COMPOSE_PROFILES=.*embed' .env; then EMBED=embed; fi
[ -z "$EMBED" ] || [ -d data/models/jiwongak-embeddinggemma-2-ft-nat ] || { echo "!! 임베딩 모델이 없다(data/models)"; exit 1; }

IMAGE="jiwongak-api:$TAG"
PREV="$(cat .deploy_image 2>/dev/null || true)"
compose() { docker compose --env-file .env -f deploy/aws/docker-compose.yml -f deploy/testserver/docker-compose.yml "$@"; }
export API_IMAGE="$IMAGE"
compose config --quiet 2>/dev/null || { echo "!! compose 구성이나 .env를 읽지 못했다"; exit 1; }

# 공고 갱신(refresh.sh)과 겹치지 않게 한다
exec 9>/tmp/jiwongak-refresh.lock
flock -w 1800 9 || { echo "!! 공고 갱신이 30분 넘게 끝나지 않는다"; exit 1; }

# 컨테이너는 1000번 사용자로 돈다
mkdir -p data/reviews
sudo chown -R 1000:1000 data/reviews

compose build api $EMBED

PERSONAL=""
mkdir -p data/pipeline
if grep -q '^JIWONGAK_PERSONAL=1' .env; then PERSONAL=1; fi
# API는 뜰 때 그래프를 읽으므로 본인 Aura를 먼저 채운다. 실패해도 그래프 없이 서비스한다
if [ -n "$PERSONAL" ] && grep -q '^NEO4J_URI=.' .env; then
  if bash deploy/testserver/refresh.sh --graph > data/pipeline/graph.log 2>&1; then echo "== Aura 적재 OK"; else
    echo "!! Aura 적재 실패(그래프 없이 계속한다)"; grep '!!' data/pipeline/graph.log || tail -n 15 data/pipeline/graph.log; fi
fi

# 벡터 색인도 API가 뜰 때 읽는다. 앞에 만든 벡터는 다시 쓰고 바뀐 것만 OpenAI에 보낸다. 실패하면 단어 검색만 한다
if [ -n "$PERSONAL" ] && grep -q '^EMBED_MODEL=.' .env; then
  if bash deploy/testserver/refresh.sh --index > data/pipeline/index.log 2>&1; then echo "== 벡터 색인 OK"; else
    echo "!! 벡터 색인 실패(단어 검색만으로 계속한다)"; tail -n 5 data/pipeline/index.log; fi
fi

ready() {
  local end=$((SECONDS + 240)) why=""
  while [ "$SECONDS" -lt "$end" ]; do
    why="$(compose exec -T api python - < deploy/aws/ready_check.py 2>/dev/null)" && return 0
    sleep 3
  done
  echo "!! 준비 확인 실패: ${why:-컨테이너가 뜨지 않음}"
  return 1
}

# API는 뜰 때 임베딩 서버와 벡터를 찾으므로 임베딩 서버를 먼저 준비한다
if { [ -z "$EMBED" ] || compose up -d --no-build --wait --wait-timeout 300 embed; } && compose up -d --no-build --remove-orphans && ready; then
  echo "$IMAGE" > .deploy_image
  echo "== OK: $IMAGE"
  compose ps --format 'table {{.Service}}\t{{.Status}}'
  # 공고 자동 갱신 예약(개인용이고 수집 키가 있을 때만). 서버가 켜져 있는 동안 10분마다 보고 하루 한 번 돈다
  CRON="$(crontab -l 2>/dev/null | grep -v jiwongak-refresh || true)"
  if [ -n "$PERSONAL" ] && grep -q '^BIZINFO_API_KEY=.' .env; then
    CRON="$CRON
*/10 * * * * cd $PWD && bash deploy/testserver/refresh.sh --if-due >> $PWD/data/pipeline/refresh.log 2>&1 # jiwongak-refresh"
    mkdir -p data/pipeline
    echo "== 공고 자동 갱신: 켬(하루 한 번)"
  fi
  printf '%s\n' "$CRON" | sed '/^$/d' | crontab -
  exit 0
fi
echo "!! 배포 실패. 최근 로그(설정 값은 가림):"
compose logs --tail 40 api 2>&1 | sed -E 's/input_value=.*/input_value=<가림>/' || true
if [ -n "$PREV" ] && [ "$PREV" != "$IMAGE" ]; then
  echo "== 앞 이미지로 되돌림: $PREV"
  export API_IMAGE="$PREV"
  compose up -d --no-build && ready && echo "== 되돌림 OK"
fi
exit 1
