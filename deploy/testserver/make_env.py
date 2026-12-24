"""저장소 .env에서 테스트 서버에 필요한 값만 골라 .env.testserver을 만든다. 값은 화면에 찍지 않는다.

    python deploy/testserver/make_env.py --api-domain 1-2-3-4.sslip.io --web-origin https://<새 프로젝트>.vercel.app \
        --vllm-base-url https://<pod-id>-8000.proxy.runpod.net/v1

개인 계정용(OpenAI와 본인 Supabase만 쓴다. RunPod·Neo4j·임베딩 모델 없음, docs/guides/GUIDE_개인AWS_서버유지_v0.1.md):

    python deploy/testserver/make_env.py --personal --api-domain 1-2-3-4.sslip.io --web-origin https://<새 프로젝트>.vercel.app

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
MODEL = "blanden77/jiwongak-embeddinggemma-2-ft-nat"


def read_env(path: Path) -> dict[str, str]:
    out = {}
    for line in path.read_text(encoding="utf-8-sig").splitlines():
        if "=" in line and not line.lstrip().startswith("#"):
            k, v = line.split("=", 1)
            out[k.strip()] = v.strip().strip("\"'")
    return out


def build(src: dict[str, str], api_domain: str, web_origin: str, vllm_base_url: str = "", personal: bool = False) -> dict[str, str]:
    out = {k: src.get(k, "") for k in (PERSONAL if personal else COPY)}
    out["OPENAI_API_KEY"] = src.get("OPENAI_API_KEY") or src.get("OPEN_API", "")
    missing = [k for k, v in out.items() if not v and k != "NEO4J_DATABASE"]
    if missing:
        raise SystemExit("값이 없습니다: " + ", ".join(missing))
    out |= {"API_DOMAIN": api_domain, "APP_CORS_ORIGINS": json.dumps([web_origin])} | PROVISIONAL
    if personal:
        return out  # 검색은 BM25, 답변은 OpenAI 기본 모델(config/models.yaml)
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
    how = ap.add_mutually_exclusive_group(required=True)
    how.add_argument("--vllm-base-url", default="")
    how.add_argument("--personal", action="store_true", help="OpenAI와 본인 Supabase만 쓰는 개인 계정용")
    ap.add_argument("--src", type=Path, default=ROOT / ".env")
    ap.add_argument("--out", type=Path, default=ROOT / ".env.testserver")
    a = ap.parse_args()
    src = read_env(a.src)
    if os.environ.get("VLLM_API_KEY"):
        src["VLLM_API_KEY"] = os.environ["VLLM_API_KEY"]
    env = build(src, a.api_domain, a.web_origin, a.vllm_base_url, a.personal)
    a.out.write_text("".join(f"{k}={v}\n" for k, v in env.items()), encoding="utf-8", newline="\n")
    print(f"{a.out.name}: {len(env)}개 이름을 썼다(값은 표시하지 않음)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
