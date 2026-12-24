#!/usr/bin/env bash
# 테스트 서버를 켜고 끈다. 이 PC에서 aws login 뒤에 쓴다. 매일 18시(한국 시간)에는 자동으로 꺼진다.
#   bash deploy/testserver/power.sh on|off|status
set -euo pipefail
export AWS_PAGER=""
cd "$(dirname "$0")/../../infra/terraform-aws-test"
ID="$(terraform output -raw instance_id)" URL="https://$(terraform output -raw api_domain)/health/ready"
case "${1:-status}" in
  on)
    aws ec2 start-instances --instance-ids "$ID" --query 'StartingInstances[0].CurrentState.Name' --output text
    end=$((SECONDS + 600))
    until curl -fs -m 10 -o /dev/null "$URL"; do
      [ "$SECONDS" -lt "$end" ] || { echo "!! 10분 안에 준비되지 않았다"; exit 1; }
      sleep 5
    done
    echo "준비 완료: ${SECONDS}초" ;;
  off) aws ec2 stop-instances --instance-ids "$ID" --query 'StoppingInstances[0].CurrentState.Name' --output text ;;
  status) aws ec2 describe-instances --instance-ids "$ID" --query 'Reservations[0].Instances[0].State.Name' --output text ;;
  *) echo "on, off, status 중 하나"; exit 2 ;;
esac
