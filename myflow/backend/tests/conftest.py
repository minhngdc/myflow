import os
import re
import sys
import uuid
from pathlib import Path
import pytest

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))

@pytest.fixture
def api(monkeypatch):
    import psycopg
    from psycopg import sql
    from psycopg.conninfo import conninfo_to_dict,make_conninfo
    from psycopg.rows import dict_row
    from fastapi.testclient import TestClient
    from migrate import apply
    url=os.environ.get('TEST_DATABASE_URL')
    if not url:pytest.skip('TEST_DATABASE_URL not set: requires isolated PostgreSQL')
    cfg=conninfo_to_dict(url)
    if cfg.get('host') not in ('127.0.0.1','localhost','::1') or 'myflow_test' not in cfg.get('dbname',''):
        pytest.fail('Refusing non-loopback or non-myflow_test database')
    schema='myflow_test_'+uuid.uuid4().hex
    with psycopg.connect(url,autocommit=True) as conn:
        conn.execute(sql.SQL('CREATE SCHEMA {}').format(sql.Identifier(schema)))
    scoped=make_conninfo(url,options='-c search_path='+schema+' -c timezone=UTC')
    monkeypatch.setenv('DATABASE_URL',scoped)
    monkeypatch.setenv('JWT_SECRET','test-only-key-32-bytes-minimum-never-production')
    monkeypatch.setenv('ALLOW_LEGACY_ACCESS_TOKENS','0')
    try:
        with psycopg.connect(scoped,row_factory=dict_row) as conn:
            conn.execute((ROOT/'tests'/'legacy_core_fixture.sql').read_text())
            # A real legacy row must survive every migration unchanged.
            conn.execute("INSERT INTO users(email,password_hash,full_name) VALUES('legacy@example.com','not-a-real-hash','Legacy')")
            conn.execute("INSERT INTO tasks(user_id,title,due_at) VALUES(1,'Legacy task','2026-10-01 09:30')")
            apply(conn);apply(conn)
        import main
        with TestClient(main.app) as client:yield client,scoped
    finally:
        if not re.fullmatch(r'myflow_test_[0-9a-f]{32}',schema):raise RuntimeError('Unsafe cleanup schema')
        with psycopg.connect(url,autocommit=True) as conn:
            conn.execute(sql.SQL('DROP SCHEMA {} CASCADE').format(sql.Identifier(schema)))
