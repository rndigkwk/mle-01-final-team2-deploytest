"""저장소 .env에서 테스트 서버에 필요한 값만 골라 .env.testserver을 만든다. 값은 화면에 찍지 않는다.

    python deploy/testserver/make_env.py --api-domain 1-2-3-4.sslip.io --web-origin https://<새 프로젝트>.vercel.app \
        --vllm-base-url https://<pod-id>-8000.proxy.runpod.net/v1

개인 계정용(본인 OpenAI·Supabase가 기본, docs/guides/GUIDE_개인AWS_서버유지_v0.1.md):

    python deploy/testserver/make_env.py --personal --aura --api-domain 1-2-3-4.sslip.io --web-origin https://<새 프로젝트>.vercel.app

    --aura                     본인 Neo4j Aura도 쓴다(.env의 NEO4J_*). 팀 Aura를 넣으면 안 된다
    --openai-embedding         뜻으로 찾는 검색도 켠다(선택, OpenAI 임베딩). 벡터는 서버 파일에 둔다
    --vllm-base-url <주소>     본인 RunPod vLLM도 쓴다(선택). 꺼져 있으면 OpenAI가 답한다
    공고 자동 갱신은 .env에 BIZINFO_API_KEY와 KSTARTUP_API_KEY가 둘 다 있으면 켜진다

VLLM_API_KEY는 .env나 환경변수에서 읽는다(명령줄 인자로 받지 않는다: 기록에 남는다).
"""
from __future__ import annotations

import argparse
import json
import os
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
# 서버에 보내는 비밀 값. 여기 없는 것(수집 API 키, HF·GitHub 토큰, Grafana, DB 비밀번호 등)은 보내지 않는다
COPY = ["SUPABASE_URL", "SUPABASE_KEY", "SUPABASE_SECRET_KEY", "NEO4J_URI", "NEO4J_USERNAME", "NEO4J_PASSWORD",
        "NEO4J_DATABASE", "ADMIN_EMAILS", "VLLM_API_KEY"]
PERSONAL = ["SUPABASE_URL", "SUPABASE_KEY", "SUPABASE_SECRET_KEY", "ADMIN_EMAILS"]
PROVISIONAL = {"PROVISIONAL_PASS_UNREVIEWED": "1", "PROVISIONAL_PASS_MIN_SATISFIED": "1", "PROVISIONAL_PASS_MODE": "label"}
AURA = ["NEO4J_URI", "NEO4J_USERNAME", "NEO4J_PASSWORD", "NEO4J_DATABASE"]
PUBLIC_VLLM = "Qwen/Qwen3.5-9B"  # 누구나 받을 수 있는 기본 모델(팀 파인튜닝 어댑터는 비공개)
MODEL = "blanden77/jiwongak-embeddinggemma-2-ft-nat"
# 팀이 2026-12-11까지 운영한 구성. 기준값 둘은 그때 이 모델로 잰 값이다(notice_qa.py 0.56, no_match.py 0.65)
OPENAI_EMBED = {"EMBED_BASE_URL": "https://api.openai.com/v1", "EMBED_MODEL": "text-embedding-3-small", "EMBED_DIM": "512",
                "NOTICE_QA_DENSE_MIN": "0.56", "SEARCH_DENSE_MIN": "0.65", "DENSE_INDEX_BATCH": "100", "DENSE_INDEX_RETRIES": "6"}


def read_env(path: Path) -> dict[str, str]:
    out = {}
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        if "=" in line and not line.lstrip().startswith("#"):
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip().strip("\"'")
    return out


