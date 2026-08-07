"""Admin-only account creation. Registration is not exposed over the API
(see app/routers/auth.py) - this script is the only way to add a login
account, so the user base stays limited to people the admin vouched for.

Run from web/backend/, with the same environment the backend would use
(local .env for local sqlite, or D1_ACCOUNT_ID/D1_API_TOKEN/D1_DATABASE_ID
set for the production Cloudflare D1 database):

    python create_user.py <username> <password>
"""
import sys

from app import config  # noqa: F401 - import loads .env as a side effect
from app.services import planner_repository


def main() -> None:
    if len(sys.argv) != 3:
        print("Usage: python create_user.py <username> <password>")
        raise SystemExit(1)
    username, password = sys.argv[1], sys.argv[2]
    planner_repository.ensure_schema()
    result = planner_repository.create_user(username, password)
    if not result["ok"]:
        print(f"Failed: {result['error']}")
        raise SystemExit(1)
    print(f"Created user '{result['username']}' (id={result['user_id']})")


if __name__ == "__main__":
    main()
