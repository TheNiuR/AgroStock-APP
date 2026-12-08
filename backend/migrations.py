"""Migraciones de esquema ligeras e idempotentes (PostgreSQL y SQLite)."""

import logging
import re

from sqlalchemy import inspect, text
from sqlalchemy.ext.asyncio import AsyncEngine

logger = logging.getLogger("agrostock.migrations")

_SAFE_IDENT_RE = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")

_V005_CHECK_TRASPASO = "2026_05_v005_movimiento_check_traspaso"
_V005_CHECK_AJUSTE_ZERO = "2026_05_v005_movimiento_check_ajuste_zero"

_CANONICAL_TIPO_CHECK = (
    "tipo_operacion IN ('INGRESO', 'EGRESO', 'AJUSTE', 'TRASPASO')"
)
_CANONICAL_CANTIDAD_CHECK = (
    "(cantidad > 0) OR (tipo_operacion = 'AJUSTE' AND cantidad >= 0)"
)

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
    # v003: Campos FEFO, precio referencia y resguardo lechero en producto
    (
        "2026_03_v003_producto_precio_referencia",
        "producto",
        "precio_referencia",
        "ALTER TABLE producto ADD COLUMN precio_referencia NUMERIC(14,2) NOT NULL DEFAULT 0",
        "ALTER TABLE producto ADD COLUMN IF NOT EXISTS precio_referencia NUMERIC(14,2) NOT NULL DEFAULT 0",
    ),
    (
        "2026_03_v003_producto_lote",
        "producto",
        "lote",
        "ALTER TABLE producto ADD COLUMN lote VARCHAR(60)",
        "ALTER TABLE producto ADD COLUMN IF NOT EXISTS lote VARCHAR(60)",
    ),
    (
        "2026_03_v003_producto_fecha_vencimiento",
        "producto",
        "fecha_vencimiento",
        "ALTER TABLE producto ADD COLUMN fecha_vencimiento VARCHAR(20)",
        "ALTER TABLE producto ADD COLUMN IF NOT EXISTS fecha_vencimiento VARCHAR(20)",
    ),
    (
        "2026_03_v003_producto_dias_resguardo_leche",
        "producto",
        "dias_resguardo_leche",
        "ALTER TABLE producto ADD COLUMN dias_resguardo_leche INTEGER NOT NULL DEFAULT 0",
        "ALTER TABLE producto ADD COLUMN IF NOT EXISTS dias_resguardo_leche INTEGER NOT NULL DEFAULT 0",
    ),
    # v004: Campos de trazabilidad animal (raza y lote_sector)
    (
        "2026_04_v004_animal_raza",
        "animal",
        "raza",
        "ALTER TABLE animal ADD COLUMN raza VARCHAR(80)",
        "ALTER TABLE animal ADD COLUMN IF NOT EXISTS raza VARCHAR(80)",
    ),
    (
        "2026_04_v004_animal_lote_sector",
        "animal",
        "lote_sector",
        "ALTER TABLE animal ADD COLUMN lote_sector VARCHAR(120)",
        "ALTER TABLE animal ADD COLUMN IF NOT EXISTS lote_sector VARCHAR(120)",
    ),
]


def _record_migration(conn, applied: set[str], version: str) -> None:
    if version not in applied:
        conn.execute(
            text("INSERT INTO schema_migrations (version) VALUES (:v)"),
            {"v": version},
        )
        applied.add(version)


def _quote_safe_ident(name: str) -> str:
    if not _SAFE_IDENT_RE.fullmatch(name):
        raise ValueError(f"Identificador SQL inválido en migración: {name!r}")
    return f'"{name}"'


