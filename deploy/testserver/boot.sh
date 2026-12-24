#!/usr/bin/env bash
# 서버가 켜질 때 systemd(jiwongak-boot)가 부른다. 임베딩 서버가 준비된 뒤 API를 다시 띄우고 준비 상태를 확인한다.
# (컨테이너는 Docker가 알아서 켜지만, API가 임베딩 서버보다 먼저 뜨면 벡터 검색 없이 돌 수 있다)
set -euo pipefail
cd "$(dirname "$0")/../.."
[ -f .deploy_image ] || { echo "아직 배포 전이라 할 일이 없다"; exit 0; }
API_IMAGE="$(cat .deploy_image)"
export API_IMAGE
compose() { docker compose --env-file .env -f deploy/aws/docker-compose.yml -f deploy/testserver/docker-compose.yml "$@"; }
if grep -q '^COMPOSE_PROFILES=.*embed' .env; then compose up -d --no-build --wait --wait-timeout 300 embed; fi
compose up -d --no-build
compose restart api
end=$((SECONDS + 240))
while [ "$SECONDS" -lt "$end" ]; do
  compose exec -T api python - < deploy/aws/ready_check.py >/dev/null 2>&1 && { echo "준비 완료: 부팅 뒤 $(cut -d. -f1 /proc/uptime)초"; exit 0; }
  sleep 3
done
echo "!! 준비 확인 실패"; exit 1
