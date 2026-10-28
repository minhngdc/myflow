"""Rotating opaque refresh tokens, revocable sessions and shared DB throttles."""
import hashlib
import hmac
import os
import secrets
import uuid
from datetime import datetime, timedelta, timezone
import psycopg
from fastapi import APIRouter, Depends, HTTPException, Request
from pwdlib import PasswordHash
from pydantic import Field
from db import connect
from schemas import InputModel, LoginRequest
from security import get_current_user, create_access_token, JWT_EXPIRE_MINUTES

router=APIRouter()
password_hash=PasswordHash.recommended()
DUMMY_HASH=password_hash.hash(secrets.token_urlsafe(32))

def digest(value):
    return hashlib.sha256(value.encode()).hexdigest()

def throttle(request, email='', *, prefix='login'):
    # Use transport peer only. Forwarded headers are not trusted here.
    peer=request.client.host if request.client else 'unknown'
    now=datetime.now(timezone.utc)
    window=now.replace(minute=(now.minute//15)*15,second=0,microsecond=0)
    blocked=False
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("DELETE FROM auth_rate_limits WHERE window_start < now() - interval '1 day'")
            for key,limit in [(prefix+':ip:'+peer,60),(prefix+':account:'+email,10)] if email else [(prefix+':ip:'+peer,60)]:
                # HMAC keeps email hashes resistant to offline dictionary enumeration.
                bucket=hmac.new(os.environ['JWT_SECRET'].encode(),key.encode(),hashlib.sha256).hexdigest()
                cur.execute("""INSERT INTO auth_rate_limits VALUES(%s,%s,1)
                    ON CONFLICT(bucket_hash,window_start) DO UPDATE SET attempts=auth_rate_limits.attempts+1
                    RETURNING attempts""",(bucket,window))
                blocked |= cur.fetchone()['attempts'] > limit
    if blocked:
        raise HTTPException(429,'Too many attempts',headers={'Retry-After':str(max(1,int((window+timedelta(minutes=15)-now).total_seconds())))})

class RefreshRequest(InputModel):
    refresh_token: str = Field(min_length=40,max_length=256)

def issue(cur,user,session_id,expires_at):
    raw=secrets.token_urlsafe(48)
    cur.execute('INSERT INTO refresh_tokens(token_hash,session_id) VALUES(%s,%s)',(digest(raw),session_id))
    return dict(access_token=create_access_token(user['id'],user['email'],str(session_id)),
        refresh_token=raw,token_type='bearer',expires_in=JWT_EXPIRE_MINUTES*60,
        refresh_expires_at=expires_at,user={k:user[k] for k in ('id','email','full_name')})

@router.post('/auth/login')
def login(body:LoginRequest,request:Request):
    email=str(body.email).strip().lower()
    throttle(request,email)
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute('SELECT id,email,full_name,password_hash,is_active FROM users WHERE email=%s',(email,))
            user=cur.fetchone()
            try: valid=password_hash.verify(body.password,user['password_hash'] if user else DUMMY_HASH)
            except Exception: valid=False
            if not user or not user['is_active'] or not valid:
                raise HTTPException(401,'Invalid email or password')
            sid=uuid.uuid4();expires=datetime.now(timezone.utc)+timedelta(days=30)
            cur.execute('INSERT INTO auth_sessions(id,user_id,expires_at) VALUES(%s,%s,%s)',(sid,user['id'],expires))
            return issue(cur,user,sid,expires)

@router.post('/auth/refresh')
def refresh(body:RefreshRequest,request:Request):
    throttle(request,prefix='refresh')
    result=None
    # Commit reuse revocation before raising 401 outside the transaction.
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute('SELECT session_id FROM refresh_tokens WHERE token_hash=%s',(digest(body.refresh_token),))
            token=cur.fetchone()
            if token:
                cur.execute("""SELECT s.*,u.email,u.full_name,u.is_active FROM auth_sessions s
                    JOIN users u ON u.id=s.user_id WHERE s.id=%s FOR UPDATE OF s""",(token['session_id'],))
                session=cur.fetchone()
                cur.execute('SELECT used_at FROM refresh_tokens WHERE token_hash=%s',(digest(body.refresh_token),))
                token=cur.fetchone()
                if session and token and not session['revoked_at'] and session['expires_at']>datetime.now(timezone.utc):
                    if token['used_at'] or not session['is_active']:
                        cur.execute('UPDATE auth_sessions SET revoked_at=now() WHERE id=%s',(session['id'],))
                    else:
                        cur.execute('UPDATE refresh_tokens SET used_at=now() WHERE token_hash=%s',(digest(body.refresh_token),))
                        user=dict(id=session['user_id'],email=session['email'],full_name=session['full_name'])
                        result=issue(cur,user,session['id'],session['expires_at'])
    if result is None: raise HTTPException(401,'Invalid or expired refresh token')
    return result

@router.post('/auth/logout')
def logout(user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute('UPDATE auth_sessions SET revoked_at=now() WHERE id=%s AND user_id=%s',(user.get('_session_id'),user['id']))
    return {'revoked':True}

@router.post('/auth/logout-all')
def logout_all(user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute('UPDATE auth_sessions SET revoked_at=now() WHERE user_id=%s AND revoked_at IS NULL',(user['id'],))
    return {'revoked':True}

@router.get('/auth/sessions')
def sessions(user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute("""SELECT id,created_at,expires_at,device_label FROM auth_sessions
                WHERE user_id=%s AND revoked_at IS NULL AND expires_at>now() ORDER BY created_at DESC LIMIT 100""",(user['id'],))
            return {'items':cur.fetchall()}

@router.delete('/auth/sessions/{session_id}')
def revoke(session_id:uuid.UUID,user=Depends(get_current_user)):
    with connect() as conn:
        with conn.cursor() as cur:
            cur.execute('UPDATE auth_sessions SET revoked_at=now() WHERE id=%s AND user_id=%s RETURNING id',(session_id,user['id']))
            if not cur.fetchone():raise HTTPException(404,'Session not found')
    return {'revoked':True}
