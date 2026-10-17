import os
from pathlib import Path

from dotenv import load_dotenv

env_path = Path(__file__).resolve().parents[2] / ".env"
load_dotenv(env_path)


def get_current_user_id() -> str:
    demo_user_id = os.getenv("DEMO_USER_ID")
    if not demo_user_id:
        raise RuntimeError("DEMO_USER_ID is missing in mobile_app/backend/.env")
    return demo_user_id
