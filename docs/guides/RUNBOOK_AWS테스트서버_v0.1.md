# AWS 테스트 서버(필요한 날만 켜기) 절차 v0.1

2026-12-24 작성. 운영과 따로 떨어진 API 서버를 AWS에 두고, **필요한 날 직접 켜고 매일 18시에 자동으로 끄는** 구성이다. 오라클 무료 티어는 서버 자리가 나지 않아 접었다([기록](RUNBOOK_오라클배포_v0.1.md)). 비밀 값과 Pod 주소는 적지 않는다.

## 1. 구성

| 구성 요소 | 기존 운영 | 테스트 서버 |
|---|---|---|
| API·임베딩·Caddy | EC2 `jiwongak-api`(t3.medium) | EC2 `jiwongak-test`(t3.medium, 디스크 30GB) |
| 네트워크·상태 파일 | `infra/terraform` | `infra/terraform-aws-test`(VPC·고정 IP·상태 파일 모두 따로) |
| API 주소 | `api.jiwongak.site` | `<고정 IP를 -로 이은 것>.sslip.io` |
| 웹 | Vercel `jiwongak` | Vercel `jiwongak-test` |
| LLM | RunPod vLLM | 같은 Pod(동시 요청 8개를 나눠 쓴다) |
| DB | Supabase·Neo4j Aura | 같은 DB |
| 데이터 수집·알림 메일 | EC2 크론 | **돌리지 않는다** |

- 검수 큐와 오류 제보는 서버 파일에 저장하고 Langfuse 기록은 끈다. 일일 파이프라인 컨테이너는 실행해도 바로 끝난다(`deploy/testserver/docker-compose.yml`)
- **남는 공유:** 로그인 사용자의 프로필·저장 공고·대화·동의 기록은 운영과 같은 Supabase 표에 쓰인다

## 2. 켜고 끄기

이 PC의 Git Bash에서 `aws login`을 한 뒤 실행한다.

```bash
bash deploy/testserver/power.sh on        # 켜고 API가 준비될 때까지 기다린다
bash deploy/testserver/power.sh status
bash deploy/testserver/power.sh off       # 18시 전에 끄고 싶을 때
```

- **끄기는 매일 18시(한국 시간)에 자동이다**(EventBridge Scheduler `jiwongak-test-stop`)
- 자동 켜기(09시) 예약도 만들어 두었지만 꺼 놓았다. 켜려면 `terraform.tfvars`에 `auto_start = true`를 넣고 `terraform apply`. 평일만이면 `start_cron = "cron(0 9 ? * MON-FRI *)"`도 넣는다
- 켜지면 systemd(`jiwongak-boot`)가 임베딩 서버를 먼저 준비하고 API를 띄운다. 서버에서 `journalctl -u jiwongak-boot`로 본다
- RunPod Pod는 이 예약과 상관없이 켜 둔 시간만큼 요금이 나온다. Pod가 꺼져 있으면 답변은 OpenAI로 넘어간다

## 3. 요금(서울, 2026-12-24 확인)

| 항목 | 단가 | 월 10일(9시간씩) | 매일 |
|---|---|---|---|
| t3.medium | $0.052/시간 | $4.7 | $14.0 |
| 고정 IP | $0.005/시간(꺼져 있어도) | $3.7 | $3.7 |
| 디스크 gp3 30GB | 약 $0.09/GB·월(꺼져 있어도) | $2.7 | $2.7 |
| 합계(전송량 제외) | | **약 $11** | 약 $20 |

기존 운영 서버 요금과 별개로 더해진다.

## 4. 서버 만들기(한 번)

```bash
ssh-keygen -t ed25519 -f ~/.ssh/jiwongak_test -N "" -C jiwongak-test
cd infra/terraform-aws-test
echo "ssh_cidr = \"$(curl -s https://checkip.amazonaws.com)/32\"" > terraform.tfvars
terraform init
terraform plan -out tfplan    # 처음이면 14 to add, 0 to change, 0 to destroy
terraform apply tfplan
```

