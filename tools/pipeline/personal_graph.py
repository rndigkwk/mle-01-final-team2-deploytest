#!/usr/bin/env python3
"""개인 계정용 서버: 지금 공고로 그래프를 만들어 본인 Neo4j Aura에 올린다(deploy/testserver/refresh.sh --graph와 daily.py --personal이 부른다).

처음에는 **빈 DB일 때만** 쓴다. 팀 Aura 접속 정보가 잘못 들어와도 덮어쓰지 않게 하기 위해서다.
한 번 올리면 호스트를 data/pipeline/personal_aura.json에 적고, 다음부터는 그 DB에 바뀐 것만 맞춘다.
--no-build: 그래프 파일이 이미 최신이면 다시 만들지 않는다
종료 코드: 0 성공, 4 비어 있지 않은 처음 보는 DB(쓰지 않음), 5 접속 실패, 6 색인 정의 파일 없음, 그 밖은 sync_graph_neo4j.py의 코드
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(REPO))

from tools.pipeline import daily as D

SCHEMA = REPO / "docs" / "submission" / "ontology" / "schema.cypher"


def count_nodes() -> int:
    from neo4j import READ_ACCESS, GraphDatabase

    auth = (os.environ["NEO4J_USERNAME"], os.environ["NEO4J_PASSWORD"])
    with GraphDatabase.driver(os.environ["NEO4J_URI"], auth=auth) as d, \
            d.session(database=os.environ.get("NEO4J_DATABASE") or None, default_access_mode=READ_ACCESS) as s:
        return s.run("MATCH (n) RETURN count(n) AS n").single()["n"]


def main(run=subprocess.run, count=count_nodes, build=True) -> int:
    host = D.aura_host()
    if not host:
        print("Aura를 쓰지 않는 구성이다")
        return 0
    if not SCHEMA.is_file():
        print("!! 색인 정의(docs/submission/ontology/schema.cypher)가 없어 쓰지 않았다")
        return 6
    if D.personal_aura_ready() != host:
        try:
            n = count()
        except Exception as e:  # noqa: BLE001 — 주소·비밀번호가 섞일 수 있는 내용은 찍지 않는다
            print(f"!! Aura에 접속하지 못했다({type(e).__name__}). 멈춰 있는지, 주소와 비밀번호가 맞는지 본다")
            return 5
        if n:
            print(f"!! 처음 연결한 Aura에 이미 노드 {n}개가 있다. 다른 곳에서 쓰는 DB일 수 있어 아무것도 쓰지 않았다")
            return 4
    marker = D.DATA / "pipeline" / "personal_aura.json"
    marker.parent.mkdir(parents=True, exist_ok=True)
    if build:
        r = run([sys.executable, "tools/graphrag/build.py", "export"], cwd=REPO, check=False, stdout=subprocess.DEVNULL)
        if r.returncode:
            print("!! 그래프 파일을 만들지 못했다")
            return r.returncode
    # 쓰다가 끊겨도 다음에 이어서 맞추도록, 빈 DB임을 확인한 뒤 먼저 적는다
    D.write_latest(marker, json.dumps({"host": host}))
    r = run([sys.executable, *D.aura_sync_args(host, f"{datetime.now(D.KST):%Y%m%d_%H%M%S}", D.DATA / "pipeline" / "personal_aura_plan.json", D.PERSONAL_MAX_DELETE)],
            cwd=REPO, check=False)
    return r.returncode


if __name__ == "__main__":
    raise SystemExit(main(build="--no-build" not in sys.argv[1:]))
