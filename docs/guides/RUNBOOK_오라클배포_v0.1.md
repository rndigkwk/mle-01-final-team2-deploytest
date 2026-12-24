# 오라클 클라우드 무료 티어 배포 절차 v0.1

> **2026-12-24 중단.** 오사카에 무료 A1 자리가 약 20시간 동안 한 번도 나지 않아 [AWS 테스트 서버](RUNBOOK_AWS테스트서버_v0.1.md)로 바꿨다. 아래의 `deploy/oracle`은 `deploy/testserver`로 옮겼고, 빈자리 대기 스크립트(`wait_capacity.sh`)는 지웠다. 기록으로만 둔다.

2026-12-23 작성. API 서버를 AWS EC2에서 오라클 상시 무료 ARM 서버로 옮기는 절차다. 비밀 값과 Pod 주소는 적지 않는다.

## 1. 구성

| 구성 요소 | 지금 운영 | 오라클 배포 |
|---|---|---|
| API·임베딩·Caddy | AWS EC2 t3.medium(x86) | 오라클 A1.Flex(ARM, 2 OCPU·12GB) |
| API 주소 | `api.jiwongak.site` | `<IP를 -로 이은 것>.sslip.io` |
| 웹 | Vercel `jiwongak` | Vercel 새 프로젝트 `jiwongak-oracle` |
| LLM | RunPod vLLM | 같은 Pod(동시 요청 8개를 나눠 쓴다) |
| DB | Supabase·Neo4j Aura | 같은 DB |
| 데이터 수집·알림 메일 | EC2 크론 | **돌리지 않는다** |

### 기존 운영과 부딪히지 않게 한 것

- AWS용 파일은 그대로 두고 `deploy/oracle/docker-compose.yml`을 겹쳐 쓴다. Terraform 상태도 `infra/terraform-oci`로 나눴다
- 운영 도메인·DNS를 바꾸지 않는다
- 검수 큐와 오류 제보는 서버 파일에 저장한다(`REVIEW_STORE=file`, `REPORT_STORE=file`). Langfuse 기록은 끈다
- 일일 파이프라인 컨테이너는 실행해도 바로 끝난다. Supabase 벡터·Aura를 고치고 메일을 보내는 작업이라 두 곳에서 돌면 안 된다
- **남는 공유:** 로그인 사용자의 프로필·저장 공고·대화·동의 기록은 운영과 같은 Supabase 표에 쓰인다. 완전히 나누려면 Supabase 프로젝트를 따로 만들어야 한다

## 2. 무료 한도(2026-12-23 확인)

- A1: 매월 1,500 OCPU시간·9,000GB시간, 합쳐서 2 OCPU·12GB. 한국어 소개 페이지의 24GB는 예전 값이다([공식 문서](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm))
- 볼륨 합계 200GB. 무료 자원은 **홈 리전**에서만 만들 수 있고, 가입 뒤 홈 리전은 바꿀 수 없다
- 춘천 리전에는 A1이 없다. **이 배포의 홈 리전은 오사카(`ap-osaka-1`)다**(가입 화면에 서울이 없어 고름, 2026-12-23). DB(Supabase)는 서울이라 호출마다 지연이 조금 붙는다
- `Out of host capacity`는 자리가 없다는 뜻이다. 가용 도메인을 바꾸거나 시간을 두고 다시 한다
- 7일 동안 CPU·네트워크·메모리가 모두 20% 미만이면 회수될 수 있다
- `infra/terraform-oci/variables.tf`가 한도를 넘는 값을 막는다

## 3. 사람이 할 일

1. 오라클 클라우드 가입(카드·전화 인증)과 홈 리전 선택
2. 로그인 승인: 아래 명령이 여는 브라우저에서 로그인한다. 토큰은 1시간짜리다
   ```bash
   uv tool install oci-cli
   oci session authenticate --region ap-osaka-1 --profile-name jiwongak
   ```
3. Vercel 팀 접근 승인(Claude가 만들 때만)
4. `.env`에 `VLLM_API_KEY`를 넣는다. Pod의 같은 이름 환경 변수와 같은 값이다
5. 로그인을 쓰려면 Supabase → Authentication → URL Configuration → Redirect URLs에 새 Vercel 주소를 **추가**한다. 기존 주소와 Site URL은 바꾸지 않는다

## 4. 서버 만들기

저장소 루트의 Git Bash에서 실행한다.

```bash
ssh-keygen -t ed25519 -f ~/.ssh/jiwongak_oci -N "" -C jiwongak-oci
cd infra/terraform-oci
cat > terraform.tfvars <<EOF
region           = "ap-osaka-1"
compartment_ocid = "<테넌시 OCID>"
ssh_cidr         = "<이 PC의 공인 IP>/32"
EOF
terraform init
terraform plan -out tfplan    # 6 to add, 0 to change, 0 to destroy인지 본다
terraform apply tfplan
terraform output
```

`Out of host capacity`가 나오면 네트워크는 만들어진 채로 서버만 빠진다. 자리가 날 때까지 기다렸다가 만드는 스크립트를 돌린다.

```bash
bash deploy/oracle/wait_capacity.sh 20    # 최대 20시간. 이 PC가 켜져 있어야 한다
```

