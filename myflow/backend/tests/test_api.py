import os
import unittest
from datetime import datetime, timedelta, timezone
from unittest.mock import patch

import jwt
from fastapi import HTTPException
from fastapi.security import HTTPAuthorizationCredentials

import main
import security
from schemas import EventCreate, RegisterRequest, TaskCreate


class FakeCursor:
    def __init__(self, user):
        self.user = user

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def execute(self, query, params=None):
        self.query = query
        self.params = params

    def fetchone(self):
        return self.user


class FakeConnection:
    def __init__(self, user):
        self.user = user

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc, tb):
        return False

    def cursor(self):
        return FakeCursor(self.user)


class BackendUnitTests(unittest.TestCase):
    def setUp(self):
        self.secret_patch = patch.dict(os.environ, {"JWT_SECRET": "unit-test-only-secret-at-least-32-bytes", "ALLOW_LEGACY_ACCESS_TOKENS": "1"})
        self.secret_patch.start()

    def tearDown(self):
        self.secret_patch.stop()

    def credentials(self, token):
        return HTTPAuthorizationCredentials(scheme="Bearer", credentials=token)

    def test_root_and_openapi_cover_documented_resource_groups(self):
        self.assertEqual(main.root(), {"message": "MyFlow API is running"})
        paths = main.app.openapi()["paths"]
        for path in (
            "/auth/register",
            "/users/me/profile",
            "/tasks",
            "/events",
            "/tasks/{task_id}/time-logs",
            "/reminders",
            "/groups",
            "/groups/{group_id}/calendars",
            "/event-change-proposals",
            "/shift-swap-requests",
            "/workplaces",
            "/planning-runs",
            "/user-devices",
        ):
            self.assertIn(path, paths)
        public_paths = {"/", "/health", "/auth/register", "/auth/login", "/auth/refresh"}
        for path, operations in paths.items():
            if path not in public_paths:
                for operation in operations.values():
                    self.assertTrue(operation.get("security"), f"missing bearer security on {path}")

    def test_valid_bearer_token_loads_active_user(self):
        token = security.create_access_token(7, "user@example.com")
        user = {
            "id": 7,
            "email": "user@example.com",
            "full_name": "Test User",
            "is_active": True,
        }
        with patch.object(security, "connect", return_value=FakeConnection(user)):
            authenticated = security.get_current_user(self.credentials(token))
        self.assertEqual(authenticated["id"], 7)

    def test_invalid_and_expired_tokens_are_rejected_before_database_access(self):
        with patch.object(security, "connect", side_effect=AssertionError("database should not be used")):
            with self.assertRaises(HTTPException) as invalid:
                security.get_current_user(self.credentials("not-a-token"))
            self.assertEqual(invalid.exception.status_code, 401)

            expired = jwt.encode(
                {
                    "sub": "7",
                    "iat": datetime.now(timezone.utc) - timedelta(hours=2),
                    "exp": datetime.now(timezone.utc) - timedelta(hours=1),
                },
                os.environ["JWT_SECRET"],
                algorithm="HS256",
            )
            with self.assertRaises(HTTPException) as expired_error:
                security.get_current_user(self.credentials(expired))
            self.assertEqual(expired_error.exception.status_code, 401)

    def test_inactive_user_cannot_use_a_valid_token(self):
        token = security.create_access_token(7, "user@example.com")
        user = {"id": 7, "email": "user@example.com", "full_name": "Test User", "is_active": False}
        with patch.object(security, "connect", return_value=FakeConnection(user)):
            with self.assertRaises(HTTPException) as error:
                security.get_current_user(self.credentials(token))
        self.assertEqual(error.exception.status_code, 401)

    def test_registration_and_task_validation(self):
        with self.assertRaises(Exception):
            RegisterRequest(email="not-email", password="password123", full_name="Test")

        task = TaskCreate(title="Read", due_at="2026-10-23T09:00:00")
        self.assertEqual(task.title, "Read")

        with self.assertRaises(Exception):
            TaskCreate(title="Read", due_at="2026-10-23T09:00:00Z")

    def test_event_interval_validation(self):
        with self.assertRaises(Exception):
            EventCreate(
                title="Meeting",
                start_at="2026-10-23T11:00:00",
                end_at="2026-10-23T10:00:00",
            )


if __name__ == "__main__":
    unittest.main()

