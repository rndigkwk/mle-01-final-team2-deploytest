"""개인 계정용 갱신: 첨부 이어받기, 새 첨부 고르기, 본인 Aura만 쓰기."""
import json
import os
import sys
import tempfile
import unittest
from argparse import Namespace
from pathlib import Path
from types import SimpleNamespace
from unittest import mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from tools import preprocess_notices as P
from tools.pipeline import daily as D
from tools.pipeline import personal_graph as G

HOST = {"NEO4J_URI": "neo4j+s://mine.databases.neo4j.io"}


def jsonl(p: Path, rows) -> None:
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in rows), encoding="utf-8")


class PersonalTests(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.tmp = Path(t.name)

    def test_carry_only_missing_attachment_chunks(self):
        jsonl(self.tmp / "chunks.jsonl", [{"notice_id": n, "origin": o, "is_open": True, "text": n + o}
                                          for n in ("A", "B", "GONE") for o in ("API", "ATTACHMENT", "ATTACHMENT_OCR")])
        jsonl(self.tmp / "notices.jsonl", [{"notice_id": "A", "attachments": {"text_extracted": 2}}])
        notices = [{"notice_id": "A", "is_open": False, "attachments": {"text_extracted": 0}}, {"notice_id": "B", "is_open": True}]
        out, rep = P.carry_attachments(self.tmp, notices, [{"notice_id": "A", "origin": "API"}, {"notice_id": "B", "origin": "ATTACHMENT"}])
        self.assertEqual([(c["notice_id"], c["origin"], c["is_open"]) for c in out], [("A", "ATTACHMENT", False), ("A", "ATTACHMENT_OCR", False)])
        self.assertEqual((rep["notices"], notices[0]["attachments"]["text_extracted"]), (1, 2))
        self.assertEqual(P.carry_attachments(None, notices, [])[0], [])

    def test_new_attachment_ids(self):
        att, prev = self.tmp / "a.jsonl", self.tmp / "c.jsonl"
        jsonl(att, [{"notice_id": f"N{i}", "role": "PRINT_BODY"} for i in range(1, 6)] + [{"notice_id": "N9", "role": "ATTACHMENT"}])
        jsonl(prev, [{"notice_id": "N1", "origin": "ATTACHMENT"}, {"notice_id": "N2", "origin": "API"}])
        man = {"results": [{"notice_id": "N3", "status": "OK"}, {"notice_id": "N4", "status": "ERROR"}]}
        self.assertEqual(D.new_attachment_ids(att, prev, man), ["N5", "N4", "N2"])
        self.assertEqual(D.new_attachment_ids(att, prev, man, 1), ["N5"])

    def test_daily_writes_only_through_guard(self):
        calls = []
        run = SimpleNamespace(out=self.tmp / "20261224_100000", step=lambda *a, **k: None,
                              sh=lambda n, args, **k: calls.append(" ".join(args)) or SimpleNamespace(stdout=""))
        with mock.patch.dict(os.environ, HOST):
            D.load(run, Namespace(no_load=True, no_embed=True, personal=True))
        self.assertEqual(calls[-1], "-m tools.pipeline.personal_graph --no-build")
        self.assertFalse([c for c in calls if "supabase" in c or "ingest" in c or "sync_graph" in c])

    def graph(self, count):
        calls = []
        with mock.patch.object(D, "DATA", self.tmp), mock.patch.dict(os.environ, HOST):
            rc = G.main(run=lambda a, **k: calls.append(a[1]) or SimpleNamespace(returncode=0), count=count)
        return rc, calls

    def test_no_write_without_index_definitions(self):
        self.assertTrue(G.SCHEMA.is_file())
        with mock.patch.object(G, "SCHEMA", self.tmp / "none"):
            self.assertEqual(self.graph(lambda: 0), (6, []))

    def test_first_load_needs_empty_db(self):
        self.assertEqual(self.graph(lambda: 7), (4, []))
        self.assertEqual(self.graph(mock.Mock(side_effect=OSError("secret")))[0], 5)
        self.assertFalse((self.tmp / "pipeline" / "personal_aura.json").exists())
        self.assertEqual(self.graph(lambda: 0), (0, ["tools/graphrag/build.py", "tools/sync_graph_neo4j.py"]))
        self.assertEqual(self.graph(mock.Mock(side_effect=AssertionError))[0], 0)  # 두 번째부터는 세지 않는다


if __name__ == "__main__":
    unittest.main()