- 이 PC의 공인 IP가 바뀌면 SSH가 막힌다. `ssh_cidr`를 고치고 다시 apply한다
- IAM 역할 `jiwongak-test-scheduler`는 이 서버 한 대를 켜고 끄는 권한만 가진다(사용자 승인 2026-12-24)
- 상태 파일(`terraform.tfstate`)은 이 PC에만 있다. 잃어버리면 콘솔에서 손으로 지워야 한다

## 5. API 배포

```bash
hf download blanden77/jiwongak-embeddinggemma-2-ft-nat --local-dir data/models/jiwongak-embeddinggemma-2-ft-nat   # 처음 한 번

python deploy/testserver/make_env.py --api-domain <api_domain> \
  --web-origin https://<Vercel 주소> --vllm-base-url https://<pod-id>-8000.proxy.runpod.net/v1

TEST_DATA_TGZ=<운영에서 받은 묶음.tar.gz> bash deploy/testserver/push.sh <서버 IP> --with-data    # 처음, 데이터를 바꿀 때
bash deploy/testserver/push.sh <서버 IP>                                                          # 코드·설정만 바꿨을 때
```

- `make_env.py`는 API에 필요한 값만 고른다. 수집 키, HF·GitHub 토큰, DB 비밀번호는 보내지 않는다
- `push.sh`는 커밋된 코드만 보내고 이미지는 서버에서 만든다. 준비 확인에 실패하면 앞 이미지로 되돌린다
- 파이프라인을 돌리지 않으므로 데이터는 저절로 새로워지지 않는다
- Pod를 새로 만들어 주소가 바뀌면 `make_env.py`부터 다시 한다

## 6. 웹

Vercel `jiwongak-test`: 저장소는 포크의 `main`, Root Directory `web`, 환경 변수 `API_BASE_URL=https://<api_domain>`. 주소는 `https://jiwongak-test.vercel.app`이고 누구나 열 수 있다.

사이트 로그인을 쓰려면 Supabase → Authentication → URL Configuration → Redirect URLs에 새 Vercel 주소를 **추가**한다. 기존 주소와 Site URL은 바꾸지 않는다.

## 7. 확인

| 확인 | 방법 | 정상 |
|---|---|---|
| 준비 상태 | `/health/ready` | `status: ready` |
| 데이터 | `/api/meta` | 올린 스냅숏 번호 |
| 벡터·그래프 | `/health/index` | `dense: true`, `source: supabase`, `graph_boost.index: neo4j` |
| LLM | `/health/llm` | `vllm_primary`·`vllm_notice`가 `true` |
| 실제 답변 | 공고 질문 한 번 | 근거가 붙은 답 |
| 기존 운영 | `https://api.jiwongak.site/health/ready` | 배포 전과 같음 |

## 8. 지우기

`infra/terraform-aws-test`에서 `terraform destroy`, Vercel에서 `jiwongak-test` 삭제. 기존 운영은 바뀌지 않는다.

## 9. 진행 기록

| 날짜 | 내용 |
|---|---|
| 2026-12-24 | 서버 생성과 첫 배포(데이터 `20261223_1015`). `/health/ready`·`/health/index`(supabase, neo4j)·`/health/llm` 정상 |
| 2026-12-24 | 서버 안에서 채팅 경로를 직접 불러 확인: 지원사업 찾기 12.0초(`vllm_primary`), 공고 질의 4.7초(`vllm_notice`), 근거 표시됨. 웹에서 로그인해 묻는 것은 확인하지 않았다 |
| 2026-12-24 | 예약을 당겨 시험: 09:40 끄기, 09:43 켜기 모두 제시각에 동작. 켜진 뒤 준비까지 약 1분 15초. 시험 뒤 매일 18시 끄기로 되돌림 |
