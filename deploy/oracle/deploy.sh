#!/usr/bin/env bash
# 오라클 서버(ARM) 안에서 이미지를 만들고 띄운 뒤 준비 상태를 확인한다. 이 PC에서는 push.sh가 대신 부른다.
#   bash deploy/oracle/deploy.sh <태그>
# 실패하면 앞 이미지로 되돌리고 종료 코드 1로 끝난다. 비밀 값은 출력하지 않는다.
set -euo pipefail
TAG="${1:?이미지 태그를 주세요}"
cd "$(dirname "$0")/../.."
[ "$(uname -m)" = aarch64 ] || { echo "!! ARM(aarch64) 서버가 아니다"; exit 1; }
[ -f .env ] || { echo "!! .env가 없다"; exit 1; }
[ -f data/cleaned/LATEST ] || { echo "!! data/cleaned/LATEST가 없다"; exit 1; }
[ -d data/models/jiwongak-embeddinggemma-2-ft-nat ] || { echo "!! 임베딩 모델이 없다(data/models)"; exit 1; }

IMAGE="jiwongak-api:$TAG"
PREV="$(cat .deploy_image 2>/dev/null || true)"
compose() { docker compose --env-file .env -f deploy/aws/docker-compose.yml -f deploy/oracle/docker-compose.yml "$@"; }
export API_IMAGE="$IMAGE"
compose config --quiet 2>/dev/null || { echo "!! compose 구성이나 .env를 읽지 못했다"; exit 1; }

# 컨테이너는 1000번 사용자로 돈다. 오라클 Ubuntu의 ubuntu 계정은 번호가 다를 수 있다
mkdir -p data/reviews
sudo chown -R 1000:1000 data/reviews

compose build api embed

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
if compose up -d --no-build --wait --wait-timeout 300 embed && compose up -d --no-build --remove-orphans && ready; then
  echo "$IMAGE" > .deploy_image
  echo "== OK: $IMAGE"
  compose ps --format 'table {{.Service}}\t{{.Status}}'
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
