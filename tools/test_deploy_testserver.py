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


if __name__ == "__main__":
    unittest.main()
