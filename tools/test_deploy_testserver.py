"""테스트 서버 배포 환경 파일: 필요한 값만 담기고, 빠진 값이 있으면 멈추는지 본다."""
import json
import unittest

from deploy.testserver.make_env import COPY, build

SRC = {k: f"v-{k}" for k in COPY} | {"OPEN_API": "v-openai", "HF_TOKEN": "x", "SUPA_PWD": "x", "BIZINFO_API_KEY": "x"}
ARGS = ("1-2-3-4.sslip.io", "https://web.example", "https://pod.example/v1")


class MakeEnv(unittest.TestCase):
    def test_only_needed_values(self):
        out = build(SRC, *ARGS)
        self.assertFalse({"HF_TOKEN", "SUPA_PWD", "BIZINFO_API_KEY"} & out.keys())
        self.assertEqual(out["OPENAI_API_KEY"], "v-openai")
        self.assertEqual(json.loads(out["APP_CORS_ORIGINS"]), ["https://web.example"])

    def test_missing_value_stops_without_leaking(self):
        with self.assertRaises(SystemExit) as e:
            build({k: v for k, v in SRC.items() if k != "VLLM_API_KEY"}, *ARGS)
        self.assertIn("VLLM_API_KEY", str(e.exception))
        self.assertNotIn("v-", str(e.exception))

    def test_personal_needs_only_openai_and_supabase(self):
        src = {k: SRC[k] for k in ("SUPABASE_URL", "SUPABASE_KEY", "SUPABASE_SECRET_KEY", "ADMIN_EMAILS", "OPEN_API")}
        out = build(src, *ARGS[:2], personal=True)
        self.assertFalse([k for k in out if k.startswith(("VLLM", "NEO4J", "EMBED", "COMPOSE", "VECTOR"))])
        self.assertTrue(all(out.values()))
        self.assertNotIn("BIZINFO_API_KEY", out)

    def test_personal_options(self):
        src = SRC | {"k_startup": "v-ks", "NEO4J_DATABASE": ""}
        out = build(src, *ARGS[:2], personal=True)
        self.assertEqual((out["BIZINFO_API_KEY"], out["KSTARTUP_API_KEY"]), ("x", "v-ks"))
        # .env에 팀 값이 있어도 켜지 않으면 보내지 않는다
        self.assertFalse([k for k in out if k.startswith(("VLLM", "NEO4J"))])
        out = build(src, *ARGS, personal=True, aura=True)
        self.assertEqual((out["NEO4J_URI"], out["VLLM_BASE_URL"], out["VLLM_MODEL"]), ("v-NEO4J_URI", ARGS[2], "Qwen/Qwen3.5-9B"))
        with self.assertRaises(SystemExit):
            build({**src, "NEO4J_PASSWORD": ""}, *ARGS[:2], personal=True, aura=True)

    def test_personal_openai_embedding(self):
        out = build(SRC, *ARGS, personal=True, openai_embedding=True)
        # EMBED_API_KEY가 없으면 VLLM_API_KEY가 OpenAI로 나간다
        self.assertEqual((out["EMBED_API_KEY"], out["EMBED_MODEL"], out["EMBED_DIM"]), ("v-openai", "text-embedding-3-small", "512"))
        self.assertNotIn("VECTOR_STORE", out)
        self.assertFalse([k for k in build(SRC, *ARGS) if "DENSE" in k])  # 팀 구성의 기준값은 그대로

    def test_team_config_is_not_personal(self):
        self.assertNotIn("JIWONGAK_PERSONAL", build(SRC | {"KSTARTUP_API_KEY": "x"}, *ARGS))


if __name__ == "__main__":
    unittest.main()
