import os

import psycopg
from fastapi import HTTPException
from psycopg import sql
from psycopg.rows import dict_row


def database_url() -> str:
    value = os.getenv("DATABASE_URL")
    if not value:
        raise HTTPException(status_code=500, detail="DATABASE_URL is not configured")
    return value


def connect():
    return psycopg.connect(
        database_url(),
        connect_timeout=10,
        row_factory=dict_row,
        options=psycopg.conninfo.conninfo_to_dict(database_url()).get("options", "") + " -c timezone=UTC",
    )


def insert_row(cursor, table: str, values: dict):
    columns = list(values)
    query = sql.SQL("INSERT INTO {} ({}) VALUES ({}) RETURNING *").format(
        sql.Identifier(table),
        sql.SQL(", ").join(map(sql.Identifier, columns)),
        sql.SQL(", ").join(sql.Placeholder() for _ in columns),
    )
    cursor.execute(query, [values[column] for column in columns])
    return cursor.fetchone()


def update_row(cursor, table: str, values: dict, where: dict, *, touch_updated_at: bool = False):
    if not values:
        return None
    set_columns = list(values)
    where_columns = list(where)
    assignments = sql.SQL(", ").join(
        sql.SQL("{} = {}").format(sql.Identifier(column), sql.Placeholder())
        for column in set_columns
    )
    if touch_updated_at:
        assignments += sql.SQL(", updated_at = NOW()")
    query = sql.SQL("UPDATE {} SET {} WHERE {} RETURNING *").format(
        sql.Identifier(table),
        assignments,
        sql.SQL(" AND ").join(
            sql.SQL("{} = {}").format(sql.Identifier(column), sql.Placeholder())
            for column in where_columns
        ),
    )
    cursor.execute(
        query,
        [values[column] for column in set_columns]
        + [where[column] for column in where_columns],
    )
    return cursor.fetchone()


def fetch_one(cursor, table: str, where: dict, *, for_update: bool = False):
    where_columns = list(where)
    query = sql.SQL("SELECT * FROM {} WHERE {}{}").format(
        sql.Identifier(table),
        sql.SQL(" AND ").join(
            sql.SQL("{} = {}").format(sql.Identifier(column), sql.Placeholder())
            for column in where_columns
        ),
        sql.SQL(" FOR UPDATE") if for_update else sql.SQL(""),
    )
    cursor.execute(query, [where[column] for column in where_columns])
    return cursor.fetchone()


def delete_row(cursor, table: str, where: dict) -> bool:
    where_columns = list(where)
    query = sql.SQL("DELETE FROM {} WHERE {} RETURNING 1").format(
        sql.Identifier(table),
        sql.SQL(" AND ").join(
            sql.SQL("{} = {}").format(sql.Identifier(column), sql.Placeholder())
            for column in where_columns
        ),
    )
    cursor.execute(query, [where[column] for column in where_columns])
    return cursor.fetchone() is not None


def list_rows(cursor, table: str, where: dict, order_by: str, limit: int, offset: int):
    where_columns = list(where)
    where_sql = (
        sql.SQL(" WHERE ")
        + sql.SQL(" AND ").join(
            sql.SQL("{} = {}").format(sql.Identifier(column), sql.Placeholder())
            for column in where_columns
        )
        if where_columns
        else sql.SQL("")
    )
    query = (
        sql.SQL("SELECT * FROM {}").format(sql.Identifier(table))
        + where_sql
        + sql.SQL(" ORDER BY {} NULLS LAST, id LIMIT {} OFFSET {}").format(
            sql.Identifier(order_by), sql.Placeholder(), sql.Placeholder()
        )
    )
    cursor.execute(query, [where[column] for column in where_columns] + [limit, offset])
    return cursor.fetchall()


def database_http_error(exc: Exception):
    if isinstance(exc, psycopg.errors.UniqueViolation):
        raise HTTPException(status_code=409, detail="A record with these values already exists")
    if isinstance(exc, psycopg.errors.ForeignKeyViolation):
        raise HTTPException(status_code=422, detail="A referenced record does not exist or cannot be removed")
    if isinstance(exc, (psycopg.errors.CheckViolation, psycopg.errors.NotNullViolation, psycopg.errors.InvalidTextRepresentation)):
        raise HTTPException(status_code=422, detail="Request violates a database constraint")
    if isinstance(exc, psycopg.Error):
        raise HTTPException(status_code=503, detail="Database operation failed")
    raise exc

