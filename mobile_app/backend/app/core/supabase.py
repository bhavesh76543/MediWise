import os
from pathlib import Path

from dotenv import load_dotenv
from supabase import Client, create_client

env_path = Path(__file__).resolve().parents[2] / ".env"
load_dotenv(env_path)


def get_supabase() -> Client:
    supabase_url = _required_env("SUPABASE_URL")
    service_key = _required_env("SUPABASE_SERVICE_ROLE_KEY")
    return create_client(_normalize_supabase_url(supabase_url), service_key)


def _normalize_supabase_url(url: str) -> str:
    normalized_url = url.strip().rstrip("/")
    rest_suffix = "/rest/v1"
    if normalized_url.endswith(rest_suffix):
        normalized_url = normalized_url[: -len(rest_suffix)]
    return normalized_url


def _required_env(name: str) -> str:
    value = os.getenv(name)
    if not value:
        raise RuntimeError(f"{name} is missing in mobile_app/backend/.env")
    return value
