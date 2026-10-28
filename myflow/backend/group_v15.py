"""Group access is always authorized from current server membership."""
import hashlib
import secrets
import uuid
from datetime import datetime,timedelta,timezone
from fastapi import APIRouter,Depends,HTTPException,Request
from pydantic import Field,model_validator
from db import connect,fetch_one
from schemas import InputModel, AwareDateTime
from security import get_current_user
from sessions import digest,throttle
from routes import assert_group_member,assert_group_admin

router=APIRouter()

def locked_group(cur,gid,uid,admin=False):
    cur.execute('SELECT id FROM groups WHERE id=%s FOR UPDATE',(gid,))
    if not cur.fetchone():raise HTTPException(404,'Group not found')
    return (assert_group_admin if admin else assert_group_member)(cur,gid,uid)

def public_group(group):
    return {k:v for k,v in group.items() if k!='invite_code'}

class InviteCreate(InputModel):
    expires_hours:int=Field(default=24,ge=1,le=168)
    max_uses:int=Field(default=10,ge=1,le=100)

def issue_invite(cur,gid,uid,hours=24,max_uses=10):
    raw=secrets.token_urlsafe(32);iid=uuid.uuid4()
    cur.execute("""INSERT INTO group_invites(id,group_id,token_hash,created_by,expires_at,max_uses)
        VALUES(%s,%s,%s,%s,now()+(%s * interval '1 hour'),%s) RETURNING id,expires_at,max_uses""",
        (iid,gid,digest(raw),uid,hours,max_uses))
    return {**cur.fetchone(),'invite_code':raw}

