#!/usr/bin/env bash
# 개인 계정용 서버(make_env.py --personal)에서 공고를 새로 받아 바꾼다. 팀 테스트 서버에서는 돌지 않는다.
#   bash deploy/testserver/refresh.sh            # 지금 한 번
#   bash deploy/testserver/refresh.sh --if-due   # 크론용(10분마다): 오늘 아직 성공하지 못했으면 돈다. 실패는 하루 3번까지만 다시 한다
#   bash deploy/testserver/refresh.sh --graph    # 본인 Aura에 그래프만 올린다(deploy.sh가 부른다)
#   bash deploy/testserver/refresh.sh --index    # 벡터 색인만 만든다(OpenAI 임베딩을 켰을 때 deploy.sh가 부른다)
#   bash deploy/testserver/refresh.sh --status   # 마지막 갱신 결과
# 받은 데이터가 검증을 통과해야 바뀌고, 새 데이터로 API가 준비되지 않으면 앞 데이터로 되돌린다. 비밀 값은 출력하지 않는다.
set -uo pipefail
cd "$(dirname "$0")/../.."
MODE="${1:-now}"
STATE=data/pipeline/refresh_state PENDING=data/pipeline/refresh_prev # PENDING: 확인을 마치지 못한 교체의 앞 스냅숏
latest() { cat data/cleaned/LATEST 2>/dev/null || true; }
if [ "$MODE" = "--status" ]; then
  echo "지금 공고: $(latest)"
  echo "마지막 갱신: $(cat "$STATE" 2>/dev/null || echo '기록 없음') (날짜, ok 또는 그날 실패 횟수)"
  tail -n 5 data/pipeline/refresh.log 2>/dev/null
  exit 0
fi
grep -q '^JIWONGAK_PERSONAL=1' .env 2>/dev/null || { echo "!! 개인용 구성이 아니라 돌리지 않는다(운영 DB와 충돌)"; exit 1; }
API_IMAGE="${API_IMAGE:-$(cat .deploy_image 2>/dev/null || true)}"
[ -n "$API_IMAGE" ] || { echo "!! 아직 배포 전이다"; exit 1; }
export API_IMAGE
mkdir -p data/pipeline
BASE=(docker compose --env-file .env -p jiwongak-test -f deploy/aws/docker-compose.yml)
compose() { "${BASE[@]}" -f deploy/testserver/docker-compose.yml "$@"; }
# 덧씌우기 파일이 파이프라인을 막아 두므로 여기서만 기본 구성으로 띄운다. 도구가 Supabase에 쓰지 않게 --personal로만 부른다
# schema.cypher(그래프 색인 정의)는 docs/에 있어 이미지에 없으므로 붙인다. 없으면 Aura 적재가 수십 배 느려진다
SCHEMA=docs/submission/ontology/schema.cypher
job() { "${BASE[@]}" --profile pipeline run --rm -T -v "$PWD/$SCHEMA:/app/$SCHEMA:ro" pipeline python -m "$@" < /dev/null; }

if [ "$MODE" = "--graph" ]; then job tools.pipeline.personal_graph; exit $?; fi
# 색인을 쓰다가 서버가 꺼지면 표시가 남아 다음 색인을 막는다. 잠금을 쥔 채로만 지운다. 덜 바뀐 색인은 해시가 달라 새로 만들어진다
clear_index_mark() { rm -f data/index/*/.writing; }
if [ "$MODE" = "--index" ]; then clear_index_mark; job agent.rag.build_index --batch 100; exit $?; fi

exec 9>/tmp/jiwongak-refresh.lock
flock -n 9 || { [ "$MODE" = "--if-due" ] || echo "!! 배포나 다른 갱신이 돌고 있다"; exit 0; }

ready() { # $1 = 기대 스냅숏
  local end=$((SECONDS + ${2:-240}))
  while :; do
    compose exec -T api python - "$1" < deploy/aws/ready_check.py >/dev/null 2>&1 && return 0
    [ "$SECONDS" -lt "$end" ] || return 1
    sleep 3
  done
}
apply() { # 새 데이터로 API를 다시 띄우고, 안 되면 앞 데이터로 되돌린다
  local prev now
  prev="$(cat "$PENDING")" now="$(latest)"
  if [ "$prev" = "$now" ]; then rm -f "$PENDING"; return 0; fi
  echo "== API 다시 띄움: $prev → $now"
  compose restart api >/dev/null 2>&1
  if ready "$now"; then rm -f "$PENDING"; echo "== OK: 공고 ${now}로 서비스 중"; return 0; fi
  echo "!! 새 공고로 준비되지 않아 ${prev}로 되돌림"
  echo "$prev" > data/cleaned/LATEST.tmp && mv -f data/cleaned/LATEST.tmp data/cleaned/LATEST
  compose restart api >/dev/null 2>&1
  if ready "$prev"; then rm -f "$PENDING"; echo "== 되돌림 OK"; else echo "!! 되돌린 뒤에도 준비되지 않음"; fi
  return 1
}

# 켜지는 중(jiwongak-boot)이면 다음 차례에 한다
if [ "$MODE" = "--if-due" ] && [ "$(systemctl is-active jiwongak-boot 2>/dev/null)" = "activating" ]; then exit 0; fi
if [ -f "$PENDING" ]; then echo "== $(TZ=Asia/Seoul date '+%F %T') 앞 갱신이 끊겨 확인부터 한다"; apply || exit 1; fi

TODAY="$(TZ=Asia/Seoul date +%F)" DAY="" RESULT=""
[ -f "$STATE" ] && read -r DAY RESULT < "$STATE"
[ "$DAY" = "$TODAY" ] || RESULT=0
if [ "$MODE" = "--if-due" ]; then
  [ "$RESULT" != "ok" ] && [ "$RESULT" -lt 3 ] || exit 0
  ready "$(latest)" 0 || exit 0
fi
[ "$RESULT" = "ok" ] && RESULT=0
echo "== $(TZ=Asia/Seoul date '+%F %T') 공고 갱신 시작(지금 $(latest))"
echo "$TODAY $((RESULT + 1))" > "$STATE" # 도중에 꺼져도 한 번으로 센다
latest > "$PENDING"
clear_index_mark
job tools.pipeline.daily --personal --cleanup
RC=$?
apply || exit 1
case "$RC" in
  0) echo "$TODAY ok" > "$STATE" ;;
  2) echo "$TODAY ok" > "$STATE"; echo "!! 공고는 바뀌었지만 그래프나 Aura 단계가 실패했다. data/pipeline/runs/의 마지막 pipeline.log를 본다" ;;
  *) echo "!! 갱신 실패(rc=$RC). 앞 공고 $(latest)로 계속 서비스한다"; exit "$RC" ;;
esac