def _migrate_movimiento_checks_postgres(conn, applied: set[str]) -> list[str]:
    """Actualiza CHECK constraints legadas en movimiento (TRASPASO y AJUSTE=0) en PostgreSQL."""
    done: list[str] = []
    rows = conn.execute(
        text(
            "SELECT conname, pg_get_constraintdef(oid) "
            "FROM pg_constraint "
            "WHERE conrelid = 'movimiento'::regclass AND contype = 'c'"
        )
    ).fetchall()

    tipo_constraints: list[tuple[str, str]] = []
    qty_constraints: list[tuple[str, str]] = []
    for conname, condef in rows:
        name_l = str(conname).lower()
        def_l = str(condef).lower()
        if name_l in ("ck_movimiento_tipo", "movimiento_tipo_operacion_check") or (
            "tipo_operacion" in def_l and "cantidad" not in def_l
        ):
            tipo_constraints.append((str(conname), str(condef)))
        elif name_l in ("ck_movimiento_cantidad_pos", "movimiento_cantidad_check") or (
            "cantidad" in def_l
        ):
            qty_constraints.append((str(conname), str(condef)))

    needs_traspaso = (not tipo_constraints) or any(
        "traspaso" not in condef.lower() for _, condef in tipo_constraints
    )
    if needs_traspaso:
        for conname, _ in tipo_constraints:
            conn.execute(
                text(
                    f"ALTER TABLE movimiento DROP CONSTRAINT IF EXISTS {_quote_safe_ident(conname)}"
                )
            )
        conn.execute(
            text(
                f"ALTER TABLE movimiento ADD CONSTRAINT ck_movimiento_tipo "
                f"CHECK ({_CANONICAL_TIPO_CHECK})"
            )
        )
        done.append(_V005_CHECK_TRASPASO)
        logger.info("Migración aplicada: %s", _V005_CHECK_TRASPASO)
    _record_migration(conn, applied, _V005_CHECK_TRASPASO)

    needs_ajuste_zero = (not qty_constraints) or any(
        ("ajuste" not in condef.lower()) or (">=" not in condef)
        for _, condef in qty_constraints
    )
    if needs_ajuste_zero:
        for conname, _ in qty_constraints:
            conn.execute(
                text(
                    f"ALTER TABLE movimiento DROP CONSTRAINT IF EXISTS {_quote_safe_ident(conname)}"
                )
            )
        conn.execute(
            text(
                f"ALTER TABLE movimiento ADD CONSTRAINT ck_movimiento_cantidad_pos "
                f"CHECK ({_CANONICAL_CANTIDAD_CHECK})"
            )
        )
        done.append(_V005_CHECK_AJUSTE_ZERO)
        logger.info("Migración aplicada: %s", _V005_CHECK_AJUSTE_ZERO)
    _record_migration(conn, applied, _V005_CHECK_AJUSTE_ZERO)

    return done


