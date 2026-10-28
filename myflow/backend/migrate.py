"""Explicit local/clone migration runner. Never run at API startup."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import psycopg
from psycopg.rows import dict_row
from psycopg.conninfo import conninfo_to_dict

BASE = Path(__file__).parent

def catalog(cursor):
    cursor.execute("""SELECT table_name, column_name, data_type, is_nullable
        FROM information_schema.columns WHERE table_schema=current_schema()
        ORDER BY table_name,ordinal_position""")
    columns = cursor.fetchall()
    cursor.execute("""SELECT c.relname AS table_name, con.conname, pg_get_constraintdef(con.oid) AS definition
        FROM pg_constraint con JOIN pg_class c ON c.oid=con.conrelid
        JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname=current_schema()
        ORDER BY c.relname,con.conname""")
    constraints = cursor.fetchall()
    cursor.execute("SELECT tablename,indexname,indexdef FROM pg_indexes WHERE schemaname=current_schema() ORDER BY tablename,indexname")
    return dict(columns=columns,constraints=constraints,indexes=cursor.fetchall())

def apply(connection):
    with connection.transaction():
        with connection.cursor() as cur:
            cur.execute("SET LOCAL lock_timeout='5s'")
            cur.execute("SET LOCAL statement_timeout='60s'")
            cur.execute("SELECT pg_advisory_xact_lock(736251501)")
            before=catalog(cur)
            found={(x['table_name'],x['column_name']) for x in before['columns']}
            needed={('users','id'),('tasks','due_at'),('tasks','user_id'),('groups','id'),('group_members','status')}
            if not needed <= found:
                raise RuntimeError('Missing legacy schema; provide a reviewed schema-only clone. No guessed baseline will be installed.')
            cur.execute("""CREATE TABLE IF NOT EXISTS myflow_schema_migrations (
                name text PRIMARY KEY, checksum text NOT NULL, applied_at timestamptz NOT NULL DEFAULT now())""")
            cur.execute("""CREATE TABLE IF NOT EXISTS myflow_schema_baselines (
                id integer PRIMARY KEY CHECK(id=1), catalog jsonb NOT NULL, captured_at timestamptz NOT NULL DEFAULT now())""")
            from psycopg.types.json import Jsonb
            cur.execute("INSERT INTO myflow_schema_baselines(id,catalog) VALUES(1,%s) ON CONFLICT DO NOTHING",(Jsonb(before),))
            for path in sorted((BASE/'migrations').glob('*.sql')):
                script=path.read_text(encoding='utf-8'); checksum=hashlib.sha256(script.encode()).hexdigest()
                cur.execute('SELECT checksum FROM myflow_schema_migrations WHERE name=%s',(path.name,))
                prior=cur.fetchone()
                if prior:
                    if prior['checksum'] != checksum: raise RuntimeError('Applied migration checksum mismatch: '+path.name)
                    continue
                cur.execute(script)
                cur.execute('INSERT INTO myflow_schema_migrations(name,checksum) VALUES(%s,%s)',(path.name,checksum))

def main():
    parser=argparse.ArgumentParser()
    parser.add_argument('--apply',action='store_true')
    args=parser.parse_args()
    url=os.environ.get('MIGRATION_DATABASE_URL')
    if not url: raise SystemExit('Set MIGRATION_DATABASE_URL explicitly; DATABASE_URL is intentionally ignored.')
    cfg=conninfo_to_dict(url)
    if args.apply and (cfg.get('host') not in ('localhost','127.0.0.1','::1') or 'myflow_test' not in cfg.get('dbname','')):
        raise SystemExit('Apply allowed only on a loopback myflow_test database. Review production separately.')
    try:
        with psycopg.connect(url,row_factory=dict_row,connect_timeout=5) as conn:
            if args.apply: apply(conn); print('Migrations applied on isolated test/clone database.')
            else:
                with conn.cursor() as cur:
                    cur.execute('SET TRANSACTION READ ONLY'); c=catalog(cur)
                    print(json.dumps(c,ensure_ascii=False,indent=2))
    except psycopg.Error as exc:
        raise SystemExit('Database check failed ('+type(exc).__name__+'); connection details suppressed.')

if __name__=='__main__': main()