로그인 토큰은 약 8시간이면 끝난다. 더 오래 기다리려면 API 키를 만들어 `~/.oci/config`에 `[jiwongak-key]` 프로필로 등록한다(스크립트가 자동으로 쓴다). 이 키는 계정과 같은 권한이고 만료가 없으니 **서버가 만들어지면 콘솔과 PC에서 지운다**.

`terraform.tfvars`와 상태 파일은 git에 올라가지 않는다. 서버 안 방화벽(iptables)과 Docker는 `cloud-init.yaml`이 맡는다.

## 5. 웹 프로젝트 만들기

Vercel에서 새 프로젝트를 만든다. 기존 `jiwongak` 프로젝트는 열지 않는다.

| 항목 | 값 |
|---|---|
| 이름 | `jiwongak-oracle` |
| 저장소 | 포크 저장소의 `main` |
| Root Directory | `web` |
| 환경 변수 | `API_BASE_URL=https://<api_domain>`. `DEV_ADMIN`은 넣지 않는다 |

## 6. API 배포

```bash
# 임베딩 모델(약 1.1GB, 처음 한 번). HF 토큰은 이 PC에서만 쓰고 서버에 보내지 않는다
hf download blanden77/jiwongak-embeddinggemma-2-ft-nat --local-dir data/models/jiwongak-embeddinggemma-2-ft-nat

python deploy/oracle/make_env.py --api-domain <api_domain> \
  --web-origin https://<새 프로젝트>.vercel.app \
  --vllm-base-url https://<pod-id>-8000.proxy.runpod.net/v1

bash deploy/oracle/push.sh <서버 IP> --with-data    # 처음
bash deploy/oracle/push.sh <서버 IP>                # 코드·설정만 바꿨을 때
```

- `make_env.py`는 API에 필요한 값만 고른다. 수집 키, HF·GitHub 토큰, DB 비밀번호는 서버에 보내지 않는다
- `push.sh`는 커밋된 코드만 보낸다. 이미지는 서버에서 ARM으로 만들므로 레지스트리가 필요 없다
- 준비 확인에 실패하면 앞 이미지로 되돌린다

### 데이터 버전

저장소에 있는 판정 데이터는 2026-11-29 것이고, Supabase 벡터는 운영의 최신 데이터에 맞춰져 있다. 저장소 데이터로 띄우면 공고가 오래됐고, 벡터가 맞지 않는 청크는 단어 검색(BM25)만 된다. 운영 서버의 최신 묶음을 받았다면 이렇게 쓴다.

```bash
ORACLE_DATA_TGZ=<받은 묶음.tar.gz> bash deploy/oracle/push.sh <서버 IP> --with-data
```

파이프라인을 돌리지 않으므로 데이터는 자동으로 새로워지지 않는다. 바꿀 때마다 위 명령을 다시 돌린다.

## 7. 확인

| 확인 | 방법 | 정상 |
|---|---|---|
| 준비 상태 | `https://<api_domain>/health/ready` | `status: ready` |
| 데이터 | `/api/meta` | 올린 스냅숏 번호 |
| 벡터·그래프 | `/health/index` | `dense: true`, `source: supabase`, `graph_boost.index: neo4j` |
| LLM | `/health/llm` | `vllm_primary`·`vllm_notice`가 `true`, 차단기 `closed` |
| 실제 답변 | 새 웹에서 공고 질문 한 번 | 근거가 붙은 답. `/health/llm`만으로는 실제 호출을 확인하지 못한다 |
| 기존 운영 | `https://api.jiwongak.site/health/ready` | 배포 전과 같음 |

## 8. 켜고 끄기

- 서버를 멈춰도 부트 볼륨은 남고, 다시 켜면 컨테이너가 자동으로 뜬다
- 무료 한도 안이라 비용 때문에 끌 필요는 없다. RunPod Pod는 켜 둔 시간만큼 요금이 나온다
- Pod를 끄면 답변은 OpenAI로 넘어간다. Pod를 새로 만들면 주소가 바뀌므로 `make_env.py`부터 다시 한다

## 9. 되돌리기

- 오라클 쪽만 지운다: `infra/terraform-oci`에서 `terraform destroy`, Vercel에서 `jiwongak-oracle` 삭제
- 기존 AWS·Vercel·DNS는 바꾸지 않았으므로 되돌릴 것이 없다
- 운영을 정말 옮길 때는 순서가 따로 필요하다: EC2 크론 중지 → 오라클에서 파이프라인·메일 켜기(SES 인증 별도) → DNS 변경 → EC2 중지. 이 문서의 범위가 아니다

## 10. 진행 기록

| 날짜 | 내용 |
|---|---|
| 2026-12-23 | 이 PC와 Pod 안에서 확인: vLLM 두 모델 추론 정상, Supabase 벡터 40,405개·Aura 읽기 정상 |
| 2026-12-23 | 네트워크(VCN·서브넷·보안 목록) 생성. 서버는 오사카 A1 자리 부족으로 거절(2 OCPU·1 OCPU 모두, 장애 도메인 3곳 모두). 빈자리 대기 시작 |
| 2026-12-24 | 자동 생성 시도를 약 20시간 이어 갔지만 모두 자리 부족. 중단 |
