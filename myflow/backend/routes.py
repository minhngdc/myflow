import json
import secrets
from datetime import datetime, timezone
from typing import Any

import psycopg
from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.encoders import jsonable_encoder
from psycopg.types.json import Jsonb

from db import (
    connect,
    database_http_error,
    delete_row,
    fetch_one,
    insert_row,
    list_rows,
    update_row,
)
from schemas import (
    CalendarCreate,
    CalendarEventCreate,
    CalendarUpdate,
    DeviceUpsert,
    EventCreate,
    EventProposalCreate,
    EventUpdate,
    GroupCreate,
    GroupJoin,
    GroupUpdate,
    MemberUpdate,
    PlanningItemCreate,
    PlanningItemUpdate,
    PlanningRunCreate,
    PlanningRunUpdate,
    ProfileUpdate,
    ProposalResolution,
    ReminderCreate,
    ReminderUpdate,
    SettingsUpdate,
    ShiftSwapCreate,
    ShiftSwapResolution,
    StatusUpdate,
    TaskCreate,
    TaskUpdate,
    TimeLogCreate,
    TimeLogUpdate,
    UserUpdate,
    WorkplaceCreate,
    WorkplaceUpdate,
)
from security import get_current_user

router = APIRouter()
PAGE_LIMIT = 100


def page(limit: int, offset: int):
    return min(max(limit, 1), PAGE_LIMIT), max(offset, 0)


def require_row(row, detail: str = "Record not found"):
    if row is None:
        raise HTTPException(status_code=404, detail=detail)
    return row


def owned(cursor, table: str, row_id: int, user_id: int, user_column: str = "user_id"):
    return fetch_one(cursor, table, {"id": row_id, user_column: user_id})


def model_values(model, *, exclude: set[str] | None = None):
    values = model.model_dump(exclude_unset=True)
    for key in exclude or set():
        values.pop(key, None)
    return values


def assert_group_member(cursor, group_id: int, user_id: int):
    group = fetch_one(cursor, "groups", {"id": group_id})
    if group is None:
        raise HTTPException(status_code=404, detail="Group not found")
    cursor.execute(
        "SELECT * FROM group_members WHERE group_id = %s AND user_id = %s AND status = 'active'",
        (group_id, user_id),
    )
    row = cursor.fetchone()
    if group["created_by"] == user_id:
        return row or {"group_id": group_id, "user_id": user_id, "role": "admin", "status": "active"}
    if row is None:
        raise HTTPException(status_code=404, detail="Group not found")
    return row


def assert_group_admin(cursor, group_id: int, user_id: int):
    cursor.execute("SELECT created_by FROM groups WHERE id = %s", (group_id,))
    group = cursor.fetchone()
    if group is None:
        raise HTTPException(status_code=404, detail="Group not found")
    if group["created_by"] == user_id:
        return group
    membership = assert_group_member(cursor, group_id, user_id)
    if membership["role"] not in {"admin", "owner"}:
        raise HTTPException(status_code=403, detail="Group administrator role required")
    return group


def ensure_event_access(cursor, event_id: int, user_id: int):
    event = fetch_one(cursor, "events", {"id": event_id})
    if event is None:
        raise HTTPException(status_code=404, detail="Event not found")
    if event["user_id"] == user_id:
        return event
    cursor.execute(
        """
        SELECT gc.visibility, gc.owner_user_id, g.created_by, gm.role
        FROM calendar_events ce
        JOIN group_calendars gc ON gc.id = ce.calendar_id
        JOIN groups g ON g.id = gc.group_id
        LEFT JOIN group_members gm ON gm.group_id = gc.group_id AND gm.user_id = %s
        WHERE ce.event_id = %s
          AND (gm.status = 'active' OR g.created_by = %s)
        ORDER BY CASE WHEN gc.visibility = 'members' THEN 0 ELSE 1 END
        LIMIT 1
        """,
        (user_id, event_id, user_id),
    )
    shared = cursor.fetchone()
    if shared is None:
        raise HTTPException(status_code=404, detail="Event not found")
    if (shared["visibility"] != "members"
            and shared["owner_user_id"] != user_id
            and shared["created_by"] != user_id
            and shared["role"] not in {"admin", "owner"}):
        raise HTTPException(status_code=404, detail="Event not found")
    return event


def assert_event_in_group(cursor, event_id: int, group_id: int):
    cursor.execute(
        """
        SELECT 1
        FROM calendar_events ce
        JOIN group_calendars gc ON gc.id = ce.calendar_id
        WHERE ce.event_id = %s AND gc.group_id = %s
        LIMIT 1
        """,
        (event_id, group_id),
    )
    if cursor.fetchone() is None:
        raise HTTPException(status_code=404, detail="Event is not shared with this group")


@router.get("/users/me")
def get_me(user=Depends(get_current_user)):
    return {"user": {k: user[k] for k in ("id", "email", "full_name", "is_active")}}


