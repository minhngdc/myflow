"""HTTP integration against real PostgreSQL, never SQLite or mocked authorization."""
from concurrent.futures import ThreadPoolExecutor
from datetime import datetime,timedelta,timezone
import json
import psycopg
import pytest
from psycopg.rows import dict_row

def account(c,email):
    body=dict(email=email,password='Test-password-123!',full_name=email.split('@')[0])
    r=c.post('/auth/register',json=body);assert r.status_code==201,r.text
    r=c.post('/auth/login',json={k:body[k] for k in ['email','password']});assert r.status_code==200,r.text
    return r.json()

def h(a):return {'Authorization':'Bearer '+a['access_token']}

def group(c,a):
    r=c.post('/groups',headers=h(a),json={'name':'Test group'});assert r.status_code==201,r.text
    return r.json()

def approve(c,a,b,g):
    r=c.post('/groups/join',headers=h(b),json={'invite_code':g['invite_code']});assert r.status_code==201,r.text
    assert r.json()['status']=='pending'
    r=c.post(f"/groups/{g['id']}/join-requests/{b['user']['id']}/resolve",headers=h(a),json={'approve':True});assert r.status_code==200,r.text

def window():
    start=datetime.now(timezone.utc).replace(hour=0,minute=0,second=0,microsecond=0)+timedelta(days=1)
    return dict(window_start=start.isoformat(),window_end=(start+timedelta(hours=2)).isoformat(),resolution_min=30)

def publish(c,a,g,bitmap='ffff',expected=0):
    body=dict(**window(),expected_version=expected,consent=True,bitmap=bitmap,captured_at=datetime.now(timezone.utc).isoformat())
    return c.put(f"/groups/{g['id']}/availability/me",headers=h(a),json=body)

@pytest.fixture
def people(api):
    c,url=api
    a=account(c,'alice@example.com');b=account(c,'bob@example.com'); outsider=account(c,'outsider@example.com')
    return c,url,a,b,outsider,group(c,a)

def test_migration_preserves_legacy_and_optional_deadline(api):
    c,url=api
    with psycopg.connect(url,row_factory=dict_row) as conn:
        row=conn.execute('SELECT * FROM tasks WHERE id=1').fetchone()
        assert row['title']=='Legacy task' and row['due_at']==datetime(2026,10,1,9,30)
        assert conn.execute('SELECT count(*) AS n FROM myflow_schema_migrations').fetchone()['n']==3
    a=account(c,'task@example.com')
    r=c.post('/tasks',headers=h(a),json={'title':'No deadline'});assert r.status_code==201,r.text
    assert r.json()['due_at'] is None
    tid=r.json()['id']
    assert c.patch(f'/tasks/{tid}',headers=h(a),json={'due_at':'2026-11-01T09:00:00'}).status_code==200
    assert c.patch(f'/tasks/{tid}',headers=h(a),json={'due_at':None}).json()['due_at'] is None


def test_task_ownership_and_hash_not_exposed(people):
    c,_,a,b,_,_=people
    task=c.post('/tasks',headers=h(a),json={'title':'private'}).json()
    assert c.get(f"/tasks/{task['id']}",headers=h(b)).status_code==404
    assert c.patch(f"/tasks/{task['id']}",headers=h(b),json={'title':'stolen'}).status_code==404
    assert c.delete(f"/tasks/{task['id']}",headers=h(b)).status_code==404
    r=c.patch('/users/me',headers=h(a),json={'full_name':'Renamed'})
    assert r.status_code==200 and 'password_hash' not in r.text


def test_refresh_rotation_replay_revokes_access_and_family(api):
    c,_=api;a=account(c,'rotate@example.com')
    r=c.post('/auth/refresh',json={'refresh_token':a['refresh_token']});assert r.status_code==200,r.text
    new=r.json();assert new['refresh_token']!=a['refresh_token']
    assert c.post('/auth/refresh',json={'refresh_token':a['refresh_token']}).status_code==401
    assert c.get('/users/me',headers=h(new)).status_code==401
    assert c.post('/auth/refresh',json={'refresh_token':new['refresh_token']}).status_code==401


def test_logout_and_session_ownership(people):
    c,_,a,b,_,_=people
    sid=c.get('/auth/sessions',headers=h(a)).json()['items'][0]['id']
    assert c.delete('/auth/sessions/'+sid,headers=h(b)).status_code==404
    assert c.post('/auth/logout',headers=h(a)).status_code==200
    assert c.get('/users/me',headers=h(a)).status_code==401
    assert c.post('/auth/refresh',json={'refresh_token':a['refresh_token']}).status_code==401


def test_login_throttle_commits_attempts(api):
    c,_=api
    for _ in range(10):assert c.post('/auth/login',json={'email':'missing@example.com','password':'wrong'}).status_code==401
    r=c.post('/auth/login',json={'email':'missing@example.com','password':'wrong'})
    assert r.status_code==429 and int(r.headers['retry-after'])>0


