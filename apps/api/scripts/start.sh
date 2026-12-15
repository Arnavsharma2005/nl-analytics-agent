#!/bin/sh
# Container entrypoint: migrate, seed, serve.
#
# If a database can't be reached, skip migrating and seeding and serve anyway: /healthz stays up, /readyz reports
# the database as unavailable, and the site shows an error instead of a host page that never finishes loading
# (a free Render database expiring did exactly that). When the databases are reachable, a failed migration or
# seed still stops the start, so the host keeps the previous version serving.
set -u

if python -c "
import sys
import psycopg
from app.config import get_settings

s = get_settings()
for url in {s.app_db_url, s.database_url}:
    try:
        psycopg.connect(url.replace('postgresql+psycopg://', 'postgresql://'), connect_timeout=10).close()
    except Exception as e:
        print(f'start: database unreachable: {type(e).__name__}', file=sys.stderr)
        sys.exit(1)
"; then
    alembic upgrade head && python -m app.seed --if-empty || exit 1
else
    echo "start: skipping migrations and sample data; serving without a database. Check DATABASE_URL." >&2
fi

exec uvicorn app.main:app --host 0.0.0.0 --port "${PORT:-8000}"