@router.patch("/users/me")
def update_me(request: UserUpdate, user=Depends(get_current_user)):
    full_name = request.full_name.strip()
    if not full_name:
        raise HTTPException(status_code=422, detail="Full name cannot be empty")
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                updated = update_row(
                    cursor, "users", {"full_name": full_name},
                    {"id": user["id"]}, touch_updated_at=True,
                )
        return {"user": {k: updated[k] for k in ("id", "email", "full_name", "is_active")}}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/users/me/profile")
def get_profile(user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                profile = fetch_one(cursor, "profiles", {"user_id": user["id"]})
        return require_row(profile, "Profile not found")
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/users/me/profile")
def update_profile(request: ProfileUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                profile = fetch_one(cursor, "profiles", {"user_id": user["id"]})
                if profile is None:
                    raise HTTPException(status_code=404, detail="Profile not found")
                if values:
                    profile = update_row(
                        cursor, "profiles", values, {"user_id": user["id"]}, touch_updated_at=True
                    )
        return profile
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/users/me/settings")
def get_settings(user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                settings = fetch_one(cursor, "user_settings", {"user_id": user["id"]})
        return require_row(settings, "User settings not found")
    except psycopg.Error as exc:
        database_http_error(exc)


@router.put("/users/me/settings")
def upsert_settings(request: SettingsUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not values:
                    row = fetch_one(cursor, "user_settings", {"user_id": user["id"]})
                    return require_row(row, "User settings not found")
                columns = list(values)
                insert_values = {"user_id": user["id"], **values}
                placeholders = ", ".join(["%s"] * len(insert_values))
                updates = ", ".join(f"{column} = EXCLUDED.{column}" for column in columns)
                cursor.execute(
                    f"INSERT INTO user_settings ({', '.join(insert_values)}) VALUES ({placeholders}) "
                    f"ON CONFLICT (user_id) DO UPDATE SET {updates}, updated_at = NOW() RETURNING *",
                    list(insert_values.values()),
                )
                return cursor.fetchone()
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/tasks", status_code=201)
def create_task(request: TaskCreate, user=Depends(get_current_user)):
    values = request.model_dump(exclude_unset=True)
    values["user_id"] = user["id"]
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return insert_row(cursor, "tasks", values)
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/tasks")
def get_tasks(
    status: str | None = None,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    filters: dict[str, Any] = {"user_id": user["id"]}
    if status is not None:
        filters["status"] = status
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return {"items": list_rows(cursor, "tasks", filters, "due_at", limit, offset),
                        "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/tasks/{task_id}")
def get_task(task_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                task = owned(cursor, "tasks", task_id, user["id"])
        return require_row(task, "Task not found")
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/tasks/{task_id}")
def update_task(task_id: int, request: TaskUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if owned(cursor, "tasks", task_id, user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Task not found")
                row = update_row(
                    cursor, "tasks", values, {"id": task_id, "user_id": user["id"]},
                    touch_updated_at=True,
                ) if values else fetch_one(cursor, "tasks", {"id": task_id, "user_id": user["id"]})
        return row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/tasks/{task_id}/status")
def update_task_status(task_id: int, request: StatusUpdate, user=Depends(get_current_user)):
    return update_task(task_id, TaskUpdate(status=request.status), user)


@router.delete("/tasks/{task_id}")
def delete_task(task_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "tasks", {"id": task_id, "user_id": user["id"]}):
                    raise HTTPException(status_code=404, detail="Task not found")
        return {"message": "Task deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/events", status_code=201)
def create_event(request: EventCreate, user=Depends(get_current_user)):
    values = request.model_dump(exclude_unset=True)
    values["user_id"] = user["id"]
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return insert_row(cursor, "events", values)
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/events")
def get_events(
    status: str | None = None,
    start_from: datetime | None = None,
    start_to: datetime | None = None,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    for timestamp in (start_from, start_to):
        if timestamp is not None and timestamp.tzinfo is not None and timestamp.utcoffset() is not None:
            raise HTTPException(status_code=422, detail="Event filters must use local timestamps without offset")
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                clauses = ["user_id = %s"]
                params: list[Any] = [user["id"]]
                if status is not None:
                    clauses.append("status = %s")
                    params.append(status)
                if start_from is not None:
                    clauses.append("start_at >= %s")
                    params.append(start_from)
                if start_to is not None:
                    clauses.append("start_at < %s")
                    params.append(start_to)
                cursor.execute(
                    f"SELECT * FROM events WHERE {' AND '.join(clauses)} "
                    "ORDER BY start_at NULLS LAST, id LIMIT %s OFFSET %s",
                    [*params, limit, offset],
                )
                return {"items": cursor.fetchall(), "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/events/{event_id}")
def get_event(event_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                row = ensure_event_access(cursor, event_id, user["id"])
        return row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/events/{event_id}")
def update_event(event_id: int, request: EventUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                event = fetch_one(cursor, "events", {"id": event_id, "user_id": user["id"]})
                if event is None:
                    raise HTTPException(status_code=404, detail="Event not found")
                merged = {**event, **values}
                start_at, end_at = merged.get("start_at"), merged.get("end_at")
                if start_at is not None and end_at is not None and end_at <= start_at:
                    raise HTTPException(status_code=422, detail="end_at must be after start_at")
                row = update_row(cursor, "events", values, {"id": event_id, "user_id": user["id"]},
                                 touch_updated_at=True) if values else event
        return row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/events/{event_id}")
def delete_event(event_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "events", {"id": event_id, "user_id": user["id"]}):
                    raise HTTPException(status_code=404, detail="Event not found")
        return {"message": "Event deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)



@router.post("/tasks/{task_id}/time-logs", status_code=201)
def create_time_log(task_id: int, request: TimeLogCreate, user=Depends(get_current_user)):
    if request.task_id != task_id:
        raise HTTPException(status_code=422, detail="task_id in body must match URL")
    values = request.model_dump(exclude_unset=True)
    values["user_id"] = user["id"]
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if owned(cursor, "tasks", task_id, user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Task not found")
                return insert_row(cursor, "task_time_logs", values)
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/tasks/{task_id}/time-logs")
def get_task_time_logs(
    task_id: int,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if owned(cursor, "tasks", task_id, user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Task not found")
                cursor.execute(
                    "SELECT * FROM task_time_logs WHERE task_id = %s AND user_id = %s "
                    "ORDER BY started_at DESC, id LIMIT %s OFFSET %s",
                    (task_id, user["id"], limit, offset),
                )
                return {"items": cursor.fetchall(), "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/time-logs/{log_id}")
def update_time_log(log_id: int, request: TimeLogUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                row = owned(cursor, "task_time_logs", log_id, user["id"])
                if row is None:
                    raise HTTPException(status_code=404, detail="Time log not found")
                merged = {**row, **values}
                if merged.get("ended_at") and merged["ended_at"] < merged["started_at"]:
                    raise HTTPException(status_code=422, detail="ended_at must not be before started_at")
                return update_row(cursor, "task_time_logs", values, {"id": log_id, "user_id": user["id"]}) if values else row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/time-logs/{log_id}")
def delete_time_log(log_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "task_time_logs", {"id": log_id, "user_id": user["id"]}):
                    raise HTTPException(status_code=404, detail="Time log not found")
        return {"message": "Time log deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


def assert_reminder_target(cursor, user_id: int, event_id: int | None, task_id: int | None):
    if (event_id is None) == (task_id is None):
        raise HTTPException(status_code=422, detail="Provide exactly one of event_id or task_id")
    if event_id is not None:
        if fetch_one(cursor, "events", {"id": event_id, "user_id": user_id}) is None:
            raise HTTPException(status_code=404, detail="Event not found")
    elif fetch_one(cursor, "tasks", {"id": task_id, "user_id": user_id}) is None:
        raise HTTPException(status_code=404, detail="Task not found")


@router.post("/reminders", status_code=201)
def create_reminder(request: ReminderCreate, user=Depends(get_current_user)):
    values = request.model_dump(exclude_unset=True)
    values["user_id"] = user["id"]
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                assert_reminder_target(cursor, user["id"], values.get("event_id"), values.get("task_id"))
                return insert_row(cursor, "reminders", values)
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/reminders")
def get_reminders(
    status: str | None = None,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                filters: dict[str, Any] = {"user_id": user["id"]}
                if status is not None:
                    filters["status"] = status
                return {"items": list_rows(cursor, "reminders", filters, "remind_at", limit, offset),
                        "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/reminders/{reminder_id}")
def get_reminder(reminder_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                row = owned(cursor, "reminders", reminder_id, user["id"])
        return require_row(row, "Reminder not found")
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/reminders/{reminder_id}")
def update_reminder(reminder_id: int, request: ReminderUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                row = owned(cursor, "reminders", reminder_id, user["id"])
                if row is None:
                    raise HTTPException(status_code=404, detail="Reminder not found")
                return update_row(cursor, "reminders", values, {"id": reminder_id, "user_id": user["id"]}) if values else row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/reminders/{reminder_id}")
def delete_reminder(reminder_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "reminders", {"id": reminder_id, "user_id": user["id"]}):
                    raise HTTPException(status_code=404, detail="Reminder not found")
        return {"message": "Reminder deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/groups", status_code=201)
def create_group(request: GroupCreate, user=Depends(get_current_user)):
    invite_code = secrets.token_urlsafe(12)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                group = insert_row(
                    cursor,
                    "groups",
                    {"name": request.name, "description": request.description,
                     "created_by": user["id"], "invite_code": invite_code},
                )
                insert_row(
                    cursor, "group_members",
                    {"group_id": group["id"], "user_id": user["id"],
                     "role": "admin", "status": "active"},
                )
                from group_v15 import issue_invite, public_group
                invite = issue_invite(cursor, group["id"], user["id"])
                return {**public_group(group), **{"invite_code": invite["invite_code"], "invite_expires_at": invite["expires_at"]}}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/groups")
def get_groups(
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT DISTINCT g.*, (CASE WHEN g.created_by = %s THEN 'admin' ELSE (SELECT role FROM group_members m WHERE m.group_id=g.id AND m.user_id=%s AND m.status='active') END) AS role
                    FROM groups g
                    LEFT JOIN group_members gm ON gm.group_id = g.id
                    WHERE g.created_by = %s OR (gm.user_id = %s AND gm.status = 'active')
                    ORDER BY g.id
                    LIMIT %s OFFSET %s
                    """,
                    (user["id"], user["id"], user["id"], user["id"], limit, offset),
                )
                from group_v15 import public_group
                return {"items": [public_group(g) for g in cursor.fetchall()], "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/groups/join", status_code=201)
def join_group(request: GroupJoin, http_request: Request, user=Depends(get_current_user)):
    from sessions import throttle
    throttle(http_request, prefix="invite")
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                from group_v15 import request_join
                return request_join(cursor, request.invite_code, user["id"])
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/groups/{group_id}")
def get_group(group_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                assert_group_member(cursor, group_id, user["id"])
                from group_v15 import public_group
                return public_group(require_row(fetch_one(cursor, "groups", {"id": group_id}), "Group not found"))
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/groups/{group_id}")
def update_group(group_id: int, request: GroupUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    if "name" in values:
        values["name"] = values["name"].strip()
        if not values["name"]:
            raise HTTPException(status_code=422, detail="Group name cannot be empty")
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                assert_group_admin(cursor, group_id, user["id"])
                row = update_row(cursor, "groups", values, {"id": group_id}, touch_updated_at=True) \
                    if values else fetch_one(cursor, "groups", {"id": group_id})
        return row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/groups/{group_id}")
def delete_group(group_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "groups", {"id": group_id, "created_by": user["id"]}):
                    raise HTTPException(status_code=404, detail="Group not found")
        return {"message": "Group deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/groups/{group_id}/members")
def get_group_members(
    group_id: int,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                assert_group_member(cursor, group_id, user["id"])
                cursor.execute(
                    "SELECT * FROM group_members WHERE group_id = %s ORDER BY id LIMIT %s OFFSET %s",
                    (group_id, limit, offset),
                )
                return {"items": cursor.fetchall(), "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/groups/{group_id}/members/{member_user_id}")
def update_group_member(
    group_id: int, member_user_id: int, request: MemberUpdate,
    user=Depends(get_current_user),
):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                from group_v15 import locked_group
                group = locked_group(cursor, group_id, user["id"], True)
                if member_user_id == group["created_by"]:
                    raise HTTPException(status_code=403, detail="Creator membership cannot be changed")
                if values.get("status") not in (None, "active"):
                    cursor.execute("DELETE FROM availability_shares WHERE group_id=%s AND user_id=%s", (group_id,member_user_id))
                row = update_row(
                    cursor, "group_members", values,
                    {"group_id": group_id, "user_id": member_user_id},
                ) if values else fetch_one(cursor, "group_members", {"group_id": group_id, "user_id": member_user_id})
                return require_row(row, "Group member not found")
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/groups/{group_id}/members/{member_user_id}")
def remove_group_member(group_id: int, member_user_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute("SELECT created_by FROM groups WHERE id = %s FOR UPDATE", (group_id,))
                group = cursor.fetchone()
                if group is None:
                    raise HTTPException(status_code=404, detail="Group not found")
                if member_user_id == group["created_by"]:
                    raise HTTPException(status_code=403, detail="Creator cannot leave or be removed")
                if user["id"] == member_user_id:
                    assert_group_member(cursor, group_id, user["id"])
                else:
                    assert_group_admin(cursor, group_id, user["id"])
                cursor.execute("DELETE FROM availability_shares WHERE group_id=%s AND user_id=%s", (group_id,member_user_id))
                cursor.execute("INSERT INTO group_join_requests(group_id,user_id,status) VALUES(%s,%s,'blocked') ON CONFLICT(group_id,user_id) DO UPDATE SET status='blocked',resolved_at=now()", (group_id,member_user_id))
                if not delete_row(cursor, "group_members", {"group_id": group_id, "user_id": member_user_id}):
                    raise HTTPException(status_code=404, detail="Group member not found")
        return {"message": "Group member removed"}
    except psycopg.Error as exc:
        database_http_error(exc)



@router.post("/groups/{group_id}/calendars", status_code=201)
def create_calendar(group_id: int, request: CalendarCreate, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                assert_group_admin(cursor, group_id, user["id"])
                return insert_row(
                    cursor, "group_calendars",
                    {"group_id": group_id, "owner_user_id": user["id"],
                     "name": request.name, "visibility": request.visibility},
                )
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/groups/{group_id}/calendars")
def get_calendars(
    group_id: int,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                assert_group_member(cursor, group_id, user["id"])
                return {"items": list_rows(cursor, "group_calendars", {"group_id": group_id},
                                           "id", limit, offset),
                        "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/calendars/{calendar_id}")
def update_calendar(calendar_id: int, request: CalendarUpdate, user=Depends(get_current_user)):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                calendar = fetch_one(cursor, "group_calendars", {"id": calendar_id})
                if calendar is None:
                    raise HTTPException(status_code=404, detail="Calendar not found")
                assert_group_admin(cursor, calendar["group_id"], user["id"])
                row = update_row(cursor, "group_calendars", values, {"id": calendar_id},
                                 touch_updated_at=True) if values else calendar
        return row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/calendars/{calendar_id}")
def delete_calendar(calendar_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                calendar = fetch_one(cursor, "group_calendars", {"id": calendar_id})
                if calendar is None:
                    raise HTTPException(status_code=404, detail="Calendar not found")
                assert_group_admin(cursor, calendar["group_id"], user["id"])
                delete_row(cursor, "group_calendars", {"id": calendar_id})
        return {"message": "Calendar deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/calendars/{calendar_id}/events")
def get_calendar_events(
    calendar_id: int,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                calendar = fetch_one(cursor, "group_calendars", {"id": calendar_id})
                if calendar is None:
                    raise HTTPException(status_code=404, detail="Calendar not found")
                assert_group_member(cursor, calendar["group_id"], user["id"])
                cursor.execute(
                    """
                    SELECT e.*
                    FROM calendar_events ce
                    JOIN events e ON e.id = ce.event_id
                    JOIN group_calendars gc ON gc.id = ce.calendar_id
                    JOIN groups g ON g.id = gc.group_id
                    LEFT JOIN group_members gm ON gm.group_id = gc.group_id AND gm.user_id = %s
                    WHERE ce.calendar_id = %s
                      AND (gm.status = 'active' OR g.created_by = %s)
                      AND (gc.visibility = 'members' OR gc.owner_user_id = %s
                           OR g.created_by = %s OR gm.role IN ('admin', 'owner'))
                    ORDER BY e.start_at NULLS LAST, e.id
                    LIMIT %s OFFSET %s
                    """,
                    (user["id"], calendar_id, user["id"], user["id"], user["id"], limit, offset),
                )
                return {"items": cursor.fetchall(), "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/calendars/{calendar_id}/events", status_code=201)
def add_calendar_event(
    calendar_id: int, request: CalendarEventCreate, user=Depends(get_current_user)
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                calendar = fetch_one(cursor, "group_calendars", {"id": calendar_id})
                if calendar is None:
                    raise HTTPException(status_code=404, detail="Calendar not found")
                assert_group_admin(cursor, calendar["group_id"], user["id"])
                if fetch_one(cursor, "events", {"id": request.event_id, "user_id": user["id"]}) is None:
                    raise HTTPException(status_code=404, detail="Owned event not found")
                return insert_row(
                    cursor, "calendar_events",
                    {"calendar_id": calendar_id, "event_id": request.event_id},
                )
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/calendars/{calendar_id}/events/{event_id}")
def remove_calendar_event(calendar_id: int, event_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                calendar = fetch_one(cursor, "group_calendars", {"id": calendar_id})
                if calendar is None:
                    raise HTTPException(status_code=404, detail="Calendar not found")
                assert_group_admin(cursor, calendar["group_id"], user["id"])
                if not delete_row(cursor, "calendar_events", {"calendar_id": calendar_id, "event_id": event_id}):
                    raise HTTPException(status_code=404, detail="Calendar event link not found")
        return {"message": "Event removed from calendar"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/event-change-proposals", status_code=201)
def create_event_proposal(request: EventProposalCreate, user=Depends(get_current_user)):
    if request.original_event_id is None:
        raise HTTPException(status_code=422, detail="original_event_id is required for a change proposal")
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                event = ensure_event_access(cursor, request.original_event_id, user["id"])
                if request.group_id is not None:
                    assert_group_member(cursor, request.group_id, user["id"])
                    assert_event_in_group(cursor, request.original_event_id, request.group_id)
                elif event["user_id"] != user["id"]:
                    raise HTTPException(status_code=403, detail="A group is required to propose changes to a shared event")
                values = request.model_dump(exclude_unset=True)
                values["user_id"] = user["id"]
                values["proposed_data_json"] = Jsonb(values.get("proposed_data_json", {}))
                return insert_row(cursor, "event_change_proposals", values)
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/event-change-proposals")
def get_event_proposals(
    status: str | None = None,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT DISTINCT p.*
                    FROM event_change_proposals p
                    LEFT JOIN groups g ON g.id = p.group_id
                    LEFT JOIN group_members gm
                      ON gm.group_id = p.group_id AND gm.user_id = %s AND gm.status = 'active'
                    WHERE (p.user_id = %s OR gm.user_id = %s OR g.created_by = %s)
                      AND (%s::text IS NULL OR p.status = %s)
                    ORDER BY p.created_at DESC, p.id
                    LIMIT %s OFFSET %s
                    """,
                    (user["id"], user["id"], user["id"], user["id"], status, status, limit, offset),
                )
                return {"items": cursor.fetchall(), "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/event-change-proposals/{proposal_id}/resolve")
def resolve_event_proposal(
    proposal_id: int, request: ProposalResolution, user=Depends(get_current_user)
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                proposal = fetch_one(cursor, "event_change_proposals", {"id": proposal_id}, for_update=True)
                if proposal is None:
                    raise HTTPException(status_code=404, detail="Proposal not found")
                if proposal["group_id"] is None:
                    raise HTTPException(status_code=403, detail="Only group proposals can be resolved")
                assert_group_admin(cursor, proposal["group_id"], user["id"])
                if proposal["status"] != "pending":
                    raise HTTPException(status_code=409, detail="Proposal has already been resolved")

                event = fetch_one(cursor, "events", {"id": proposal["original_event_id"]}, for_update=True)
                if event is None:
                    raise HTTPException(status_code=404, detail="Original event not found")
                assert_event_in_group(cursor, event["id"], proposal["group_id"])

                if request.status == "approved":
                    proposed = dict(proposal["proposed_data_json"] or {})
                    allowed = {
                        "title", "kind", "start_at", "end_at", "location", "rrule",
                        "description", "event_date", "status", "timezone",
                    }
                    unknown = set(proposed) - allowed
                    if unknown:
                        raise HTTPException(status_code=422, detail="proposed_data_json contains unsupported event fields")
                    if proposal["proposed_start_at"] is not None:
                        proposed["start_at"] = proposal["proposed_start_at"]
                    if proposal["proposed_end_at"] is not None:
                        proposed["end_at"] = proposal["proposed_end_at"]
                    if proposal["proposed_location"] is not None:
                        proposed["location"] = proposal["proposed_location"]
                    proposed_values = EventUpdate.model_validate(proposed).model_dump(exclude_unset=True)
                    before = dict(event)
                    merged = {**event, **proposed_values}
                    if (merged.get("start_at") is not None and merged.get("end_at") is not None
                            and merged["end_at"] <= merged["start_at"]):
                        raise HTTPException(status_code=422, detail="end_at must be after start_at")
                    if proposed_values:
                        event = update_row(
                            cursor, "events", proposed_values, {"id": event["id"]},
                            touch_updated_at=True,
                        )
                    cursor.execute(
                        """
                        INSERT INTO event_change_history
                            (event_id, changed_by, before_data_json, after_data_json, reason)
                        VALUES (%s, %s, %s, %s, %s)
                        RETURNING *
                        """,
                        (
                            event["id"], user["id"],
                            Jsonb(jsonable_encoder(before)),
                            Jsonb(jsonable_encoder(dict(event))),
                            proposal["reason"],
                        ),
                    )
                cursor.execute(
                    "UPDATE event_change_proposals SET status = %s, resolved_at = NOW() "
                    "WHERE id = %s RETURNING *",
                    (request.status, proposal_id),
                )
                return {"proposal": cursor.fetchone()}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/events/{event_id}/change-history")
def get_event_change_history(
    event_id: int,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                ensure_event_access(cursor, event_id, user["id"])
                cursor.execute(
                    "SELECT * FROM event_change_history WHERE event_id = %s "
                    "ORDER BY created_at DESC, id LIMIT %s OFFSET %s",
                    (event_id, limit, offset),
                )
                return {"items": cursor.fetchall(), "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)



@router.post("/shift-swap-requests", status_code=201)
def create_shift_swap(request: ShiftSwapCreate, user=Depends(get_current_user)):
    if request.target_user_id is None and request.group_id is None:
        raise HTTPException(status_code=422, detail="target_user_id or group_id is required")
    if request.target_user_id == user["id"]:
        raise HTTPException(status_code=422, detail="Cannot target your own account")
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if request.group_id is not None:
                    assert_group_member(cursor, request.group_id, user["id"])
                if request.target_user_id is not None:
                    cursor.execute(
                        "SELECT id FROM users WHERE id = %s AND is_active = TRUE",
                        (request.target_user_id,),
                    )
                    if cursor.fetchone() is None:
                        raise HTTPException(status_code=404, detail="Target user not found")
                    if request.group_id is not None:
                        assert_group_member(cursor, request.group_id, request.target_user_id)
                if request.original_event_id is not None:
                    event = ensure_event_access(cursor, request.original_event_id, user["id"])
                    if event["user_id"] != user["id"] and request.group_id is None:
                        raise HTTPException(status_code=403, detail="A group is required for a shared event")
                    if request.group_id is not None:
                        assert_event_in_group(cursor, request.original_event_id, request.group_id)
                if request.target_event_id is not None:
                    event = ensure_event_access(cursor, request.target_event_id, user["id"])
                    if request.target_user_id is not None and event["user_id"] != request.target_user_id:
                        raise HTTPException(status_code=422, detail="target_event_id is not owned by target_user_id")
                return insert_row(
                    cursor, "shift_swap_requests",
                    {**request.model_dump(exclude_unset=True), "requester_user_id": user["id"]},
                )
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/shift-swap-requests")
def get_shift_swaps(
    status: str | None = None,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT DISTINCT s.*
                    FROM shift_swap_requests s
                    LEFT JOIN groups g ON g.id = s.group_id
                    LEFT JOIN group_members gm
                      ON gm.group_id = s.group_id AND gm.user_id = %s AND gm.status = 'active'
                    WHERE (s.requester_user_id = %s OR s.target_user_id = %s
                           OR gm.user_id = %s OR g.created_by = %s)
                      AND (%s::text IS NULL OR s.status = %s)
                    ORDER BY s.created_at DESC, s.id
                    LIMIT %s OFFSET %s
                    """,
                    (user["id"], user["id"], user["id"], user["id"], user["id"], status, status, limit, offset),
                )
                return {"items": cursor.fetchall(), "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/shift-swap-requests/{request_id}/resolve")
def resolve_shift_swap(
    request_id: int, request: ShiftSwapResolution, user=Depends(get_current_user)
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                swap = fetch_one(cursor, "shift_swap_requests", {"id": request_id}, for_update=True)
                if swap is None:
                    raise HTTPException(status_code=404, detail="Shift swap request not found")
                if swap["target_user_id"] == user["id"]:
                    pass
                elif swap["group_id"] is not None:
                    assert_group_admin(cursor, swap["group_id"], user["id"])
                else:
                    raise HTTPException(status_code=403, detail="Only the target user can resolve this request")
                if swap["status"] != "pending":
                    raise HTTPException(status_code=409, detail="Request has already been resolved")
                cursor.execute(
                    "UPDATE shift_swap_requests SET status = %s, resolved_at = NOW() "
                    "WHERE id = %s RETURNING *",
                    (request.status, request_id),
                )
                return cursor.fetchone()
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/workplaces", status_code=201)
def create_workplace(request: WorkplaceCreate, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return insert_row(
                    cursor, "workplaces",
                    {"name": request.name, "address": request.address, "created_by": user["id"]},
                )
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/workplaces")
def get_workplaces(
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return {"items": list_rows(cursor, "workplaces", {"created_by": user["id"]},
                                           "id", limit, offset),
                        "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/workplaces/{workplace_id}")
def get_workplace(workplace_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                row = owned(cursor, "workplaces", workplace_id, user["id"], "created_by")
        return require_row(row, "Workplace not found")
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/workplaces/{workplace_id}")
def update_workplace(
    workplace_id: int, request: WorkplaceUpdate, user=Depends(get_current_user)
):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if owned(cursor, "workplaces", workplace_id, user["id"], "created_by") is None:
                    raise HTTPException(status_code=404, detail="Workplace not found")
                row = update_row(cursor, "workplaces", values,
                                 {"id": workplace_id, "created_by": user["id"]},
                                 touch_updated_at=False) if values else fetch_one(
                                     cursor, "workplaces", {"id": workplace_id, "created_by": user["id"]}
                                 )
        return row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/workplaces/{workplace_id}")
def delete_workplace(workplace_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "workplaces", {"id": workplace_id, "created_by": user["id"]}):
                    raise HTTPException(status_code=404, detail="Workplace not found")
        return {"message": "Workplace deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/planning-runs", status_code=201)
def create_planning_run(request: PlanningRunCreate, user=Depends(get_current_user)):
    values = request.model_dump(exclude_unset=True)
    values["user_id"] = user["id"]
    for column in ("input_snapshot_json", "result_json"):
        if column in values:
            values[column] = Jsonb(values[column])
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return insert_row(cursor, "planning_runs", values)
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/planning-runs")
def get_planning_runs(
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return {"items": list_rows(cursor, "planning_runs", {"user_id": user["id"]},
                                           "created_at", limit, offset),
                        "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/planning-runs/{run_id}")
def get_planning_run(run_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                return require_row(owned(cursor, "planning_runs", run_id, user["id"]), "Planning run not found")
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/planning-runs/{run_id}")
def update_planning_run(
    run_id: int, request: PlanningRunUpdate, user=Depends(get_current_user)
):
    values = model_values(request)
    for column in ("input_snapshot_json", "result_json"):
        if column in values and values[column] is not None:
            values[column] = Jsonb(values[column])
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                row = owned(cursor, "planning_runs", run_id, user["id"])
                if row is None:
                    raise HTTPException(status_code=404, detail="Planning run not found")
                merged = {**row, **values}
                if (merged.get("planning_horizon_start") and merged.get("planning_horizon_end")
                        and merged["planning_horizon_end"] <= merged["planning_horizon_start"]):
                    raise HTTPException(status_code=422, detail="planning_horizon_end must be after planning_horizon_start")
                for column in ("input_snapshot_json", "result_json"):
                    if column in values and values[column] is None:
                        raise HTTPException(status_code=422, detail=f"{column} cannot be null")
                return update_row(cursor, "planning_runs", values,
                                  {"id": run_id, "user_id": user["id"]}) if values else row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/planning-runs/{run_id}")
def delete_planning_run(run_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "planning_runs", {"id": run_id, "user_id": user["id"]}):
                    raise HTTPException(status_code=404, detail="Planning run not found")
        return {"message": "Planning run deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.post("/planning-runs/{run_id}/items", status_code=201)
def create_planning_item(
    run_id: int, request: PlanningItemCreate, user=Depends(get_current_user)
):
    values = request.model_dump(exclude_unset=True)
    values["planning_run_id"] = run_id
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if owned(cursor, "planning_runs", run_id, user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Planning run not found")
                if values.get("task_id") is not None and owned(
                    cursor, "tasks", values["task_id"], user["id"]
                ) is None:
                    raise HTTPException(status_code=404, detail="Task not found")
                return insert_row(cursor, "planning_items", values)
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/planning-runs/{run_id}/items")
def get_planning_items(
    run_id: int,
    limit: int = Query(default=50, ge=1, le=PAGE_LIMIT),
    offset: int = Query(default=0, ge=0),
    user=Depends(get_current_user),
):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if owned(cursor, "planning_runs", run_id, user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Planning run not found")
                return {"items": list_rows(cursor, "planning_items", {"planning_run_id": run_id},
                                           "id", limit, offset),
                        "limit": limit, "offset": offset}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.patch("/planning-items/{item_id}")
def update_planning_item(
    item_id: int, request: PlanningItemUpdate, user=Depends(get_current_user)
):
    values = model_values(request)
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                item = fetch_one(cursor, "planning_items", {"id": item_id})
                if item is None or owned(cursor, "planning_runs", item["planning_run_id"], user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Planning item not found")
                if values.get("task_id") is not None and owned(cursor, "tasks", values["task_id"], user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Task not found")
                merged = {**item, **values}
                if (merged.get("planned_start_at") and merged.get("planned_end_at")
                        and merged["planned_end_at"] <= merged["planned_start_at"]):
                    raise HTTPException(status_code=422, detail="planned_end_at must be after planned_start_at")
                row = update_row(cursor, "planning_items", values, {"id": item_id}) if values else item
        return row
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/planning-items/{item_id}")
def delete_planning_item(item_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                item = fetch_one(cursor, "planning_items", {"id": item_id})
                if item is None or owned(cursor, "planning_runs", item["planning_run_id"], user["id"]) is None:
                    raise HTTPException(status_code=404, detail="Planning item not found")
                delete_row(cursor, "planning_items", {"id": item_id})
        return {"message": "Planning item deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.get("/user-devices")
def get_user_devices(user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    "SELECT * FROM user_devices WHERE user_id = %s ORDER BY id",
                    (user["id"],),
                )
                return {"items": cursor.fetchall()}
    except psycopg.Error as exc:
        database_http_error(exc)


@router.put("/user-devices")
def upsert_user_device(request: DeviceUpsert, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                cursor.execute(
                    """
                    INSERT INTO user_devices
                        (user_id, device_id, platform, push_token, is_active, last_seen_at)
                    VALUES (%s, %s, %s, %s, %s, NOW())
                    ON CONFLICT (user_id, device_id) DO UPDATE
                    SET platform = EXCLUDED.platform,
                        push_token = EXCLUDED.push_token,
                        is_active = EXCLUDED.is_active,
                        last_seen_at = NOW()
                    RETURNING *
                    """,
                    (user["id"], request.device_id, request.platform, request.push_token, request.is_active),
                )
                return cursor.fetchone()
    except psycopg.Error as exc:
        database_http_error(exc)


@router.delete("/user-devices/{device_id}")
def delete_user_device(device_id: int, user=Depends(get_current_user)):
    try:
        with connect() as connection:
            with connection.cursor() as cursor:
                if not delete_row(cursor, "user_devices", {"id": device_id, "user_id": user["id"]}):
                    raise HTTPException(status_code=404, detail="Device not found")
        return {"message": "Device deleted"}
    except psycopg.Error as exc:
        database_http_error(exc)