def _migrate_movimiento_checks_sqlite(conn, applied: set[str]) -> list[str]:
    """Reconstruye movimiento en SQLite si conserva CHECK constraints pre-TRASPASO / pre-AJUSTE=0."""
    done: list[str] = []
    row = conn.execute(
        text(
            "SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'movimiento'"
        )
    ).fetchone()
    ddl_l = (row[0] if row and row[0] else "").lower()

    needs_traspaso = "tipo_operacion" in ddl_l and "traspaso" not in ddl_l
    needs_ajuste_zero = "cantidad" in ddl_l and not (
        "ajuste" in ddl_l and ">=" in ddl_l
    )

    if needs_traspaso or needs_ajuste_zero:
        existing_cols = [
            str(r[1])
            for r in conn.execute(text("PRAGMA table_info(movimiento)")).fetchall()
        ]
        existing_indexes = [
            str(r[0])
            for r in conn.execute(
                text(
                    "SELECT sql FROM sqlite_master "
                    "WHERE type = 'index' AND tbl_name = 'movimiento' AND sql IS NOT NULL"
                )
            ).fetchall()
        ]

        conn.execute(text("DROP TABLE IF EXISTS movimiento__v005_new"))
        conn.execute(
            text(
                "CREATE TABLE movimiento__v005_new ("
                "id_movimiento VARCHAR(36) NOT NULL PRIMARY KEY, "
                "id_transaccion_local VARCHAR(36) NOT NULL UNIQUE, "
                "id_usuario VARCHAR(36) NOT NULL REFERENCES usuario (id_usuario), "
                "id_producto INTEGER NOT NULL REFERENCES producto (id_producto), "
                "id_animal VARCHAR(36) REFERENCES animal (id_animal), "
                "id_proveedor INTEGER REFERENCES proveedor (id_proveedor), "
                "id_bodega_destino INTEGER REFERENCES bodega (id_bodega), "
                "tipo_operacion VARCHAR(12) NOT NULL, "
                "cantidad NUMERIC(14, 3) NOT NULL, "
                "requiere_diio BOOLEAN NOT NULL DEFAULT 0, "
                "documento_referencia VARCHAR(100), "
                "observacion TEXT, "
                "fecha_hora_cliente DATETIME, "
                "recibido_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, "
                "estado_sincronizacion VARCHAR(16) NOT NULL DEFAULT 'PROCESADO', "
                f"CONSTRAINT ck_movimiento_tipo CHECK ({_CANONICAL_TIPO_CHECK}), "
                f"CONSTRAINT ck_movimiento_cantidad_pos CHECK ({_CANONICAL_CANTIDAD_CHECK}), "
                "CONSTRAINT ck_movimiento_estado_sync CHECK ("
                "estado_sincronizacion IN ('RECIBIDO', 'PROCESADO', 'RECHAZADO')), "
                "CONSTRAINT ck_movimiento_diio CHECK ("
                "NOT requiere_diio OR id_animal IS NOT NULL)"
                ")"
            )
        )

        new_cols = {
            str(r[1])
            for r in conn.execute(
                text("PRAGMA table_info(movimiento__v005_new)")
            ).fetchall()
        }
        common_cols = [c for c in existing_cols if c in new_cols]
        col_list = ", ".join(_quote_safe_ident(c) for c in common_cols)
        conn.execute(
            text(
                f"INSERT INTO movimiento__v005_new ({col_list}) "
                f"SELECT {col_list} FROM movimiento"
            )
        )
        conn.execute(text("DROP TABLE movimiento"))
        conn.execute(text("ALTER TABLE movimiento__v005_new RENAME TO movimiento"))

        # Restaurar índices existentes y garantizar índices canónicos
        for idx_sql in existing_indexes:
            conn.execute(text(idx_sql))
        conn.execute(
            text(
                "CREATE INDEX IF NOT EXISTS idx_movimiento_fecha "
                "ON movimiento (recibido_en)"
            )
        )
        conn.execute(
            text(
                "CREATE INDEX IF NOT EXISTS idx_movimiento_producto_fecha "
                "ON movimiento (id_producto, recibido_en)"
            )
        )
        conn.execute(
            text(
                "CREATE INDEX IF NOT EXISTS idx_movimiento_usuario_fecha "
                "ON movimiento (id_usuario, recibido_en)"
            )
        )

        if needs_traspaso:
            done.append(_V005_CHECK_TRASPASO)
            logger.info("Migración aplicada (SQLite): %s", _V005_CHECK_TRASPASO)
        if needs_ajuste_zero:
            done.append(_V005_CHECK_AJUSTE_ZERO)
            logger.info("Migración aplicada (SQLite): %s", _V005_CHECK_AJUSTE_ZERO)

    _record_migration(conn, applied, _V005_CHECK_TRASPASO)
    _record_migration(conn, applied, _V005_CHECK_AJUSTE_ZERO)
    return done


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
        if not inspector.has_table(table):
            continue
        cols = {c["name"] for c in inspector.get_columns(table)}
        if column not in cols:
            conn.execute(text(ddl_sqlite if dialect == "sqlite" else ddl_pg))
            done.append(version)
            logger.info("Migración aplicada: %s", version)
        _record_migration(conn, applied, version)

    if inspector.has_table("movimiento"):
        if dialect == "postgresql":
            done.extend(_migrate_movimiento_checks_postgres(conn, applied))
        elif dialect == "sqlite":
            done.extend(_migrate_movimiento_checks_sqlite(conn, applied))

    return done


async def run_schema_migrations(engine: AsyncEngine) -> list[str]:
    """Crea schema_migrations, agrega columnas faltantes y actualiza CHECK constraints. Idempotente."""
    async with engine.begin() as conn:
        return await conn.run_sync(_apply_sync)
