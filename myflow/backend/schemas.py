from datetime import datetime, date
from typing import Annotated, Any

from pydantic import AfterValidator, BaseModel, ConfigDict, EmailStr, Field, model_validator


def require_aware(value: datetime) -> datetime:
    if value.tzinfo is None or value.utcoffset() is None:
        raise ValueError("A timezone offset is required for this timestamp")
    return value


def require_naive(value: datetime) -> datetime:
    if value.tzinfo is not None and value.utcoffset() is not None:
        raise ValueError("This timestamp must not include a timezone offset")
    return value


AwareDateTime = Annotated[datetime, AfterValidator(require_aware)]
LocalDateTime = Annotated[datetime, AfterValidator(require_naive)]


class InputModel(BaseModel):
    model_config = ConfigDict(extra="forbid")


class RegisterRequest(InputModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=256)
    full_name: str = Field(min_length=1)


class LoginRequest(InputModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=256)


class ProfileUpdate(InputModel):
    role_type: str | None = None
    school_or_workplace: str | None = None
    campus_code: str | None = None
    avatar_url: str | None = None
    student_id: str | None = None
    school_name: str | None = None
    major: str | None = None
    timezone: str | None = None


class UserUpdate(InputModel):
    full_name: str = Field(min_length=1)


class SettingsUpdate(InputModel):
    theme_mode: str | None = None
    font_scale: float | None = None
    notifications_enabled: bool | None = None
    default_reminder_minutes: int | None = None
    week_start_day: int | None = None


class TaskCreate(InputModel):
    title: str = Field(min_length=1)
    due_at: LocalDateTime | None = None
    estimate_min: int | None = None
    status: str | None = None
    description: str | None = None
    priority: int | None = None
    estimated_minutes: int | None = None
    actual_minutes: int | None = None
    start_at: AwareDateTime | None = None
    deadline: AwareDateTime | None = None
    completed_at: AwareDateTime | None = None


class TaskUpdate(InputModel):
    title: str | None = Field(default=None, min_length=1)
    due_at: LocalDateTime | None = None
    estimate_min: int | None = None
    status: str | None = None
    description: str | None = None
    priority: int | None = None
    estimated_minutes: int | None = None
    actual_minutes: int | None = None
    start_at: AwareDateTime | None = None
    deadline: AwareDateTime | None = None
    completed_at: AwareDateTime | None = None


class StatusUpdate(InputModel):
    status: str = Field(min_length=1)


class EventCreate(InputModel):
    title: str = Field(min_length=1)
    kind: str | None = None
    start_at: LocalDateTime | None = None
    end_at: LocalDateTime | None = None
    location: str | None = None
    rrule: str | None = None
    description: str | None = None
    event_date: LocalDateTime | None = None
    status: str | None = None
    timezone: str | None = None

    @model_validator(mode="after")
    def validate_interval(self):
        if self.start_at and self.end_at and self.end_at <= self.start_at:
            raise ValueError("end_at must be after start_at")
        return self


class EventUpdate(InputModel):
    title: str | None = Field(default=None, min_length=1)
    kind: str | None = None
    start_at: LocalDateTime | None = None
    end_at: LocalDateTime | None = None
    location: str | None = None
    rrule: str | None = None
    description: str | None = None
    event_date: LocalDateTime | None = None
    status: str | None = None
    timezone: str | None = None

    @model_validator(mode="after")
    def validate_interval(self):
        if self.start_at and self.end_at and self.end_at <= self.start_at:
            raise ValueError("end_at must be after start_at")
        return self


class TimeLogCreate(InputModel):
    task_id: int
    started_at: AwareDateTime
    ended_at: AwareDateTime | None = None
    duration_seconds: int = Field(default=0, ge=0)
    note: str | None = None

    @model_validator(mode="after")
    def validate_interval(self):
        if self.ended_at and self.ended_at < self.started_at:
            raise ValueError("ended_at must not be before started_at")
        return self


class TimeLogUpdate(InputModel):
    started_at: AwareDateTime | None = None
    ended_at: AwareDateTime | None = None
    duration_seconds: int | None = Field(default=None, ge=0)
    note: str | None = None


class ReminderCreate(InputModel):
    event_id: int | None = None
    task_id: int | None = None
    remind_at: AwareDateTime
    offset_minutes: int | None = None
    channel: str = Field(default="push", min_length=1)
    status: str = Field(default="pending", min_length=1)

    @model_validator(mode="after")
    def exactly_one_target(self):
        if (self.event_id is None) == (self.task_id is None):
            raise ValueError("Provide exactly one of event_id or task_id")
        return self


