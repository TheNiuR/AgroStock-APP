"""Migraciones de esquema ligeras e idempotentes (PostgreSQL y SQLite)."""

import logging

from sqlalchemy import inspect, text
from sqlalchemy.ext.asyncio import AsyncEngine

logger = logging.getLogger("agrostock.migrations")

# (version, tabla, columna, DDL SQLite, DDL PostgreSQL)
_COLUMN_MIGRATIONS = [
    (
        "2026_01_usuario_estado_aprobacion",
        "usuario",
        "estado_aprobacion",
        "ALTER TABLE usuario ADD COLUMN estado_aprobacion VARCHAR(20) NOT NULL DEFAULT 'APROBADO'",
        "ALTER TABLE usuario ADD COLUMN IF NOT EXISTS estado_aprobacion VARCHAR(20) NOT NULL DEFAULT 'APROBADO'",
    ),
    (
        "2026_02_movimiento_id_bodega_destino",
        "movimiento",
        "id_bodega_destino",
        "ALTER TABLE movimiento ADD COLUMN id_bodega_destino INTEGER REFERENCES bodega(id_bodega)",
        "ALTER TABLE movimiento ADD COLUMN IF NOT EXISTS id_bodega_destino BIGINT REFERENCES bodega(id_bodega)",
    ),
]


def _apply_sync(conn) -> list[str]:
    dialect = conn.dialect.name
    conn.execute(
        text(
            "CREATE TABLE IF NOT EXISTS schema_migrations ("
            "version VARCHAR(60) PRIMARY KEY, "
            "applied_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP)"
        )
    )
    applied = {r[0] for r in conn.execute(text("SELECT version FROM schema_migrations"))}
    inspector = inspect(conn)
    done: list[str] = []
    for version, table, column, ddl_sqlite, ddl_pg in _COLUMN_MIGRATIONS:
        cols = {c["name"] for c in inspector.get_columns(table)}
        if column not in cols:
            conn.execute(text(ddl_sqlite if dialect == "sqlite" else ddl_pg))
            done.append(version)
            logger.info("Migración aplicada: %s", version)
        if version not in applied:
            conn.execute(
                text("INSERT INTO schema_migrations (version) VALUES (:v)"), {"v": version}
            )
    return done


async def run_schema_migrations(engine: AsyncEngine) -> list[str]:
    """Crea schema_migrations y agrega columnas faltantes. Idempotente."""
    async with engine.begin() as conn:
        return await conn.run_sync(_apply_sync)
