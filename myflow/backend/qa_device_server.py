"""Local device QA ONLY. Never import this module in production main.py."""
import os
import re
import secrets
import uuid
from pathlib import Path
import psycopg
from psycopg import sql
from psycopg.conninfo import conninfo_to_dict,make_conninfo
from psycopg.rows import dict_row


def main():
    url=os.environ.get('TEST_DATABASE_URL','')
    cfg=conninfo_to_dict(url)
    if cfg.get('host') not in ('localhost','127.0.0.1','::1') or 'myflow_test' not in cfg.get('dbname',''):
        raise SystemExit('QA refuses any non-loopback/non-test database')
    schema='myflow_test_device_'+uuid.uuid4().hex
    with psycopg.connect(url,autocommit=True) as conn:conn.execute(sql.SQL('CREATE SCHEMA {}').format(sql.Identifier(schema)))
    scoped=make_conninfo(url,options='-c search_path='+schema+' -c timezone=UTC')
    os.environ['DATABASE_URL']=scoped
    os.environ['JWT_SECRET']=secrets.token_urlsafe(48)
    os.environ['ALLOW_LEGACY_ACCESS_TOKENS']='0'
    try:
        from migrate import apply
        with psycopg.connect(scoped,row_factory=dict_row) as conn:
            conn.execute((Path(__file__).parent/'tests'/'legacy_core_fixture.sql').read_text())
            apply(conn)
        import main as api
        from fastapi import HTTPException
        from fastapi.testclient import TestClient
        from pydantic import BaseModel
        password=secrets.token_urlsafe(24)
        accounts={}
        stages={}
        trace=[]
        @api.app.middleware('http')
        async def qa_trace(request, call_next):
            from datetime import datetime, timezone
            path=request.url.path
            try:
                response=await call_next(request)
                status=response.status_code
            except Exception:
                status=500
                raise
            finally:
                if not path.startswith('/__qa/'):
                    trace.append(dict(at=datetime.now(timezone.utc).isoformat(),method=request.method,path=path,status=status))
                    del trace[:-500]
            return response
        @api.app.get('/__qa/trace',include_in_schema=False)
        def get_trace():return trace
        with TestClient(api.app) as client:
            for role in ['A','B']:
                email=f'device-{role.lower()}-{uuid.uuid4().hex[:8]}@example.com'
                r=client.post('/auth/register',json=dict(email=email,password=password,full_name='Device '+role))
                if r.status_code!=201:raise RuntimeError('QA account setup failed')
                session=client.post('/auth/login',json=dict(email=email,password=password)).json()
                accounts[role]=dict(email=email,password=password,user_id=session['user']['id'])
                if role=='A':
                    r=client.post('/groups',headers={'Authorization':'Bearer '+session['access_token']},json={'name':'QA real phone + emulator'})
                    if r.status_code!=201:raise RuntimeError('QA group setup failed')
                    group=r.json()
        @api.app.get('/__qa/bootstrap/{role}',include_in_schema=False)
        def bootstrap(role:str):
            if role not in accounts:raise HTTPException(404)
            return dict(**accounts[role],group=group,other_user_id=accounts['B' if role=='A' else 'A']['user_id'])
        @api.app.get('/__qa/stages',include_in_schema=False)
        def get_stages():return stages
        class Stage(BaseModel):
            value:str='done'
        @api.app.post('/__qa/stages/{name}',include_in_schema=False)
        def stage(name:str,body:Stage):
            if not re.fullmatch('[A-Za-z_]{1,40}',name):raise HTTPException(422)
            stages[name]=body.value
            print('QA_STAGE '+name,flush=True)
            return {'ok':True}
        import uvicorn
        print('QA_READY loopback:18080; isolated schema; credentials suppressed',flush=True)
        server=uvicorn.Server(uvicorn.Config(api.app,host='127.0.0.1',port=18080,log_level='warning',access_log=False))
        @api.app.post('/__qa/shutdown',include_in_schema=False)
        def shutdown():
            server.should_exit=True
            return {'stopping':True}
        server.run()
    finally:
        if not re.fullmatch(r'myflow_test_device_[0-9a-f]{32}',schema):raise RuntimeError('Unsafe cleanup schema')
        with psycopg.connect(url,autocommit=True) as conn:conn.execute(sql.SQL('DROP SCHEMA {} CASCADE').format(sql.Identifier(schema)))
        print('QA schema cleaned; production untouched',flush=True)

if __name__=='__main__':main()
