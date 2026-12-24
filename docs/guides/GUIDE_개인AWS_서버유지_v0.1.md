# 내 AWS 계정으로 지원각 서버 유지하기 v0.1

2026-12-24 작성. 프로젝트가 끝난 뒤 각자 개인 계정으로 지원각을 계속 띄우려는 팀원을 위한 안내서다. **서버를 몰라도 된다.** 명령은 Claude Code나 Codex가 실행하고, 사람은 가입·결제·비밀번호처럼 본인만 할 수 있는 일을 한다.

- 1~7장은 사람이 읽는다. 회색 상자의 글을 그대로 복사해 AI에게 붙여 넣으면 된다
- 8장은 AI가 읽고 따를 절차다

## 1. 먼저 알아 둘 것

**팀이 쓰던 서버는 이렇게 생겼다.** 여섯 조각이 서로 연결돼 있다.

| 조각 | 하는 일 | 비유 | 개인용에서는 |
|---|---|---|---|
| 웹(Vercel) | 사용자가 보는 화면 | 매장 | 내 Vercel(무료 요금제) |
| 서버(AWS) | 공고 검색, 자격 판정 | 주방 | 내 AWS, 더 작고 싼 서버 |
| 로그인·저장(Supabase) | 계정, 프로필, 대화 저장 | 회원 장부 | 내 Supabase(무료 요금제) |
| 그래프 DB(Neo4j Aura) | 공고·조건·법령의 연결 관계 | 연결 지도 | 내 Aura(무료 요금제) |
| AI 답변 | 문장으로 설명 | 상담 직원 | OpenAI(쓴 만큼 요금). 원하면 내 RunPod의 vLLM을 더한다([선택](#선택-runpod-vllm으로-답하기)) |
| 검색 모델 | 뜻이 비슷한 공고 찾기 | 전문 사서 | **뺀다**(팀 비공개 모델이고 메모리를 많이 쓴다). 원하면 OpenAI 임베딩을 켠다([선택](#선택-뜻으로-찾는-검색-켜기)) |

**AWS로 다시 배포한 방식은 이렇다.** 서버 설계도(테라폼)를 파일로 적어 두고, 명령 한 번으로 서버·고정 주소·자동 끄기 예약을 만든다. 그다음 스크립트가 코드와 공고 데이터를 서버로 보내 실행하고, 웹이 그 서버를 바라보게 주소를 바꾼다. 설계도가 파일이라 다른 계정에서도 같은 서버를 만들 수 있다.

**공고는 하루 한 번 저절로 새로워진다.** 서버가 켜져 있는 날, 켜고 나서 10분 안팎에 새 공고를 받기 시작한다. 받은 공고가 이상하면 앞 공고를 그대로 쓴다. 서버를 꺼 둔 날에는 갱신하지 않고, 다음에 켰을 때 최신으로 맞춘다. 실제로 신청할 때는 공고 원문에서 마감일을 한 번 더 확인한다.

**팀 서버보다 못한 점**

- 검색이 단어 중심이라, 뜻은 비슷하지만 단어가 다른 공고를 놓칠 수 있다. [선택 사항](#선택-뜻으로-찾는-검색-켜기)을 켜면 나아지지만 팀 모델보다는 부정확하다. 팀이 파인튜닝한 답변 모델 대신 OpenAI나 공개 모델이 답한다
- 새 공고의 신청서 양식 파일은 모으지 않는다. K-Startup 공고는 첨부 파일 내용도 들어오지 않는다(사이트가 자동 수집을 막는다)
- 팀 서버의 회원·대화 기록은 옮기지 않는다. 다른 사람의 개인정보다

## 2. 돈이 얼마나 드나

서울 리전, 작은 서버(t3.small), 2026-12-24 가격 기준. 전송량과 OpenAI 요금은 뺐다.

| 쓰는 방식 | 서버 | 고정 주소 + 디스크 | 한 달 |
|---|---|---|---|
| 필요한 날만(10일 × 9시간) | $2.3 | $6.4 | **약 $9** |
| 매일 9~18시 | $7.0 | $6.4 | 약 $13 |
| 24시간 켜 두기 | $19.0 | $6.4 | 약 $25 |

- **서버를 꺼도 한 달 약 $6.4는 나온다.** 완전히 0원으로 만들려면 지워야 한다(7장)
- AWS에 처음 가입하면 크레딧 $100을 받고, 몇 가지 과제를 하면 $100을 더 받을 수 있다
- 가입할 때 고르는 **무료 플랜은 6개월이 지나거나 크레딧을 다 쓰면 계정이 닫힌다.** 90일 안에 유료 플랜으로 올리지 않으면 자료가 지워진다. 계속 쓸 생각이면 끝나기 전에 유료 플랜으로 바꾼다([AWS 설명](https://docs.aws.amazon.com/awsaccountbilling/latest/aboutv2/free-tier-plans.html))
- Neo4j Aura와 공고 API 두 개는 무료다
- RunPod는 선택 사항이고 **AWS보다 비싸다.** 아래 [선택](#선택-runpod-vllm으로-답하기)에서 요금을 먼저 본다
- OpenAI는 질문할 때마다 요금이 나온다. 한도를 꼭 걸어 둔다(3장)

## 3. 준비: 사람이 직접 할 일

**비밀번호, 카드 번호, API 키는 AI 채팅창에 붙여 넣지 않는다.** 키는 만들기 2단계에서 AI가 만들어 주는 `.env` 파일에 직접 적는다.

| 할 일 | 어디서 | 챙길 것 |
|---|---|---|
| GitHub 가입 | [github.com](https://github.com) | 계정 |
| AWS 가입, 카드 등록, 2단계 인증(MFA) 켜기 | [aws.amazon.com](https://aws.amazon.com) | 계정 |
| OpenAI API 결제 등록, **월 사용 한도 설정**, API 키 만들기 | [platform.openai.com](https://platform.openai.com) | API 키 |
| Supabase 가입, 새 프로젝트 만들기(지역 Seoul) | [supabase.com](https://supabase.com) | 프로젝트 URL, publishable 키, secret 키 |
| Neo4j Aura 가입, 무료 인스턴스(AuraDB Free) 만들기 | [console.neo4j.io](https://console.neo4j.io) | 만들 때 한 번만 받을 수 있는 접속 정보 파일 |
| 기업마당 API 키 신청 | [지원사업정보 API](https://www.bizinfo.go.kr/apiDetail.do?id=bizinfoApi) → 사용신청 | 인증키 |
| K-Startup API 활용신청 | [공공데이터포털](https://www.data.go.kr/data/15125364/openapi.do) → 활용신청(자동 승인) | 일반 인증키 **(Decoding)** |
| Vercel 가입(GitHub 계정으로) | [vercel.com](https://vercel.com) | 계정 |
| 최신 공고 데이터 파일 받기 | 팀장 | `jiwongak-data-날짜.tar.gz` |

- 데이터 파일이 없어도 되지만, 그러면 저장소에 든 2026-11-29 공고로 시작한다. 그 뒤에 나온 공고의 첨부 내용은 하루 100건씩 나누어 채운다
- **Aura 접속 정보 파일은 다시 받을 수 없다.** 잃어버리면 인스턴스를 새로 만든다. 팀이 쓰던 Aura 정보는 넣지 않는다
- 기업마당 신청서의 시스템 정보는 아직 서버가 없으니 시스템명 `지원각 개인용`, 주소 `https://localhost`, IP는 내 인터넷 주소를 적는다([기업마당 안내](https://www.bizinfo.go.kr/biz/bizc/selectBIZC300View.do?faqId=FAQS_000000000000021))
- 공고 API 키가 하나라도 없으면 자동 갱신만 빠지고 나머지는 그대로 쓸 수 있다. 나중에 넣어도 된다
- 받은 데이터 파일은 이름을 바꾸지 않고 프로젝트 폴더의 `dist` 폴더에 넣는다(없으면 만든다). **팀 안에서만** 나눈다. 공고 담당자 연락처와 검수 기록이 들어 있다. GitHub에 올리지 않는다
- Supabase 키는 프로젝트의 Settings → API Keys에 있다. secret 키는 모든 자료를 볼 수 있는 열쇠라 누구에게도 보여 주지 않는다

## 4. 만들기: 다섯 번 붙여 넣기

PC에 빈 폴더를 하나 만들고 그 폴더에서 Claude Code나 Codex를 연다. 한 단계가 성공한 뒤 다음으로 간다.

### 1단계. 코드 받고 프로그램 설치

```text
https://github.com/rndigkwk/mle-01-final-team2-deploytest 를 내 GitHub 계정으로 포크하고 이 폴더에 내려받아 줘.
그다음 docs/guides/GUIDE_개인AWS_서버유지_v0.1.md 를 처음부터 끝까지 읽어. 앞으로 이 문서의 8장을 따라 진행할 거야.
나는 비전공자라 쉬운 말로 설명해 주고, 내가 직접 해야 하는 일은 어디를 누르는지까지 알려줘.
지금은 8.1만 해줘. 필요한 프로그램이 있는지 확인하고 없는 것만 설치해.
```

**성공하면:** 폴더에 프로젝트 파일이 생기고, 설치된 프로그램 목록을 보여 준다.

### 2단계. 로그인용 장부(Supabase)와 키 준비

```text
8.2를 진행해 줘. .env 파일을 만들어서 메모장으로 열어 주면 키는 내가 직접 적을게.
키 값은 채팅에 쓰라고 하지 말고, 화면에도 출력하지 마.
```

AI가 안내하는 대로 Supabase 화면에서 SQL을 실행하고, **Authentication → Users → Add user**에서 내가 쓸 이메일과 비밀번호로 계정을 하나 만든다.

**성공하면:** Supabase의 Table Editor에 `profiles`, `chat_threads` 같은 표가 보인다.

### 3단계. AWS 서버 만들기

```text
8.3을 진행해 줘. 내 개인 AWS 계정에 만들 거고 서버는 t3.small, 매일 18시에 자동으로 꺼지게 해줘.
만들기 전에 무엇이 몇 개 생기고 한 달에 얼마인지 보여 주고, 내가 "좋아"라고 하면 만들어.
한 달 요금이 10달러를 넘으면 메일이 오는 예산 알림도 같이 만들어 줘.
```

중간에 AWS 로그인 창이 열리면 **본인 계정인지 확인하고** 로그인한다.

**성공하면:** 서버 주소(`1-2-3-4.sslip.io` 모양)를 알려 준다.

### 4단계. 서버에 지원각 올리기

```text
8.4를 진행해 줘. 공고 데이터 파일은 [파일 위치]에 있어.
처음이라 오래 걸리면 중간중간 어디까지 됐는지 알려줘.
```

`[파일 위치]`에는 받은 데이터 파일의 경로를 적는다. 파일이 없으면 "데이터 파일은 없으니 저장소에 있는 걸로 해줘"라고 쓴다.

**성공하면:** `https://서버주소/health/ready`를 열었을 때 `ready`라고 나오고, AI가 `Aura 적재 OK`와 `공고 자동 갱신: 켬`을 확인해 준다.

### 5단계. 웹 화면 연결하고 확인

```text
8.5를 진행해 줘. Vercel에서 내가 누를 것을 순서대로 알려줘.
연결이 끝나면 8.6의 확인을 전부 하고, 결과를 표로 보여줘. 확인하지 못한 것은 못 했다고 말해줘.
```

**성공하면:** 내 Vercel 주소로 들어가 로그인 화면의 **데모 계정(이메일·비밀번호)으로 로그인**을 펼쳐 2단계에서 만든 계정으로 로그인하고, 질문에 답이 나온다.

### 선택. 뜻으로 찾는 검색 켜기

단어가 달라도 뜻이 비슷한 공고를 찾는다. OpenAI의 임베딩(글을 숫자로 바꿔 뜻을 견주는 기능)을 쓴다. 더 가입할 곳은 없고, 작은 서버(t3.small) 그대로 쓴다.

- 요금은 공고 전체를 처음 바꿀 때 $1이 안 되고, 그 뒤에는 새 공고와 질문만큼만 나온다. 3장에서 건 OpenAI 한도 안에서 쓴다
- 공고를 찾을 때도 질문이 OpenAI로 간다. 답변은 이미 OpenAI가 하고 있다
- 매일 갱신할 때 새 공고도 함께 바꾼다. OpenAI가 응답하지 않으면 단어로만 찾는다

> **중요: 임베딩 모델을 바꿀 때는 차원이 반드시 같아야 한다.**
>
> 차원은 글 하나를 바꾼 숫자의 개수다. 질문과 저장된 공고의 차원이 다르면 서로 견줄 수 없어 뜻으로 찾는 검색이 꺼진다.
>
> | 모델 | 도는 곳 | 차원 | t3.small |
> |---|---|---|---|
> | 팀 모델(EmbeddingGemma 2 파인튜닝) | 서버 안(로컬) | **768** | 메모리가 모자란다 |
> | OpenAI `text-embedding-3-small` | 외부 | **512**(이 안내서의 설정) | 된다 |
>
> - 로컬 모델로 만든 공고 벡터(768)를 외부 모델의 질문(512)으로 찾을 수 없다
> - **차원만 같다고 되는 것도 아니다.** 외부 모델을 768로 맞춰도 모델이 다르면 숫자의 뜻이 달라 견줄 수 없고, 서버도 검색을 끈다. 모델을 바꾸면 **공고 전체를 새 모델로 다시 바꿔야 한다**
> - `--openai-embedding`을 쓰면 공고와 질문을 모두 OpenAI 512로 바꾸므로 따로 맞출 것이 없다

```text
8.4를 다시 진행해 줘. 이번에는 OpenAI 임베딩도 켜 줘(--openai-embedding).
지금 쓰는 다른 선택 사항은 그대로 두고, 끝나면 검색이 켜졌는지 확인해줘.
```

**성공하면:** AI가 `벡터 색인 OK`와 `dense: true`를 확인해 준다.

### 선택. RunPod vLLM으로 답하기

**하지 않아도 된다.** 위 다섯 단계만으로 OpenAI가 답한다. 팀 서버처럼 직접 띄운 AI 모델이 답하게 하고 싶은 사람만 한다. RunPod는 그래픽카드 달린 컴퓨터를 시간당 빌리는 곳이고, 빌린 컴퓨터 하나를 Pod라고 부른다.

| 쓰는 방식(RTX A5000, 시간당 $0.27) | 한 달 |
|---|---|
| 필요한 날만(10일 × 9시간) | 약 $24 + 디스크 |
| 매일 9~18시 | 약 $73 + 디스크 |
| **끄는 것을 잊고 24시간** | **약 $194** + 디스크 |

- **18시 자동 끄기는 AWS 서버만 끈다. Pod는 직접 꺼야 한다.** 다 쓰면 RunPod 화면에서 Stop을 누른다
- 디스크 40GB는 Pod를 꺼 둔 동안에도 한 달 약 $8가 나온다. 오래 안 쓰면 Pod를 지운다(Terminate)
- 충전은 $10부터이고 돌려받을 수 없다([RunPod 설명](https://docs.runpod.io/accounts-billing/billing)). 요금은 2026-12-24 기준이니 만들기 전에 화면에서 다시 본다
- 쓰는 모델은 누구나 받을 수 있는 `Qwen/Qwen3.5-9B`다. 팀이 파인튜닝한 모델은 비공개라 들어 있지 않다
- Pod가 꺼져 있으면 OpenAI가 대신 답하므로 지원각은 멈추지 않는다

[runpod.io](https://www.runpod.io)에 가입하고 충전한 뒤 붙여 넣는다.

```text
8.8을 진행해 줘. 내 RunPod 계정에 Pod를 만들 거야. 화면에서 무엇을 누르고 적을지 순서대로 알려줘.
시간당 요금과 끄는 방법을 먼저 알려 주고, 키는 내가 .env에 직접 적을게.
```

**성공하면:** AI가 답변 모델이 `vllm`으로 바뀐 것을 확인해 준다.

## 5. 평소에 쓰기

| 하고 싶은 일 | AI에게 할 말 |
|---|---|
| 서버 켜기 | `AWS에 로그인하고 지원각 서버 켜줘. 준비되면 알려줘` |
| 지금 끄기 | `지원각 서버 꺼줘` |
| 켜져 있는지 보기 | `지원각 서버 상태 알려줘` |
| 매일 9시에 자동으로 켜기 | `평일 9시에 자동으로 켜지고 18시에 꺼지게 바꿔줘` |
| 계속 켜 두기 | `자동 끄기를 멈추고 24시간 켜 둬. 한 달 요금이 얼마로 바뀌는지 먼저 알려줘` |
| 이번 달 요금 보기 | `이번 달 AWS 요금이 얼마나 나왔는지 항목별로 보여줘` |
| 공고가 오늘 것인지 보기 | `지원각 공고가 마지막으로 갱신된 게 언제인지 알려줘` |
| 공고 지금 갱신하기 | `지원각 공고 지금 갱신해줘` |
| RunPod 끄고 OpenAI만 쓰기 | `RunPod 연결을 빼고 OpenAI만 쓰게 바꿔줘` |
| 새 데이터 넣기 | `이 데이터 파일로 서버 공고를 바꿔줘: [파일 위치]` |

켜고 나서 쓸 수 있을 때까지 1~2분 걸린다. 매일 18시에는 저절로 꺼진다.

**한 달에 한 번은 이것만 본다**

- AWS 요금과 남은 크레딧, 무료 플랜이 끝나는 날
- Supabase가 멈췄는지. 무료 프로젝트는 **일주일쯤 쓰지 않으면 멈춘다.** 대시보드에서 다시 시작(Resume)을 누르면 살아나고, 멈춘 지 1년 안에 눌러야 한다([Supabase 설명](https://supabase.com/docs/guides/platform/free-project-pausing))

- Aura가 멈췄는지. 무료 인스턴스는 **3일 동안 새로 쓴 내용이 없으면 멈추고, 멈춘 지 30일이 지나면 지워진다**([Neo4j 설명](https://support.neo4j.com/s/article/16094506528787-Support-resources-and-FAQ-for-Aura-Free-Tier)). 서버를 켜서 공고가 갱신되는 날에는 새로 쓰므로 멈추지 않는다. 멈췄으면 Aura 화면에서 Resume을 누르고 `지원각 공고 지금 갱신해줘`라고 한다. 지워졌어도 새 인스턴스에 다시 채울 수 있다
- RunPod를 쓴다면 켜진 Pod가 없는지, 남은 충전금이 얼마인지

**폴더를 지우지 않는다.** `infra/terraform-aws-test/terraform.tfstate`가 내 서버의 등기부다. 잃어버리면 AI가 서버를 찾지 못해 AWS 화면에서 하나씩 지워야 한다. 이 파일과 `.env`는 GitHub에 올라가지 않으므로 PC를 바꿀 때 직접 옮긴다.

## 6. 안 될 때

먼저 이렇게 물어본다.

```text
지원각이 안 돼. [보이는 화면이나 오류 문구]
GUIDE_개인AWS_서버유지 문서의 6장과 8.6을 보고 원인을 찾아줘. 고치기 전에 무엇을 바꿀지 먼저 알려줘.
```

| 증상 | 흔한 원인 | 해결 |
|---|---|---|
| 웹은 뜨는데 "서버에 연결하지 못했다" | 서버가 꺼져 있다(18시 자동 끄기) | 서버를 켠다 |
| 로그인이 안 된다 | Supabase가 멈췄다 | 대시보드에서 다시 시작 |
| 로그인 링크 메일이 안 온다 | 새 Supabase는 메일을 제한해서 보낸다 | 이메일·비밀번호로 로그인 |
| 답변이 정해진 문구만 나온다 | OpenAI 한도를 다 썼거나 키가 틀렸다 | OpenAI 결제·한도 확인 |
| "그래프 DB에 닿지 않아…" 안내가 뜬다 | Aura가 멈췄거나, Aura 없이 만들었다 | Aura 화면에서 Resume. Aura 없이 만들었다면 정상이다 |
| 공고가 며칠 전 것에 멈춰 있다 | 서버를 켠 시간이 짧았거나 API 키가 틀렸다 | `지원각 공고 갱신 기록을 보고 왜 멈췄는지 알려줘` |
| RunPod를 켰는데 OpenAI가 답한다 | Pod가 아직 준비 중이거나 주소가 바뀌었다 | `RunPod 연결을 확인해줘` |
| AI가 서버에 접속하지 못한다 | 집·카페 등 인터넷 주소가 바뀌었다 | `내 IP가 바뀌었어. ssh_cidr를 고쳐줘` |
| AWS 명령이 전부 실패한다 | 로그인이 풀렸다 | `AWS 다시 로그인할게` |

## 7. 그만 쓰고 지우기

```text
지원각 서버를 완전히 지우고 싶어. 8.7대로 지워질 목록을 먼저 보여 주고, 내가 확인하면 지워줘.
```

AWS를 지운 뒤 Vercel 프로젝트, Supabase 프로젝트, Aura 인스턴스, RunPod Pod, OpenAI API 키는 각 사이트에서 직접 지운다. 다음 달 AWS 청구서가 0원인지 한 번 더 확인한다.

### 꼭 지킬 것 다섯 가지

1. 키와 비밀번호를 채팅, GitHub, 메신저에 올리지 않는다. 올렸다면 바로 그 키를 지우고 새로 만든다
2. AI가 "만들까요, 지울까요"를 물으면 **개수와 요금을 읽고** 대답한다
3. AWS 로그인 창에서 본인 계정인지 본다. 학원이나 회사 계정에 만들지 않는다
4. 쓰지 않을 때는 꺼 두고, 완전히 그만 쓸 때는 지운다
5. 팀 서버의 회원 정보나 키, 팀 Aura 접속 정보를 가져와 쓰지 않는다

---

## 8. AI가 따를 절차

이 장은 Claude Code·Codex용이다. 저장소 루트에서 Git Bash로 실행한다.

**규칙**

- 사용자는 비전공자다. 명령보다 무엇을 하는지, 무엇이 바뀌는지를 먼저 쉬운 말로 말한다
- `.env`의 값을 출력하거나 채팅으로 받지 않는다. 이름이 있는지만 확인한다. `.env*`, `*.tfstate`, `terraform.tfvars`, 데이터 파일을 커밋하지 않는다
- 가입, 결제, 로그인, 비밀번호 입력, 키 발급은 사용자가 한다
- `terraform apply`와 `destroy`는 계획의 개수와 월 요금을 보여 주고 승인을 받은 뒤 실행한다
- 처음 AWS 명령을 쓰기 전에 `aws sts get-caller-identity`로 계정 번호를 보여 주고 본인 계정인지 확인받는다
- **쓰는 폴더는 `infra/terraform-aws-test`와 `deploy/testserver`다.** `infra/terraform`, `deploy/aws/deploy.sh`, `deploy/aws/pipeline.sh`는 팀 운영용이라 실행하지 않는다
- 결과를 확인하지 못했으면 됐다고 말하지 않는다

### 8.1 프로그램

필요한 것: Git(Git Bash 포함), GitHub CLI(`gh`), Python 3.12, AWS CLI 최신 버전(`aws login`을 지원해야 한다), Terraform 1.6 이상. 있는지 확인하고 없는 것만 설치한다. 윈도우는 `winget install`을 쓴다(`Git.Git`, `GitHub.cli`, `Python.Python.3.12`, `Amazon.AWSCLI`, `Hashicorp.Terraform`). 설치 뒤 새 터미널에서 버전을 확인한다. 포크는 `gh auth login` 뒤 `gh repo fork --clone`.

### 8.2 Supabase와 `.env`

1. 루트에 `.env`를 만들고 아래 이름만 적어 사용자에게 열어 준다. 이미 있으면 덮어쓰지 않는다

   ```text
   SUPABASE_URL=
   SUPABASE_KEY=
   SUPABASE_SECRET_KEY=
   ADMIN_EMAILS=
   OPENAI_API_KEY=
   NEO4J_URI=
   NEO4J_USERNAME=
   NEO4J_PASSWORD=
   NEO4J_DATABASE=
   BIZINFO_API_KEY=
   KSTARTUP_API_KEY=
   ```

   `NEO4J_*`는 Aura에서 받은 파일의 값을 그대로 옮기게 한다. 사용자 이름과 데이터베이스 이름이 `neo4j`라고 가정하지 않는다. `KSTARTUP_API_KEY`는 Decoding 키다(도구가 주소용으로 한 번 바꾸므로 Encoding 키를 넣으면 거절된다)

   `SUPABASE_KEY`는 publishable 키(`sb_publishable_…`)다. secret 키와 바꿔 넣으면 비밀 키가 웹에 드러나므로 앞부분 모양만 코드로 검사한다. `ADMIN_EMAILS`는 사용자가 로그인에 쓸 이메일이다
2. `supabase/migrations/`의 SQL을 **파일 이름 순서대로** 새 프로젝트에서 실행한다. Supabase 커넥터가 있으면 그것으로, 없으면 사용자가 SQL Editor에 붙여 넣게 한다. 팀 프로젝트가 아니라 사용자의 새 프로젝트인지 먼저 확인한다
3. Authentication → Users → Add user로 로그인 계정을 만들게 한다(Auto Confirm User 선택)

### 8.3 AWS 서버

```bash
aws login                      # 브라우저에서 사용자가 로그인
aws sts get-caller-identity    # 계정 확인
aws configure set region ap-northeast-2

[ -f ~/.ssh/jiwongak_test ] || ssh-keygen -t ed25519 -f ~/.ssh/jiwongak_test -N "" -C jiwongak-test
cd infra/terraform-aws-test
cat > terraform.tfvars <<EOF
ssh_cidr      = "$(curl -s https://checkip.amazonaws.com)/32"
instance_type = "t3.small"
EOF
terraform init
terraform plan -out tfplan     # 처음이면 14 to add, 0 to change, 0 to destroy
terraform apply tfplan         # 승인받은 뒤
terraform output
```

- 숫자가 14/0/0이 아니면 멈추고 이유를 찾는다
- 테라폼이 `aws login` 자격 증명을 읽지 못하면 `aws configure export-credentials --format env`의 값을 그 셸에만 넣는다. 값은 출력하지 않는다
- 이름은 모두 `jiwongak-test`로 만들어진다. 팀 테스트 서버와 이름이 같아도 계정이 달라 겹치지 않는다
- 서버를 켜고 끄는 권한만 가진 IAM 역할 하나가 생긴다. 사용자에게 알린다
- 예산 알림은 `aws budgets create-budget`으로 월 $10, 실제 80%와 예상 100%에 사용자 이메일로 보낸다
- 자동 켜기는 `auto_start = true`, 평일만이면 `start_cron = "cron(0 9 ? * MON-FRI *)"`, 계속 켜 두기는 `auto_stop = false`

### 8.4 배포

```bash
# 웹 주소는 8.5에서 정해진다. 먼저 쓸 프로젝트 이름을 정해 넣고, 달라지면 다시 만든다
python deploy/testserver/make_env.py --personal --aura --api-domain <api_domain> --web-origin https://<프로젝트>.vercel.app

TEST_DATA_TGZ=<데이터 파일> bash deploy/testserver/push.sh <public_ip> --with-data   # 처음, 데이터를 바꿀 때
bash deploy/testserver/push.sh <public_ip>                                            # 설정·코드만 바꿀 때
```

- `--personal`은 OpenAI와 Supabase가 기본이다. Aura는 `--aura`, OpenAI 임베딩은 `--openai-embedding`, RunPod는 `--vllm-base-url`을 줄 때만 쓴다. 주지 않으면 `.env`에 값이 있어도 서버로 보내지 않는다
- **`--aura`를 쓰기 전에 사용자의 새 Aura인지 확인한다.** 처음 연결한 DB에 노드가 하나라도 있으면 도구가 쓰지 않고 멈춘다. 이 검사를 피하려고 DB를 비우거나 기록 파일을 만들지 않는다
- 배포할 때 서버가 그래프를 만들어 Aura에 올린다. `== Aura 적재 OK`를 확인한다. 실패해도 그래프 없이 서비스는 뜬다. 원인은 서버의 `data/pipeline/graph.log`에 있다
- `--openai-embedding`을 주면 배포할 때 벡터 색인을 만든다. `== 벡터 색인 OK`를 확인한다. 색인은 서버의 `data/index/`에 있고, 다음부터는 바뀐 청크만 OpenAI에 보낸다. 실패하면 단어 검색만으로 뜬다. 기록은 `data/pipeline/index.log`에 있고, 다시 만들려면 `push.sh`를 다시 실행한다. 근거 기준값도 이 모델에 맞춰 바뀌므로 `.env`에서 모델 이름만 고치지 않는다
- **임베딩 모델과 차원은 색인과 질문이 똑같아야 한다.** `EMBED_MODEL`과 `EMBED_DIM`이 색인의 `meta.json`과 다르면 `/health/index`가 `dense: false`가 되고 단어 검색만 남는다. 팀 로컬 모델은 768, `--openai-embedding`은 512다. 다른 외부 모델로 바꾸려면 `EMBED_*`를 그 모델에 맞추고, 색인을 전부 다시 만들고, 기준값 `NOTICE_QA_DENSE_MIN`과 `SEARCH_DENSE_MIN`도 다시 잰다. 차원만 맞춰 옛 색인을 이어 쓰지 않는다
- `BIZINFO_API_KEY`와 `KSTARTUP_API_KEY`가 둘 다 있으면 서버 크론에 `deploy/testserver/refresh.sh`가 들어간다. 10분마다 보고, 그날 성공하지 못했으면 돈다(실패는 하루 3번까지)
- 지금 갱신: 서버의 `~/jiwongak`에서 `bash deploy/testserver/refresh.sh`. 기록: `bash deploy/testserver/refresh.sh --status`, 자세한 내용은 `data/pipeline/refresh.log`와 `data/pipeline/runs/`
- 갱신은 사용자의 Aura에만 쓰고 Supabase에는 쓰지 않는다
- 데이터 파일이 없으면 `TEST_DATA_TGZ`를 빼고 실행한다. 저장소에 커밋된 스냅숏을 보낸다
- `== OK:`가 나와야 성공이다. 실패하면 스크립트가 로그를 보여 준다
- `push.sh`는 커밋하지 않은 코드 변경이 있으면 멈춘다

### 8.5 웹

Vercel → Add New → Project에서 포크한 저장소를 고른다. Root Directory `web`, 환경 변수 `API_BASE_URL` = `https://<api_domain>`. 만들어진 주소가 8.4에서 넣은 것과 다르면 `make_env.py`와 `push.sh`를 다시 실행한다.

Supabase → Authentication → URL Configuration의 Site URL을 `https://<프로젝트>.vercel.app`으로, Redirect URLs에 `https://<프로젝트>.vercel.app/**`를 넣는다.

### 8.6 확인

| 확인 | 방법 | 개인용 정상 값 |
|---|---|---|
| 준비 상태 | `https://<api_domain>/health/ready` | `status: ready` |
| 데이터 날짜 | `/api/meta` | 넣은 스냅숏 번호 |
| 답변 모델 | `/health/llm` | `openai_default: true`. RunPod를 연결했으면 `vllm_primary`, `vllm_notice`도 `true` |
| 검색 | `/health/index` | `dense: false`가 **정상**이다(임베딩을 쓰지 않는다). OpenAI 임베딩을 켰으면 `dense: true`, `model: text-embedding-3-small`이고 `indexed`가 `chunks` 이상이다. Aura를 쓰면 `graph_boost.index`가 `neo4j` |
| 공고 갱신 | `refresh.sh --status` | 켠 날짜와 `ok` |
| 로그인·답변 | 사용자가 웹에서 로그인해 질문 | 근거가 붙은 답 |
| 자동 끄기 | `aws scheduler get-schedule --name jiwongak-test-stop` | `ENABLED`, `Asia/Seoul` |

켜고 끄기는 `bash deploy/testserver/power.sh on|off|status`. 서버 안 부팅 기록은 `journalctl -u jiwongak-boot`.

### 8.7 지우기

`infra/terraform-aws-test`에서 `terraform plan -destroy`로 목록을 보여 주고 승인받은 뒤 `terraform destroy`. 이어서 태그 `Project=jiwongak-test`인 EC2·고정 IP·디스크가 남지 않았는지 확인하고, 예산 알림도 지운다.

### 8.8 RunPod vLLM(선택)

사용자가 원할 때만 한다. 먼저 시간당 요금과 끄는 방법을 말한다. 결제와 Pod 만들기는 사용자가 한다.

1. 사용자가 `.env`에 `VLLM_API_KEY=`를 직접 채운다. 길고 무작위인 값이면 된다(예: `openssl rand -hex 24`를 사용자의 터미널에서 실행)
2. RunPod → Pods → Deploy에서 RTX A5000(24GB) On-Demand를 고르고 아래처럼 적게 한다

   | 칸 | 값 |
   |---|---|
   | Container image | `vllm/vllm-openai:v0.34.0` |
   | Container start command | `--model Qwen/Qwen3.5-9B --dtype bfloat16 --language-model-only --max-model-len 4096 --max-num-seqs 8 --gpu-memory-utilization 0.90 --host 0.0.0.0 --port 8000` |
   | Expose HTTP ports | `8000` |
   | Container disk / Volume disk | 20GB / 40GB |
   | Volume mount path | `/root/.cache/huggingface`(꺼도 모델 파일이 남는다) |
   | 환경 변수 | `VLLM_API_KEY` = `.env`에 적은 값 |

3. 준비되면(처음에는 모델을 받느라 오래 걸린다) 주소는 `https://<pod-id>-8000.proxy.runpod.net/v1`이다. **누구나 접속할 수 있는 주소라 키 검사가 꼭 필요하다.** 키 없이 `/v1/models`를 불러 401이 나오는지 확인하고, 200이면 Pod를 끄게 한다
4. 배포를 다시 한다

   ```bash
   python deploy/testserver/make_env.py --personal --aura --vllm-base-url https://<pod-id>-8000.proxy.runpod.net/v1 \
     --api-domain <api_domain> --web-origin https://<프로젝트>.vercel.app
   bash deploy/testserver/push.sh <public_ip>
   ```

- `--openai-embedding`을 쓰고 있었으면 위 명령에도 넣는다. 빠뜨리면 꺼진다
- 연결을 뺄 때는 `--vllm-base-url` 없이 다시 만들고 `push.sh`를 실행한다
- Pod를 껐다 켜면 주소는 그대로지만 그래픽카드가 남아 있지 않을 수 있다. 새로 만들면 주소가 바뀌므로 4번을 다시 한다
- 다른 모델은 `--vllm-model <이름>`으로 넣는다. 공고 질의는 `Qwen/Qwen3.5-9B`라는 이름을 부르므로, 그 이름이 없으면 OpenAI 등 다음 모델로 넘어간다

## 9. 확인한 것과 하지 못한 것(2026-12-24)

| 항목 | 결과 |
|---|---|
| t3.small에서 `--personal` 구성으로 빌드·배포 | 성공. 빌드 시작부터 준비까지 2분 10초(기본 이미지는 이미 받아 둔 상태라 처음에는 더 걸린다) |
| 메모리 | 서버 2GB 중 약 1GB 사용 |
| 저장소에 커밋된 공고(2026-11-29)로 실제 질문 | 지원사업 찾기 7.6초, 공고 질의 4.8초. 둘 다 OpenAI(`openai_default`)가 근거를 붙여 답함 |
| 검색 품질 | "서울 창업 2년차" 질문에 세종시 공고가 섞여 나왔다. 팀 구성보다 부정확할 수 있다 |
| 다시 켜질 때 도는 스크립트(`boot.sh`) | 성공 |
| 18시 자동 끄기 예약 | 같은 테라폼 구성으로 시험해 제시각에 동작 |
| 공고 자동 갱신 | 예약이 스스로 시작해 공고를 바꿨다. 새 공고 첨부 50건을 읽을 때 교체까지 약 8분, 새 첨부가 없으면 약 2분. 있던 공고의 첨부 내용도 이어졌다(첨부가 있는 공고 1,015건 → 1,019건) |
| 갱신 도중 서버가 꺼졌을 때 | t3.small을 껐다 켜니 다음 예약이 앞 교체를 확인하고 갱신을 마저 했다 |
| 갱신할 때 메모리(t3.small) | 새 첨부 50건을 읽을 때 최고 1.7GB에 스왑 1.1GB를 썼고 메모리 부족으로 죽은 것은 없다. 교체할 때 API가 다시 뜨는 약 20초만 응답이 끊겼다 |
| Aura 적재 | 빈 Neo4j 5.26에 노드 약 3만 개·관계 약 5만 8천 개를 1분 안팎에 올렸다. 내용이 든 DB는 거부했다. 꺼져 있으면 그래프만 빼고 공고는 갱신됐다. 시험은 서버 안에 띄운 Neo4j로 했다 |
| RunPod vLLM | `Qwen/Qwen3.5-9B` 이름으로 연결해 답했다(지원사업 찾기 12.9초, 공고 질의 3.0초). 주소가 응답하지 않으면 OpenAI로 넘어갔다(7.3초, 3.1초). 시험은 팀 Pod로 했다 |
| OpenAI 임베딩(t3.small, Aura 없이) | 청크 15,265개를 1분 만에 색인했다. 지원사업 찾기 7.1초, 공고 질의 4.5초. 갱신은 새 첨부 50건을 읽고 10분 걸렸고, 최고 메모리 1.7GB에 스왑 0.9GB였다. 메모리 부족으로 죽은 것은 없다. 색인 파일을 일부러 망가뜨리니 다음 실행이 2분 만에 새로 만들었다 |
| Aura와 OpenAI 임베딩을 함께(t3.small) | 배포할 때 그래프 적재와 색인까지 2분쯤 걸렸다. 지원사업 찾기 8~10초, 공고 질의 4~5초. 갱신은 새 첨부 68건을 읽고 14분 걸렸고, 최고 메모리 1.7GB에 스왑 1.0GB였다. 메모리를 가장 많이 쓴 때는 첨부를 읽을 때이고, 메모리 부족으로 죽은 것은 없다. 갱신 중 응답 확인 183번 가운데 1번이 11초 걸렸다. Aura 자리에는 서버 밖 PC에 띄운 빈 Neo4j 5.26을 썼다 |
| OpenAI 임베딩의 검색 품질 | 평가 질문 40개에서 nDCG@10이 단어 검색 0.669, 임베딩을 더하면 0.729(차이 95% 구간 0.001~0.120, 24개 나아지고 16개 나빠짐). 정답은 LLM이 매겼고, 그 뒤 새로 나온 공고는 뺐다. 정상 질문 40개 중 1개는 "근거 없음"으로 거절됐다 |
| **실제 Aura Free 인스턴스, 8.8대로 새 Pod 만들기** | **하지 못함.** 이미지, 공개 모델, 키 설정 이름이 있는 것까지만 확인했다 |
| **새로 발급한 공고 API 키로 수집** | **하지 못함.** 팀 키로 시험했다 |
| **새 AWS 계정에서 처음부터 만들기** | **하지 못함.** 팀 계정에서만 확인했다 |
| **새 Supabase 프로젝트에 표 만들고 로그인하기** | **하지 못함.** SQL은 CI의 빈 PostgreSQL에서만 통과했고, 위 시험은 팀 Supabase로 했다 |
| **Codex로 따라 하기, 예산 알림 만들기** | **하지 못함** |

먼저 한 사람이 끝까지 해 보고, 막힌 곳을 이 문서에 고친 뒤 나머지 사람이 시작하는 것을 권한다.