@router.post('/groups/{group_id}/invites',status_code=201)
def invite(group_id:int,body:InviteCreate,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'],True)
            return issue_invite(cur,group_id,user['id'],body.expires_hours,body.max_uses)

@router.get('/groups/{group_id}/invites')
def invites(group_id:int,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            assert_group_admin(cur,group_id,user['id'])
            cur.execute('SELECT id,created_at,expires_at,revoked_at,max_uses,use_count FROM group_invites WHERE group_id=%s ORDER BY created_at DESC LIMIT 100',(group_id,))
            return {'items':cur.fetchall()}

@router.delete('/groups/{group_id}/invites/{invite_id}')
def revoke_invite(group_id:int,invite_id:uuid.UUID,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'],True)
            cur.execute('UPDATE group_invites SET revoked_at=now() WHERE id=%s AND group_id=%s RETURNING id',(invite_id,group_id))
            if not cur.fetchone():raise HTTPException(404,'Invite not found')
    return {'revoked':True}

def request_join(cur,code,uid):
    # Lookup reveals nothing to unauthenticated clients; caller has rate limiting.
    cur.execute('SELECT group_id FROM group_invites WHERE token_hash=%s',(digest(code),))
    row=cur.fetchone()
    if not row:raise HTTPException(404,'Invalid or expired invite')
    cur.execute('SELECT id FROM groups WHERE id=%s FOR UPDATE',(row['group_id'],))
    cur.execute('SELECT * FROM group_invites WHERE token_hash=%s FOR UPDATE',(digest(code),))
    invite=cur.fetchone()
    # The group/invite may have been deleted between lookup and row lock.
    if not invite:raise HTTPException(404,'Invalid or expired invite')
    gid=invite['group_id']
    if invite['revoked_at'] or invite['expires_at']<=datetime.now(timezone.utc) or invite['use_count']>=invite['max_uses']:
        raise HTTPException(404,'Invalid or expired invite')
    cur.execute('SELECT status FROM group_join_requests WHERE group_id=%s AND user_id=%s',(gid,uid))
    prior=cur.fetchone()
    if prior and prior['status'] in ('blocked','rejected'):raise HTTPException(403,'Membership requires administrator review')
    cur.execute("SELECT 1 FROM group_members WHERE group_id=%s AND user_id=%s AND status='active'",(gid,uid))
    if cur.fetchone():return {'group_id':gid,'status':'active'}
    if prior and prior['status']=='pending':return {'group_id':gid,'status':'pending'}
    cur.execute("""INSERT INTO group_join_requests(group_id,user_id,status) VALUES(%s,%s,'pending')
        ON CONFLICT(group_id,user_id) DO UPDATE SET status='pending',requested_at=now(),resolved_at=NULL""",(gid,uid))
    cur.execute('UPDATE group_invites SET use_count=use_count+1 WHERE id=%s',(invite['id'],))
    return {'group_id':gid,'status':'pending'}

@router.get('/groups/{group_id}/join-requests')
def requests(group_id:int,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            assert_group_admin(cur,group_id,user['id'])
            cur.execute("""SELECT r.user_id,r.status,r.requested_at,u.full_name FROM group_join_requests r
                JOIN users u ON u.id=r.user_id WHERE group_id=%s AND status='pending' ORDER BY requested_at LIMIT 100""",(group_id,))
            return {'items':cur.fetchall()}

class Approval(InputModel):
    approve:bool

@router.post('/groups/{group_id}/join-requests/{member_id}/resolve')
def approve(group_id:int,member_id:int,body:Approval,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'],True)
            cur.execute("SELECT * FROM group_join_requests WHERE group_id=%s AND user_id=%s AND status='pending' FOR UPDATE",(group_id,member_id))
            if not cur.fetchone():raise HTTPException(404,'Pending request not found')
            state='approved' if body.approve else 'rejected'
            cur.execute('UPDATE group_join_requests SET status=%s,resolved_at=now() WHERE group_id=%s AND user_id=%s',(state,group_id,member_id))
            if body.approve:
                cur.execute("""INSERT INTO group_members(group_id,user_id,role,status) VALUES(%s,%s,'member','active')
                    ON CONFLICT(group_id,user_id) DO UPDATE SET role='member',status='active',joined_at=now()""",(group_id,member_id))
    return {'status':state}

class Window(InputModel):
    window_start:AwareDateTime
    window_end:AwareDateTime
    resolution_min:int=Field(default=30)
    @model_validator(mode='after')
    def interval(self):
        if self.resolution_min not in (15,30,60):raise ValueError('Unsupported resolution')
        seconds=(self.window_end-self.window_start).total_seconds()
        if not 0 < seconds <= 14*86400 or seconds % (self.resolution_min*60):raise ValueError('Window must be a whole number of slots, at most 14 days')
        if self.window_start.timestamp() % (self.resolution_min*60):raise ValueError('Window must align with UTC slot boundaries')
        return self

class Share(InputModel):
    expected_version:int=Field(ge=0)
    consent:bool
    schema_version:int=Field(default=1,ge=1,le=1)
    window_start:AwareDateTime|None=None
    window_end:AwareDateTime|None=None
    resolution_min:int|None=None
    bitmap:str|None=Field(default=None,max_length=1344,pattern='^[bf?]+$')
    captured_at:AwareDateTime|None=None
    @model_validator(mode='after')
    def valid_payload(self):
        if self.consent:
            if any(x is None for x in [self.window_start,self.window_end,self.resolution_min,self.bitmap,self.captured_at]):raise ValueError('Explicit consent requires a complete snapshot')
            window=Window(window_start=self.window_start,window_end=self.window_end,resolution_min=self.resolution_min)
            if len(self.bitmap)!=int((window.window_end-window.window_start).total_seconds()/(window.resolution_min*60)):raise ValueError('Bitmap length mismatch')
            age=(datetime.now(timezone.utc)-self.captured_at).total_seconds()
            if not -60<=age<=86400:raise ValueError('Snapshot is stale or from future')
        elif any(x is not None for x in [self.window_start,self.window_end,self.resolution_min,self.bitmap,self.captured_at]):
            raise ValueError('Revocation must not contain calendar data')
        return self

@router.get('/groups/{group_id}/availability/me')
def my_share(group_id:int,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            assert_group_member(cur,group_id,user['id'])
            row=fetch_one(cur,'availability_shares',{'group_id':group_id,'user_id':user['id']})
            return row or {'version':0,'consent':False}

@router.put('/groups/{group_id}/availability/me')
def share(group_id:int,body:Share,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'])
            row=fetch_one(cur,'availability_shares',{'group_id':group_id,'user_id':user['id']})
            if body.expected_version != (row['version'] if row else 0):raise HTTPException(409,'Availability version changed')
            cur.execute("""INSERT INTO availability_shares(group_id,user_id,consent,version,window_start,window_end,resolution_min,bitmap,captured_at,expires_at)
                VALUES(%s,%s,%s,%s,%s,%s,%s,%s,%s,%s)
                ON CONFLICT(group_id,user_id) DO UPDATE SET consent=excluded.consent,version=excluded.version,
                window_start=excluded.window_start,window_end=excluded.window_end,resolution_min=excluded.resolution_min,
                bitmap=excluded.bitmap,captured_at=excluded.captured_at,expires_at=excluded.expires_at,updated_at=now()
                RETURNING version,consent,updated_at""",
                (group_id,user['id'],body.consent,body.expected_version+1,body.window_start,body.window_end,body.resolution_min,body.bitmap,body.captured_at,
                 min(body.window_end,body.captured_at+timedelta(hours=24)) if body.consent else None))
            return cur.fetchone()

def common(cur,gid,window):
    cur.execute("""SELECT u.id,a.* FROM users u JOIN (
        SELECT user_id FROM group_members WHERE group_id=%s AND status='active'
        UNION SELECT created_by FROM groups WHERE id=%s) m ON m.user_id=u.id
        LEFT JOIN availability_shares a ON a.user_id=u.id AND a.group_id=%s WHERE u.is_active ORDER BY u.id""",(gid,gid,gid))
    members=cur.fetchall()
    if len(members)>200:raise HTTPException(422,'Group too large for this availability version')
    now=datetime.now(timezone.utc)
    rev=hashlib.sha256('|'.join(f"{m['id']}:{m['version']}:{m['expires_at']}" for m in members).encode()).hexdigest()
    slots=[];step=timedelta(minutes=window.resolution_min);start=window.window_start
    while start<window.window_end:
        end=start+step;free=unknown=0
        for m in members:
            state='?'
            if m['consent'] and m['expires_at']>now and m['window_start']<=start and m['window_end']>=end:
                # Conservatively require every source cell intersecting this target cell.
                source=m['resolution_min']*60
                first=int((start-m['window_start']).total_seconds()//source)
                last=int(((end-m['window_start']).total_seconds()-1)//source)
                cells=m['bitmap'][first:last+1]
                state='b' if 'b' in cells else ('f' if cells and all(c=='f' for c in cells) else '?')
            free+=state=='f';unknown+=state=='?'
        slots.append(dict(start_at=start,end_at=end,free_count=free,unknown_count=unknown))
        start=end
    return dict(schema_version=1,member_count=len(members),availability_revision=rev,slots=slots,
        fetched_at=now,last_updated_at=max((m['updated_at'] for m in members if m['updated_at']),default=None))

@router.post('/groups/{group_id}/availability/common')
def shared_time(group_id:int,body:Window,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'])
            return common(cur,group_id,body)

class Search(Window):
    duration_min:int=Field(default=60,ge=15,le=480)

@router.post('/groups/{group_id}/availability/suggestions')
def suggestions(group_id:int,body:Search,user=Depends(get_current_user)):
    if body.duration_min % body.resolution_min:raise HTTPException(422,'Duration must align with slots')
    result=shared_time(group_id,body,user);needed=body.duration_min//body.resolution_min
    candidates=[]
    for i in range(len(result['slots'])-needed+1):
        cells=result['slots'][i:i+needed]
        if all(x['free_count']==result['member_count'] and x['unknown_count']==0 for x in cells):
            candidates.append(dict(start_at=cells[0]['start_at'],end_at=cells[-1]['end_at']))
    return {**result,'suggestions':candidates[:100]}

class Meeting(InputModel):
    title:str=Field(min_length=1,max_length=200)
    start_at:AwareDateTime
    end_at:AwareDateTime
    timezone:str='Asia/Ho_Chi_Minh'
    availability_revision:str=Field(min_length=64,max_length=64)
    @model_validator(mode='after')
    def valid_meeting(self):
        from zoneinfo import ZoneInfo,ZoneInfoNotFoundError
        try:ZoneInfo(self.timezone)
        except (ZoneInfoNotFoundError,ValueError):raise ValueError('Unknown IANA timezone')
        Window(window_start=self.start_at,window_end=self.end_at,resolution_min=15)
        if not self.title.strip():raise ValueError('Title cannot be blank')
        return self

@router.post('/groups/{group_id}/meetings',status_code=201)
def confirm(group_id:int,body:Meeting,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'],True)
            availability=common(cur,group_id,Window(window_start=body.start_at,window_end=body.end_at,resolution_min=15))
            if availability['availability_revision']!=body.availability_revision:raise HTTPException(409,'Availability changed; refresh before confirming')
            if any(s['unknown_count'] or s['free_count']!=availability['member_count'] for s in availability['slots']):raise HTTPException(409,'Not everyone is known free')
            cur.execute("""INSERT INTO group_meetings(id,group_id,created_by,title,start_at,end_at,timezone)
                VALUES(%s,%s,%s,%s,%s,%s,%s) RETURNING *""",(uuid.uuid4(),group_id,user['id'],body.title.strip(),body.start_at,body.end_at,body.timezone))
            return cur.fetchone()

@router.get('/groups/{group_id}/meetings')
def meetings(group_id:int,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            assert_group_member(cur,group_id,user['id'])
            cur.execute("""SELECT m.*,coalesce((SELECT jsonb_agg(jsonb_build_object('user_id',gm.user_id,'response',r.response))
                FROM group_members gm LEFT JOIN meeting_responses r ON r.user_id=gm.user_id AND r.meeting_id=m.id
                WHERE gm.group_id=m.group_id AND gm.status='active'),'[]'::jsonb) AS responses
                FROM group_meetings m WHERE group_id=%s ORDER BY start_at DESC LIMIT 100""",(group_id,))
            return {'items':cur.fetchall(),'fetched_at':datetime.now(timezone.utc)}

class RSVP(InputModel):
    response:str=Field(pattern='^(accepted|declined)$')

@router.put('/groups/{group_id}/meetings/{meeting_id}/response')
def respond(group_id:int,meeting_id:uuid.UUID,body:RSVP,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'])
            cur.execute("SELECT id FROM group_meetings WHERE id=%s AND group_id=%s AND status='confirmed'",(meeting_id,group_id))
            if not cur.fetchone():raise HTTPException(404,'Meeting not found')
            cur.execute("""INSERT INTO meeting_responses(meeting_id,user_id,response) VALUES(%s,%s,%s)
                ON CONFLICT(meeting_id,user_id) DO UPDATE SET response=excluded.response,updated_at=now()""",(meeting_id,user['id'],body.response))
    return {'response':body.response,'add_to_personal_calendar_requires_confirmation':True}

@router.get('/groups/{group_id}/meetings/{meeting_id}/availability')
def meeting_availability(group_id:int,meeting_id:uuid.UUID,user=Depends(get_current_user)):
    """Re-evaluate against current consented snapshots after calendars change.
    Busy can include the meeting itself; this is an advisory check, not proof of a conflict.
    """
    with connect() as conn:
        with conn.cursor() as cur:
            locked_group(cur,group_id,user['id'])
            cur.execute('SELECT * FROM group_meetings WHERE id=%s AND group_id=%s',(meeting_id,group_id))
            meeting=cur.fetchone()
            if not meeting:raise HTTPException(404,'Meeting not found')
            result=common(cur,group_id,Window(window_start=meeting['start_at'],window_end=meeting['end_at'],resolution_min=15))
            return {**result,'status': 'unknown' if any(s['unknown_count'] for s in result['slots']) else ('review_needed' if any(s['free_count']!=result['member_count'] for s in result['slots']) else 'free'),
                'includes_personal_calendar_meeting_if_added':True}
