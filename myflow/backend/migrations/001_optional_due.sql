-- Additive migration; keeps every legacy row and identifier.
ALTER TABLE tasks ALTER COLUMN due_at DROP NOT NULL;
CREATE INDEX myflow_tasks_owner_due_id ON tasks(user_id, due_at, id);