def test_pending_outsider_and_group_cross_access_denied(people):
    c,_,a,b,o,g=people;gid=g['id']
    c.post('/groups/join',headers=h(b),json={'invite_code':g['invite_code']})
    for person in [b,o]:
        assert c.get(f'/groups/{gid}/members',headers=h(person)).status_code==404
        assert c.post(f'/groups/{gid}/availability/common',headers=h(person),json=window()).status_code==404
        assert publish(c,person,g).status_code==404
    assert c.post(f'/groups/{gid}/join-requests/{b["user"]["id"]}/resolve',headers=h(b),json={'approve':True}).status_code==404
    approve(c,a,b,g)
    assert c.get(f'/groups/{gid}/members',headers=h(b)).status_code==200
    assert c.get(f'/groups/{gid}',headers=h(b)).json().get('invite_code') is None
    assert c.post(f'/groups/{gid}/invites',headers=h(b),json={}).status_code==403
    other=group(c,o)
    assert c.get(f'/groups/{other["id"]}/meetings',headers=h(b)).status_code==404


def test_expired_revoked_and_legacy_invites(people):
    c,url,a,b,_,g=people
    i=c.post(f'/groups/{g["id"]}/invites',headers=h(a),json={}).json()
    assert c.delete(f'/groups/{g["id"]}/invites/{i["id"]}',headers=h(a)).status_code==200
    assert c.post('/groups/join',headers=h(b),json={'invite_code':i['invite_code']}).status_code==404
    with psycopg.connect(url,row_factory=dict_row) as conn:
        conn.execute("UPDATE group_invites SET expires_at=now()-interval '1 minute'")
        legacy=conn.execute('SELECT invite_code FROM groups WHERE id=%s',(g['id'],)).fetchone()['invite_code']
    for code in [legacy,g['invite_code']]:
        assert c.post('/groups/join',headers=h(b),json={'invite_code':code}).status_code==404


def test_no_consent_unknown_and_payload_privacy(people):
    c,_,a,b,_,g=people;approve(c,a,b,g)
    r=c.post(f'/groups/{g["id"]}/availability/common',headers=h(a),json=window()).json()
    assert all(x['unknown_count']==2 and x['free_count']==0 for x in r['slots'])
    assert publish(c,a,g).status_code==200
    bad=dict(**window(),expected_version=0,consent=True,bitmap='ffff',captured_at=datetime.now(timezone.utc).isoformat(),title='secret')
    assert c.put(f'/groups/{g["id"]}/availability/me',headers=h(b),json=bad).status_code==422
    assert publish(c,b,g,'fbff').status_code==200
    common=c.post(f'/groups/{g["id"]}/availability/common',headers=h(a),json=window())
    assert common.status_code==200 and common.json()['slots'][1]['free_count']==1
    assert 'secret' not in common.text and 'bitmap' not in common.text and 'email' not in common.text


def test_cas_revoke_stale_and_membership_removal(people):
    c,url,a,b,_,g=people;approve(c,a,b,g)
    assert publish(c,b,g).status_code==200
    assert publish(c,b,g,expected=0).status_code==409
    r=c.put(f'/groups/{g["id"]}/availability/me',headers=h(b),json={'consent':False,'expected_version':1})
    assert r.status_code==200 and r.json()['version']==2
    assert publish(c,b,g,expected=1).status_code==409
    assert publish(c,b,g,expected=2).status_code==200
    with psycopg.connect(url) as conn:conn.execute("UPDATE availability_shares SET expires_at=now()-interval '1 second'")
    r=c.post(f'/groups/{g["id"]}/availability/common',headers=h(a),json=window()).json()
    assert all(x['unknown_count']==2 for x in r['slots'])
    assert c.delete(f'/groups/{g["id"]}/members/{b["user"]["id"]}',headers=h(a)).status_code==200
    assert c.get(f'/groups/{g["id"]}/availability/me',headers=h(b)).status_code==404
    assert c.post('/groups/join',headers=h(b),json={'invite_code':g['invite_code']}).status_code==403


