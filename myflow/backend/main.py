import os
from datetime import datetime

import psycopg
from dotenv import load_dotenv
from fastapi import FastAPI, HTTPException, Request
from fastapi.responses import JSONResponse
from pwdlib import PasswordHash

load_dotenv()

from db import connect
from routes import router
from schemas import LoginRequest, RegisterRequest
from security import JWT_EXPIRE_MINUTES, create_access_token

password_hash = PasswordHash.recommended()

app = FastAPI(
    title="MyFlow API",
    description="Backend API for the MyFlow application",
    version="1.1.0",
)
app.include_router(router)
from sessions import router as sessions_router, throttle
app.include_router(sessions_router)

@app.exception_handler(psycopg.Error)
async def safe_database_error(request: Request, exc: psycopg.Error):
    return JSONResponse(status_code=503, content={"detail": "Database operation failed"})


@app.get("/")
def root():
    return {"message": "MyFlow API is running"}


@app.get("/health")
def health_check():
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute("SELECT 1")
                cursor.fetchone()
        return {"status": "ok", "database": "connected"}
    except HTTPException:
        raise
    except Exception:
        raise HTTPException(status_code=503, detail="Database connection failed")


@app.post("/auth/register", status_code=201)
def register(request: RegisterRequest, http_request: Request):
    throttle(http_request, str(request.email).lower(), prefix="register")
    email = str(request.email).strip().lower()
    full_name = request.full_name.strip()
    if not full_name:
        raise HTTPException(status_code=422, detail="Full name cannot be empty")

    hashed_password = password_hash.hash(request.password)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    INSERT INTO users (email, password_hash, full_name)
                    VALUES (%s, %s, %s)
                    RETURNING id, email, full_name, created_at
                    """,
                    (email, hashed_password, full_name),
                )
                user = cursor.fetchone()
                cursor.execute("INSERT INTO profiles (user_id) VALUES (%s)", (user["id"],))
                cursor.execute("INSERT INTO user_settings (user_id) VALUES (%s)", (user["id"],))
        return {"message": "Registration successful", "user": user}
    except psycopg.errors.UniqueViolation:
        raise HTTPException(status_code=409, detail="Email already registered")
    except psycopg.Error as exc:
        from db import database_http_error

        database_http_error(exc)



from group_v15 import router as group_v15_router
app.include_router(group_v15_router)
