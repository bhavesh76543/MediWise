import json
import os
import urllib.error
import urllib.request
from pathlib import Path

from dotenv import load_dotenv

env_path = Path(__file__).resolve().parents[2] / ".env"
load_dotenv(env_path)


class QwenService:
    def __init__(self, model_name: str | None = None):
        self.model_name = model_name or os.getenv("OLLAMA_MODEL", "qwen2.5:7b")
        self.ollama_base_url = os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434")
        self.prompts_dir = Path(__file__).resolve().parent / "prompts"

    def load_medicine_scan_prompt(self) -> str:
        return self._load_prompt("medicine_scan_prompt.txt")

    def load_invoice_scan_prompt(self) -> str:
        return self._load_prompt("invoice_scan_prompt.txt")

    def build_medicine_scan_prompt(self, user_input: str) -> str:
        return self._build_prompt(
            system_prompt=self.load_medicine_scan_prompt(),
            user_input=user_input,
        )

    def build_invoice_scan_prompt(self, user_input: str) -> str:
        return self._build_prompt(
            system_prompt=self.load_invoice_scan_prompt(),
            user_input=user_input,
        )

    def send_prompt(self, prompt: str) -> str:
        request_body = json.dumps(
            {
                "model": self.model_name,
                "prompt": prompt,
                "stream": False,
                "format": "json",
            }
        ).encode("utf-8")
        request = urllib.request.Request(
            f"{self.ollama_base_url.rstrip('/')}/api/generate",
            data=request_body,
            headers={"Content-Type": "application/json"},
            method="POST",
        )

        try:
            with urllib.request.urlopen(request, timeout=300) as response:
                response_body = json.loads(response.read().decode("utf-8"))
        except urllib.error.URLError as exc:
            raise RuntimeError("Could not connect to Ollama server") from exc

        return response_body.get("response", "")

    def _load_prompt(self, file_name: str) -> str:
        return (self.prompts_dir / file_name).read_text(encoding="utf-8")

    def _build_prompt(self, system_prompt: str, user_input: str) -> str:
        cleaned_input = user_input.strip()
        if "{raw_text}" in system_prompt:
            return system_prompt.replace("{raw_text}", cleaned_input)
        return f"{system_prompt}\n\nInput:\n{cleaned_input}"