def build(src: dict[str, str], api_domain: str, web_origin: str, vllm_base_url: str = "", personal: bool = False,
          aura: bool = False, vllm_model: str = "", openai_embedding: bool = False) -> dict[str, str]:
    names = COPY
    if personal:
        names = PERSONAL + (AURA if aura else []) + (["VLLM_API_KEY"] if vllm_base_url else [])
    out = {k: src.get(k, "") for k in names}
    out["OPENAI_API_KEY"] = src.get("OPENAI_API_KEY") or src.get("OPEN_API", "")
    missing = [k for k, v in out.items() if not v and k != "NEO4J_DATABASE"]
    if missing:
        raise SystemExit("값이 없습니다: " + ", ".join(missing))
    out |= {"API_DOMAIN": api_domain, "APP_CORS_ORIGINS": json.dumps([web_origin])} | PROVISIONAL
    if personal:
        # 검색은 기본 BM25, 답변은 OpenAI 기본 모델(config/models.yaml). 표시가 있어야 refresh.sh가 돈다
        out["JIWONGAK_PERSONAL"] = "1"
        if aura:
            out["RAG_GRAPH_BOOST"] = "4"
        if openai_embedding:
            out |= OPENAI_EMBED | {"EMBED_API_KEY": out["OPENAI_API_KEY"]}
        if vllm_base_url:
            out |= {"VLLM_BASE_URL": vllm_base_url, "VLLM_MODEL": vllm_model or PUBLIC_VLLM, "VLLM_TIMEOUT_S": "90", "NOTICE_QA_CRAG": "single"}
        keys = {"BIZINFO_API_KEY": src.get("BIZINFO_API_KEY", ""), "KSTARTUP_API_KEY": src.get("KSTARTUP_API_KEY") or src.get("k_startup", "")}
        return out | keys if all(keys.values()) else out
    out |= {
        "COMPOSE_PROFILES": "embed",
        # 운영과 같은 모델 구성(파인튜닝 9B + 공고 질의는 기본 9B)
        "VLLM_BASE_URL": vllm_base_url,
        "VLLM_MODEL": "qwen35-v3-r16",
        "VLLM_TIMEOUT_S": "90",
        "NOTICE_QA_CRAG": "single",
        # 임베딩은 같은 서버의 embed 컨테이너, 벡터는 Supabase에서 읽기만 한다
        "EMBED_BASE_URL": "http://embed:8080/v1",
        "EMBED_MODEL": MODEL,
        "EMBED_DIM": "768",
        "VECTOR_STORE": "supabase",
        "RAG_GRAPH_BOOST": "4",
    }
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--api-domain", required=True)
    ap.add_argument("--web-origin", required=True)
    ap.add_argument("--vllm-base-url", default="", help="팀 구성은 필수, 개인용은 선택")
    ap.add_argument("--vllm-model", default="", help=f"개인용 vLLM의 모델 이름(기본 {PUBLIC_VLLM})")
    ap.add_argument("--personal", action="store_true", help="본인 계정들만 쓰는 개인용")
    ap.add_argument("--aura", action="store_true", help="개인용에서 본인 Neo4j Aura도 쓴다")
    ap.add_argument("--openai-embedding", action="store_true", help="개인용에서 OpenAI 임베딩으로 벡터 검색도 쓴다")
    ap.add_argument("--src", type=Path, default=ROOT / ".env")
    ap.add_argument("--out", type=Path, default=ROOT / ".env.testserver")
    a = ap.parse_args()
    if not a.personal and not a.vllm_base_url:
        ap.error("--personal이나 --vllm-base-url이 필요합니다")
    if not a.personal and (a.aura or a.vllm_model or a.openai_embedding):
        ap.error("--aura, --vllm-model, --openai-embedding은 --personal과 함께 씁니다")
    if a.vllm_base_url and not (a.vllm_base_url.startswith("https://") and a.vllm_base_url.endswith("/v1")):
        ap.error("--vllm-base-url은 https://…/v1 모양이어야 합니다")
    src = read_env(a.src)
    if os.environ.get("VLLM_API_KEY"):
        src["VLLM_API_KEY"] = os.environ["VLLM_API_KEY"]
    env = build(src, a.api_domain, a.web_origin, a.vllm_base_url, a.personal, a.aura, a.vllm_model, a.openai_embedding)
    a.out.write_text("".join(f"{k}={v}\n" for k, v in env.items()), encoding="utf-8", newline="\n")
    print(f"{a.out.name}: {len(env)}개 이름을 썼다(값은 표시하지 않음)")
    if a.personal:
        def on(k: str) -> str:
            return "켬" if env.get(k) else "끔"
        print(f"공고 자동 갱신 {on('BIZINFO_API_KEY')}, Aura {on('NEO4J_URI')}, OpenAI 임베딩 {on('EMBED_MODEL')}, RunPod vLLM {on('VLLM_BASE_URL')}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
