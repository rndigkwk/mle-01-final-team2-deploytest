#!/usr/bin/env bash
# 이 PC(Git Bash)에서 코드·데이터·모델·.env.testserver을 테스트 서버로 올리고 배포한다. 저장소 루트에서 실행한다.
#   bash deploy/testserver/push.sh <서버 IP> [--with-data]
# --with-data: 판정 데이터와 임베딩 모델도 올린다(처음 한 번, 데이터가 바뀌었을 때)
set -euo pipefail
IP="${1:?서버 IP를 주세요}"
cd "$(dirname "$0")/../.."
KEY="${TEST_SSH_KEY:-$HOME/.ssh/jiwongak_test}"
SSH=(ssh -i "$KEY" -o StrictHostKeyChecking=accept-new "ubuntu@$IP")
[ -f .env.testserver ] || { echo "!! .env.testserver이 없다(make_env.py로 만든다)"; exit 1; }
git diff --quiet HEAD -- api agent config tools deploy || { echo "!! 커밋하지 않은 코드 변경이 있다. 커밋한 뒤 다시 돌린다"; exit 1; }
TAG="$(git rev-parse --short HEAD)-$(date +%m%d%H%M)"

"${SSH[@]}" 'cloud-init status --wait >/dev/null; docker version --format "docker {{.Server.Version}} {{.Server.Arch}}"; mkdir -p ~/jiwongak'
# 커밋된 파일만 보낸다. autocrlf를 꺼야 윈도우에서도 셸 스크립트 줄바꿈이 LF로 간다
git -c core.autocrlf=false archive --format=tar.gz HEAD api agent config tools deploy requirements.lock.txt requirements-pipeline.txt .dockerignore docs/submission/ontology/schema.cypher \
  | "${SSH[@]}" 'tar -xzf - -C ~/jiwongak'
if [ "${2:-}" = "--with-data" ]; then
  DATA="${TEST_DATA_TGZ:-}" # 운영 서버에서 받은 최신 묶음이 있으면 그것을 쓴다
  if [ -z "$DATA" ]; then
    DATA=dist/jiwongak-data.tar.gz
    mkdir -p dist
    git -c core.autocrlf=false archive --format=tar.gz -o "$DATA" HEAD data/cleaned/LATEST "data/cleaned/$(git show HEAD:data/cleaned/LATEST | tr -d '\r\n')" \
      data/goldsets/conditions/v1.1 data/reviews/requirements data/ref data/graph "data/지원사업_법령" "data/사전"
  fi
  # 데이터를 바꾸면 오늘 갱신 기록을 지워 자동 갱신이 다시 돌게 한다
  "${SSH[@]}" 'sudo chown -R "$(id -u):$(id -g)" ~/jiwongak/data 2>/dev/null; tar -xzf - -C ~/jiwongak && rm -f ~/jiwongak/data/pipeline/refresh_state ~/jiwongak/data/pipeline/refresh_prev' < "$DATA"
  # 임베딩 서버를 쓰는 구성만 모델을 올린다(개인용 구성에는 없다)
  if grep -q '^COMPOSE_PROFILES=.*embed' .env.testserver; then tar -cf - data/models/jiwongak-embeddinggemma-2-ft-nat | "${SSH[@]}" 'tar -xf - -C ~/jiwongak'; fi
fi
"${SSH[@]}" 'umask 077; cat > ~/jiwongak/.env' < .env.testserver
"${SSH[@]}" "cd ~/jiwongak && bash deploy/testserver/deploy.sh $TAG"