class ReminderUpdate(InputModel):
    remind_at: AwareDateTime | None = None
    offset_minutes: int | None = None
    channel: str | None = None
    status: str | None = None


class GroupCreate(InputModel):
    name: str = Field(min_length=1)
    description: str | None = None


class GroupUpdate(InputModel):
    name: str | None = Field(default=None, min_length=1)
    description: str | None = None


class GroupJoin(InputModel):
    invite_code: str = Field(min_length=1)


class MemberUpdate(InputModel):
    role: str | None = None
    status: str | None = None


class CalendarCreate(InputModel):
    name: str = Field(min_length=1)
    visibility: str = Field(default="members", min_length=1)


class CalendarUpdate(InputModel):
    name: str | None = Field(default=None, min_length=1)
    visibility: str | None = None


class CalendarEventCreate(InputModel):
    event_id: int


class EventProposalCreate(InputModel):
    group_id: int | None = None
    original_event_id: int | None = None
    proposed_start_at: AwareDateTime | None = None
    proposed_end_at: AwareDateTime | None = None
    proposed_location: str | None = None
    proposed_data_json: dict[str, Any] = Field(default_factory=dict)
    reason: str | None = None

    @model_validator(mode="after")
    def validate_interval(self):
        if self.proposed_start_at and self.proposed_end_at and self.proposed_end_at <= self.proposed_start_at:
            raise ValueError("proposed_end_at must be after proposed_start_at")
        allowed = {
            "title", "kind", "start_at", "end_at", "location", "rrule",
            "description", "event_date", "status", "timezone",
        }
        if set(self.proposed_data_json) - allowed:
            raise ValueError("proposed_data_json contains unsupported event fields")
        if self.proposed_data_json:
            EventUpdate.model_validate(self.proposed_data_json)
        return self


class ProposalResolution(InputModel):
    status: str = Field(pattern="^(approved|rejected)$")


class ShiftSwapCreate(InputModel):
    target_user_id: int | None = None
    original_event_id: int | None = None
    target_event_id: int | None = None
    group_id: int | None = None
    message: str | None = None


class ShiftSwapResolution(InputModel):
    status: str = Field(pattern="^(approved|rejected)$")


class WorkplaceCreate(InputModel):
    name: str = Field(min_length=1)
    address: str | None = None


class WorkplaceUpdate(InputModel):
    name: str | None = Field(default=None, min_length=1)
    address: str | None = None


class PlanningRunCreate(InputModel):
    planning_date: date
    planning_horizon_start: AwareDateTime | None = None
    planning_horizon_end: AwareDateTime | None = None
    algorithm: str | None = None
    input_snapshot_json: dict[str, Any] = Field(default_factory=dict)
    result_json: dict[str, Any] = Field(default_factory=dict)
    status: str = Field(default="completed", min_length=1)

    @model_validator(mode="after")
    def validate_interval(self):
        if (
            self.planning_horizon_start
            and self.planning_horizon_end
            and self.planning_horizon_end <= self.planning_horizon_start
        ):
            raise ValueError("planning_horizon_end must be after planning_horizon_start")
        return self


class PlanningRunUpdate(InputModel):
    planning_horizon_start: AwareDateTime | None = None
    planning_horizon_end: AwareDateTime | None = None
    algorithm: str | None = None
    input_snapshot_json: dict[str, Any] | None = None
    result_json: dict[str, Any] | None = None
    status: str | None = None


class PlanningItemCreate(InputModel):
    task_id: int | None = None
    planned_start_at: AwareDateTime | None = None
    planned_end_at: AwareDateTime | None = None
    priority_score: float | None = None
    sequence_no: int | None = None
    status: str = Field(default="planned", min_length=1)

    @model_validator(mode="after")
    def validate_interval(self):
        if self.planned_start_at and self.planned_end_at and self.planned_end_at <= self.planned_start_at:
            raise ValueError("planned_end_at must be after planned_start_at")
        return self


class PlanningItemUpdate(InputModel):
    task_id: int | None = None
    planned_start_at: AwareDateTime | None = None
    planned_end_at: AwareDateTime | None = None
    priority_score: float | None = None
    sequence_no: int | None = None
    status: str | None = None

    @model_validator(mode="after")
    def validate_interval(self):
        if self.planned_start_at and self.planned_end_at and self.planned_end_at <= self.planned_start_at:
            raise ValueError("planned_end_at must be after planned_start_at")
        return self


class DeviceUpsert(InputModel):
    device_id: str = Field(min_length=1)
    platform: str = Field(min_length=1)
    push_token: str | None = None
    is_active: bool = True

