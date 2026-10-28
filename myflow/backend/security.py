import os
from datetime import datetime, timedelta, timezone

import jwt
from fastapi import Depends, HTTPException
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from db import connect

JWT_ALGORITHM = "HS256"
JWT_EXPIRE_MINUTES = 15
bearer = HTTPBearer(auto_error=False)


def create_access_token(user_id: int, email: str, session_id: str | None = None) -> str:
    secret = os.getenv("JWT_SECRET")
    if not secret:
        raise HTTPException(status_code=500, detail="JWT_SECRET is not configured")
    now = datetime.now(timezone.utc)
    return jwt.encode(
        {
            "sub": str(user_id),
            **({"sid": session_id} if session_id else {}),
            "email": email,
            "iat": now,
            "exp": now + timedelta(minutes=JWT_EXPIRE_MINUTES),
        },
        secret,
        algorithm=JWT_ALGORITHM,
    )


def get_current_user(
    credentials: HTTPAuthorizationCredentials | None = Depends(bearer),
):
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=401,
            detail="Bearer token required",
            headers={"WWW-Authenticate": "Bearer"},
        )
    secret = os.getenv("JWT_SECRET")
    if not secret:
        raise HTTPException(status_code=500, detail="JWT_SECRET is not configured")
    try:
        payload = jwt.decode(
            credentials.credentials,
            secret,
            algorithms=[JWT_ALGORITHM],
            options={"require": ["sub", "exp"]},
        )
        user_id = int(payload["sub"])
    except (jwt.InvalidTokenError, KeyError, TypeError, ValueError):
        raise HTTPException(
            status_code=401,
            detail="Invalid or expired access token",
            headers={"WWW-Authenticate": "Bearer"},
        )

    sid = payload.get("sid")
    if not sid and os.getenv("ALLOW_LEGACY_ACCESS_TOKENS", "0") != "1":
        raise HTTPException(status_code=401, detail="Sign in again to create a revocable session")
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT id, email, full_name, is_active FROM users WHERE id = %s",
                    (user_id,),
                )
                user = cursor.fetchone()
                if sid:
                    import uuid
                    try: sid = str(uuid.UUID(sid))
                    except (ValueError, TypeError, AttributeError):
                        raise HTTPException(status_code=401, detail="Invalid session")
                    cursor.execute("SELECT id FROM auth_sessions WHERE id=%s AND user_id=%s AND revoked_at IS NULL AND expires_at>now()", (sid,user_id))
                    if cursor.fetchone() is None:
                        raise HTTPException(status_code=401, detail="Session revoked or expired")
                    if user is not None: user["_session_id"] = sid
    except HTTPException:
        raise
    except Exception:
        raise HTTPException(status_code=503, detail="Could not access the database")

    if user is None or not user["is_active"]:
        raise HTTPException(
            status_code=401,
            detail="Account is unavailable",
            headers={"WWW-Authenticate": "Bearer"},
        )
    return user