def test_meeting_rechecks_availability_and_rsvp_self_only(people):
    c,_,a,b,o,g=people;approve(c,a,b,g)
    assert publish(c,a,g).status_code==200;assert publish(c,b,g).status_code==200
    path=f'/groups/{g["id"]}'
    search=c.post(path+'/availability/suggestions',headers=h(a),json={**window(),'duration_min':60})
    assert search.status_code==200 and len(search.json()['suggestions'])==3
    slot=search.json()['suggestions'][0]
    body=dict(**slot,title='Meet',timezone='Asia/Ho_Chi_Minh',availability_revision=search.json()['availability_revision'])
    assert c.post(path+'/meetings',headers=h(b),json=body).status_code==403
    r=c.post(path+'/meetings',headers=h(a),json=body);assert r.status_code==201,r.text
    meeting=r.json();assert meeting['start_at'].endswith('Z') or meeting['start_at'].endswith('+00:00')
    assert c.put(path+f'/meetings/{meeting["id"]}/response',headers=h(b),json={'response':'accepted','user_id':a['user']['id']}).status_code==422
    assert c.put(path+f'/meetings/{meeting["id"]}/response',headers=h(b),json={'response':'accepted'}).status_code==200
    assert c.get(path+'/meetings',headers=h(o)).status_code==404
    assert publish(c,b,g,'bbbb',expected=1).status_code==200
    assert c.post(path+'/meetings',headers=h(a),json=body).status_code==409
    review=c.get(path+f'/meetings/{meeting["id"]}/availability',headers=h(a))
    assert review.status_code==200 and review.json()['status']=='review_needed'
    assert c.get(path+f'/meetings/{meeting["id"]}/availability',headers=h(o)).status_code==404


def test_timezone_and_bitmap_validation(people):
    c,_,a,_,_,g=people
    body=dict(**window(),expected_version=0,consent=True,bitmap='fff',captured_at=datetime.now(timezone.utc).isoformat())
    assert c.put(f'/groups/{g["id"]}/availability/me',headers=h(a),json=body).status_code==422
    assert c.post(f'/groups/{g["id"]}/availability/common',headers=h(a),json={**window(),'window_start':'2026-11-01T00:00:00'}).status_code==422


def test_parallel_refresh_has_one_winner_and_revokes_family(api):
    c,_=api;a=account(c,'parallel@example.com')
    with ThreadPoolExecutor(max_workers=2) as pool:
        results=list(pool.map(lambda _:c.post('/auth/refresh',json={'refresh_token':a['refresh_token']}),range(2)))
    assert sorted(r.status_code for r in results)==[200,401]
    winner=next(r.json() for r in results if r.status_code==200)
    assert c.get('/users/me',headers=h(winner)).status_code==401


def test_invite_last_use_is_atomic(people):
    c,_,a,b,o,g=people
    invite=c.post(f'/groups/{g["id"]}/invites',headers=h(a),json={'max_uses':1}).json()
    with ThreadPoolExecutor(max_workers=2) as pool:
        results=list(pool.map(lambda person:c.post('/groups/join',headers=h(person),json={'invite_code':invite['invite_code']}),[b,o]))
    assert sorted(r.status_code for r in results)==[201,404]


def test_concurrent_availability_revoke_cannot_be_overwritten(people):
    c,_,a,b,_,g=people;approve(c,a,b,g)
    assert publish(c,b,g).status_code==200
    def operation(revoke):
        if revoke:return c.put(f'/groups/{g["id"]}/availability/me',headers=h(b),json={'consent':False,'expected_version':1})
        return publish(c,b,g,expected=1)
    with ThreadPoolExecutor(max_workers=2) as pool:results=list(pool.map(operation,[True,False]))
    assert sorted(r.status_code for r in results)==[200,409]
    state=c.get(f'/groups/{g["id"]}/availability/me',headers=h(b)).json()
    # If publish won the race, re-fetch then revoke. A stale publish must now fail.
    if state['consent']:
        assert c.put(f'/groups/{g["id"]}/availability/me',headers=h(b),json={'consent':False,'expected_version':state['version']}).status_code==200
    assert publish(c,b,g,expected=1).status_code==409
    assert c.get(f'/groups/{g["id"]}/availability/me',headers=h(b)).json()['bitmap'] is None


def test_new_api_normalizes_offset_and_validates_iana_zone(people):
    c,_,a,b,_,g=people;approve(c,a,b,g)
    assert publish(c,a,g).status_code==200;assert publish(c,b,g).status_code==200
    result=c.post(f'/groups/{g["id"]}/availability/suggestions',headers=h(a),json={**window(),'duration_min':60}).json()
    slot=result['suggestions'][0]
    start=datetime.fromisoformat(slot['start_at'].replace('Z','+00:00'))
    offset=timezone(timedelta(hours=7))
    body=dict(title='Offset meeting',start_at=start.astimezone(offset).isoformat(),end_at=(start+timedelta(hours=1)).astimezone(offset).isoformat(),timezone='Asia/Ho_Chi_Minh',availability_revision=result['availability_revision'])
    response=c.post(f'/groups/{g["id"]}/meetings',headers=h(a),json=body)
    assert response.status_code==201,response.text
    actual=datetime.fromisoformat(response.json()['start_at'].replace('Z','+00:00'))
    assert actual==start and actual.utcoffset()==timedelta(0)
    body['timezone']='Invalid/Zone'
    assert c.post(f'/groups/{g["id"]}/meetings',headers=h(a),json=body).status_code==422
