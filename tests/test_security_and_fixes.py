import uuid

import pytest
from fastapi.middleware.cors import CORSMiddleware

from backend import rate_limit, supabase_mirror
from backend.app import create_app
from backend.config import Settings, get_settings
from backend.database import get_engine
from backend.migrations import (
    _V005_CHECK_AJUSTE_ZERO,
    _V005_CHECK_TRASPASO,
    _migrate_movimiento_checks_postgres,
    run_schema_migrations,
)
from backend.models import Usuario
from sqlalchemy import text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.ext.asyncio import create_async_engine
from tests.test_agrostock import auth_headers, login_as


async def _create_isolated_product(client, admin_headers, *, stock_actual: float = 50.0) -> dict:
    """Crea un producto dedicado para no alterar el catálogo sembrado de otros tests."""
    sku = f"TST-{uuid.uuid4().hex[:8].upper()}"
    resp = await client.post(
        "/api/v1/insumos",
        headers=admin_headers,
        json={
            "id_bodega": 1,
            "id_categoria": 1,
            "codigo_sku": sku,
            "descripcion": f"Insumo Prueba {sku}",
            "stock_actual": stock_actual,
            "stock_minimo": 5.0,
            "unidad_medida": "kg",
        },
    )
    assert resp.status_code == 201, resp.text
    return resp.json()


@pytest.mark.asyncio
async def test_traspaso_bodega_asistente_y_rbac_operario(client):
    tok_admin = await login_as(client, "151112223")
    prod = await _create_isolated_product(
        client, auth_headers(tok_admin["access_token"]), stock_actual=60.0
    )
    prod_id = prod["id_producto"]
    stock_inicial = prod["stock_actual"]

    # OPERARIO no tiene permiso para traspasar bodega -> 403
    tok_oper = await login_as(client, "14821903K")
    r_forbidden = await client.post(
        "/api/v1/movimientos",
        headers=auth_headers(tok_oper["access_token"]),
        json={
            "id_transaccion_local": str(uuid.uuid4()),
            "id_producto": prod_id,
            "tipo_operacion": "TRASPASO",
            "cantidad": 1.0,
            "bodega_destino": "Bodega de Fertilizantes",
        },
    )
    assert r_forbidden.status_code == 403

    # ASISTENTE_BODEGA sí puede traspasar -> cambia bodega, stock_actual intacto
    tok_asist = await login_as(client, "162223334")
    r_ok = await client.post(
        "/api/v1/movimientos",
        headers=auth_headers(tok_asist["access_token"]),
        json={
            "id_transaccion_local": str(uuid.uuid4()),
            "id_producto": prod_id,
            "tipo_operacion": "TRASPASO",
            "cantidad": 1.0,
            "bodega_destino": "Bodega de Fertilizantes",
        },
    )
    assert r_ok.status_code == 201, r_ok.text
    assert r_ok.json()["estado"] == "PROCESADO"

    ins_after = (
        await client.get(
            f"/api/v1/insumos/{prod_id}",
            headers=auth_headers(tok_asist["access_token"]),
        )
    ).json()
    assert ins_after["bodega"] == "Bodega de Fertilizantes"
    assert ins_after["stock_actual"] == pytest.approx(stock_inicial)


@pytest.mark.asyncio
async def test_ajuste_cantidad_cero_permitido_y_egreso_cero_rechazado(client):
    tok_admin = await login_as(client, "151112223")
    hdrs = auth_headers(tok_admin["access_token"])
    prod = await _create_isolated_product(client, hdrs, stock_actual=35.0)
    prod_id = prod["id_producto"]

    # EGRESO con cantidad=0 sigue rechazado con 422
    r_egreso_zero = await client.post(
        "/api/v1/movimientos",
        headers=hdrs,
        json={
            "id_transaccion_local": str(uuid.uuid4()),
            "id_producto": prod_id,
            "tipo_operacion": "EGRESO",
            "cantidad": 0,
        },
    )
    assert r_egreso_zero.status_code == 422

    # AJUSTE con cantidad=0 permitido (201) y deja stock_actual en 0.0
    r_ajuste_zero = await client.post(
        "/api/v1/movimientos",
        headers=hdrs,
        json={
            "id_transaccion_local": str(uuid.uuid4()),
            "id_producto": prod_id,
            "tipo_operacion": "AJUSTE",
            "cantidad": 0,
            "observacion": "Conteo físico en cero",
        },
    )
    assert r_ajuste_zero.status_code == 201, r_ajuste_zero.text

    ins_after = (await client.get(f"/api/v1/insumos/{prod_id}", headers=hdrs)).json()
    assert ins_after["stock_actual"] == pytest.approx(0.0)


@pytest.mark.asyncio
async def test_flujo_registro_pendiente_y_aprobacion_admin(client):
    rut_nuevo = f"19{uuid.uuid4().int % 10000000:07d}"
    pin_nuevo = "654321"

    # 1. Solicitud de registro queda PENDIENTE
    r_reg = await client.post(
        "/api/v1/auth/register-request",
        json={
            "identificador": rut_nuevo,
            "nombre_completo": "Operario Pendiente Prueba",
            "pin": pin_nuevo,
            "nombre_rol": "OPERARIO",
        },
    )
    assert r_reg.status_code == 201, r_reg.text
    reg_data = r_reg.json()
    assert reg_data["estado_aprobacion"] == "PENDIENTE"
    user_id = reg_data["id_usuario"]

    # 2. Login mientras PENDIENTE -> 403
    r_login_pending = await client.post(
        "/api/v1/auth/login",
        json={"rut": rut_nuevo, "pin": pin_nuevo},
    )
    assert r_login_pending.status_code == 403

    # 3. Admin lo ve en GET /api/v1/admin/usuarios/pendientes
    tok_admin = await login_as(client, "151112223")
    admin_hdrs = auth_headers(tok_admin["access_token"])

    r_pend = await client.get("/api/v1/admin/usuarios/pendientes", headers=admin_hdrs)
    assert r_pend.status_code == 200, r_pend.text
    pend_ids = [u["id_usuario"] for u in r_pend.json()]
    assert user_id in pend_ids

    # 4. Admin aprueba con {"aprobar": true}
    r_approve = await client.post(
        f"/api/v1/admin/usuarios/{user_id}/aprobar",
        headers=admin_hdrs,
        json={"aprobar": True},
    )
    assert r_approve.status_code == 200, r_approve.text
    assert r_approve.json()["estado_aprobacion"] == "APROBADO"
    assert r_approve.json()["activo"] is True

    # 5. Login posterior -> 200
    r_login_ok = await client.post(
        "/api/v1/auth/login",
        json={"rut": rut_nuevo, "pin": pin_nuevo},
    )
    assert r_login_ok.status_code == 200, r_login_ok.text
    assert "access_token" in r_login_ok.json()


@pytest.mark.asyncio
async def test_admin_reset_transacciones_confirm_y_flag_deshabilitado(client, monkeypatch):
    tok_admin = await login_as(client, "151112223")
    hdrs = auth_headers(tok_admin["access_token"])

    # Sin ?confirm=true -> 400
    r_no_confirm = await client.post("/api/v1/admin/reset-transacciones", headers=hdrs)
    assert r_no_confirm.status_code == 400

    # Con ALLOW_ADMIN_RESET=false -> 403
    try:
        monkeypatch.setenv("ALLOW_ADMIN_RESET", "false")
        get_settings.cache_clear()
        r_disabled = await client.post(
            "/api/v1/admin/reset-transacciones?confirm=true", headers=hdrs
        )
        assert r_disabled.status_code == 403
    finally:
        monkeypatch.undo()
        get_settings.cache_clear()


@pytest.mark.asyncio
async def test_rate_limit_login_por_ip_devuelve_429_con_retry_after(client, monkeypatch):
    rate_limit.reset()
    try:
        monkeypatch.setenv("RATE_LIMIT_ENABLED", "true")
        get_settings.cache_clear()

        # Límite en /api/v1/auth/login es 20 req / 60s; usar RUT inexistente evita lockout de usuarios reales
        for _ in range(20):
            r = await client.post(
                "/api/v1/auth/login",
                json={"rut": "998887776", "pin": "123456"},
            )
            assert r.status_code == 401

        r_limited = await client.post(
            "/api/v1/auth/login",
            json={"rut": "998887776", "pin": "123456"},
        )
        assert r_limited.status_code == 429
        assert "Retry-After" in r_limited.headers
        assert int(r_limited.headers["Retry-After"]) >= 1
    finally:
        monkeypatch.undo()
        get_settings.cache_clear()
        rate_limit.reset()


def test_jwt_secret_debil_en_produccion_lanza_runtime_error(monkeypatch):
    monkeypatch.setenv("ENV", "production")

    # Caso 1: prefijo dev-
    monkeypatch.setenv("JWT_SECRET_KEY", "dev-" + "x" * 40)
    with pytest.raises(RuntimeError):
        Settings()

    # Caso 2: longitud < 32
    monkeypatch.setenv("JWT_SECRET_KEY", "short-secret")
    with pytest.raises(RuntimeError):
        Settings()

    # Caso 3: ausente
    monkeypatch.delenv("JWT_SECRET_KEY", raising=False)
    with pytest.raises(RuntimeError):
        Settings()


def test_cors_wildcard_desactiva_allow_credentials(monkeypatch):
    try:
        monkeypatch.setenv("CORS_ORIGINS", "*")
        get_settings.cache_clear()
        app = create_app()
        cors_mw = [m for m in app.user_middleware if m.cls is CORSMiddleware]
        assert len(cors_mw) == 1
        assert cors_mw[0].kwargs["allow_origins"] == ["*"]
        assert cors_mw[0].kwargs["allow_credentials"] is False
    finally:
        monkeypatch.undo()
        get_settings.cache_clear()


def test_supabase_mirror_redacta_pin_hash():
    u = Usuario(
        id_usuario="user-1",
        id_rol=1,
        identificador="151112223",
        nombre_completo="Admin Test",
        pin_hash="$argon2id$v=19$m=65536,t=3,p=4$secrethash",
        activo=True,
        estado_aprobacion="APROBADO",
        failed_attempts=0,
    )
    serialized = supabase_mirror.serialize_usuario(u)
    assert serialized["pin_hash"] == "[REDACTED_IN_MIRROR]"
    assert "$argon2id$" not in str(serialized)


@pytest.mark.asyncio
async def test_ins_009_sembrado_en_bodega_sanitaria_y_medicamentos(client):
    tok = await login_as(client, "151112223")
    resp = await client.get("/api/v1/insumos", headers=auth_headers(tok["access_token"]))
    assert resp.status_code == 200
    items = resp.json()
    ins_009 = next((i for i in items if i["codigo"] == "INS-009"), None)
    assert ins_009 is not None
    assert ins_009["bodega"] == "Bodega Sanitaria y Medicamentos"


@pytest.mark.asyncio
async def test_run_schema_migrations_es_idempotente():
    engine = get_engine()
    first = await run_schema_migrations(engine)
    second = await run_schema_migrations(engine)
    assert first == []
    assert second == []


@pytest.mark.asyncio
async def test_traspaso_via_sync_batch_procesado_e_idempotente(client):
    tok_admin = await login_as(client, "151112223")
    prod = await _create_isolated_product(
        client, auth_headers(tok_admin["access_token"]), stock_actual=45.0
    )
    prod_id = prod["id_producto"]

    tok_asist = await login_as(client, "162223334")
    asist_hdrs = auth_headers(tok_asist["access_token"])
    tx_uuid = str(uuid.uuid4())
    batch_payload = {
        "transacciones": [
            {
                "id_transaccion_local": tx_uuid,
                "id_producto": prod_id,
                "tipo_operacion": "TRASPASO",
                "cantidad": 10.0,
                "bodega_destino": "Bodega de Fertilizantes",
                "observacion": "Traspaso regresion sync/batch",
            }
        ]
    }

    r1 = await client.post("/api/v1/sync/batch", headers=asist_hdrs, json=batch_payload)
    assert r1.status_code == 200, r1.text
    body1 = r1.json()
    assert body1["rechazados"] == []
    assert len(body1["procesados"]) == 1
    assert body1["procesados"][0]["estado"] == "PROCESADO"

    # Reenvío idempotente con el mismo UUID -> YA_PROCESADO sin error
    r2 = await client.post("/api/v1/sync/batch", headers=asist_hdrs, json=batch_payload)
    assert r2.status_code == 200, r2.text
    body2 = r2.json()
    assert body2["rechazados"] == []
    assert body2["procesados"][0]["estado"] == "YA_PROCESADO"

    ins_after = (await client.get(f"/api/v1/insumos/{prod_id}", headers=asist_hdrs)).json()
    assert ins_after["bodega"] == "Bodega de Fertilizantes"
    assert ins_after["stock_actual"] == pytest.approx(45.0)


@pytest.mark.asyncio
async def test_migracion_esquema_legado_sqlite_corrige_integrity_error_traspaso_y_ajuste_cero(
    tmp_path,
):
    """Regresión E-01: BD creada pre-ccce416 sin 'TRASPASO' ni 'AJUSTE=0' en CHECK constraints."""
    legacy_db = tmp_path / "legacy_pre_ccce416.db"
    engine = create_async_engine(f"sqlite+aiosqlite:///{legacy_db}", future=True)
    try:
        async with engine.begin() as conn:
            await conn.execute(
                text("CREATE TABLE rol (id_rol INTEGER PRIMARY KEY, nombre_rol VARCHAR(40))")
            )
            await conn.execute(
                text(
                    "CREATE TABLE usuario ("
                    "id_usuario VARCHAR(36) PRIMARY KEY, "
                    "id_rol INTEGER NOT NULL, "
                    "identificador VARCHAR(30) NOT NULL, "
                    "nombre_completo VARCHAR(120) NOT NULL, "
                    "pin_hash TEXT NOT NULL, "
                    "activo BOOLEAN NOT NULL DEFAULT 1)"
                )
            )
            await conn.execute(
                text(
                    "CREATE TABLE bodega ("
                    "id_bodega INTEGER PRIMARY KEY, "
                    "nombre_ubicacion VARCHAR(100) NOT NULL)"
                )
            )
            await conn.execute(
                text(
                    "CREATE TABLE categoria ("
                    "id_categoria INTEGER PRIMARY KEY, "
                    "nombre_categoria VARCHAR(80) NOT NULL)"
                )
            )
            await conn.execute(
                text(
                    "CREATE TABLE producto ("
                    "id_producto INTEGER PRIMARY KEY, "
                    "id_bodega INTEGER NOT NULL, "
                    "id_categoria INTEGER NOT NULL, "
                    "codigo_sku VARCHAR(60) NOT NULL, "
                    "descripcion VARCHAR(180) NOT NULL, "
                    "stock_actual NUMERIC(14,3) NOT NULL DEFAULT 0, "
                    "stock_minimo NUMERIC(14,3) NOT NULL DEFAULT 0, "
                    "unidad_medida VARCHAR(20) NOT NULL)"
                )
            )
            await conn.execute(
                text(
                    "CREATE TABLE animal ("
                    "id_animal VARCHAR(36) PRIMARY KEY, "
                    "diio VARCHAR(40) NOT NULL, "
                    "estado VARCHAR(20) NOT NULL)"
                )
            )
            await conn.execute(
                text(
                    "CREATE TABLE proveedor ("
                    "id_proveedor INTEGER PRIMARY KEY, "
                    "identificador VARCHAR(30) NOT NULL, "
                    "razon_social VARCHAR(160) NOT NULL)"
                )
            )
            # Tabla movimiento legada (pre-ccce416): sin id_bodega_destino, sin 'TRASPASO', cantidad > 0
            await conn.execute(
                text(
                    "CREATE TABLE movimiento ("
                    "id_movimiento VARCHAR(36) PRIMARY KEY, "
                    "id_transaccion_local VARCHAR(36) NOT NULL UNIQUE, "
                    "id_usuario VARCHAR(36) NOT NULL REFERENCES usuario(id_usuario), "
                    "id_producto INTEGER NOT NULL REFERENCES producto(id_producto), "
                    "id_animal VARCHAR(36) REFERENCES animal(id_animal), "
                    "id_proveedor INTEGER REFERENCES proveedor(id_proveedor), "
                    "tipo_operacion VARCHAR(12) NOT NULL, "
                    "cantidad NUMERIC(14,3) NOT NULL, "
                    "requiere_diio BOOLEAN NOT NULL DEFAULT 0, "
                    "documento_referencia VARCHAR(100), "
                    "observacion TEXT, "
                    "fecha_hora_cliente DATETIME, "
                    "recibido_en DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP, "
                    "estado_sincronizacion VARCHAR(16) NOT NULL DEFAULT 'PROCESADO', "
                    "CONSTRAINT ck_movimiento_tipo CHECK (tipo_operacion IN ('INGRESO', 'EGRESO', 'AJUSTE')), "
                    "CONSTRAINT ck_movimiento_cantidad_pos CHECK (cantidad > 0), "
                    "CONSTRAINT ck_movimiento_estado_sync CHECK ("
                    "estado_sincronizacion IN ('RECIBIDO', 'PROCESADO', 'RECHAZADO')), "
                    "CONSTRAINT ck_movimiento_diio CHECK (NOT requiere_diio OR id_animal IS NOT NULL))"
                )
            )
            await conn.execute(
                text("INSERT INTO rol (id_rol, nombre_rol) VALUES (1, 'ADMINISTRADOR')")
            )
            await conn.execute(
                text(
                    "INSERT INTO usuario (id_usuario, id_rol, identificador, nombre_completo, pin_hash) "
                    "VALUES ('u-1', 1, '151112223', 'Admin Legacy', 'hash')"
                )
            )
            await conn.execute(
                text(
                    "INSERT INTO bodega (id_bodega, nombre_ubicacion) "
                    "VALUES (1, 'Bodega Origen'), (2, 'Bodega Destino')"
                )
            )
            await conn.execute(
                text("INSERT INTO categoria (id_categoria, nombre_categoria) VALUES (1, 'General')")
            )
            await conn.execute(
                text(
                    "INSERT INTO producto (id_producto, id_bodega, id_categoria, codigo_sku, "
                    "descripcion, stock_actual, stock_minimo, unidad_medida) "
                    "VALUES (1, 1, 1, 'INS-LEG', 'Insumo Legado', 50, 5, 'kg')"
                )
            )
            await conn.execute(
                text(
                    "INSERT INTO movimiento (id_movimiento, id_transaccion_local, id_usuario, "
                    "id_producto, tipo_operacion, cantidad) "
                    "VALUES ('m-hist', 'tx-hist', 'u-1', 1, 'EGRESO', 5)"
                )
            )

        # 1. Antes de migrar: TRASPASO y AJUSTE=0 deben fallar con IntegrityError
        with pytest.raises(IntegrityError):
            async with engine.begin() as conn:
                await conn.execute(
                    text(
                        "INSERT INTO movimiento (id_movimiento, id_transaccion_local, id_usuario, "
                        "id_producto, tipo_operacion, cantidad) "
                        "VALUES ('m-fail-1', 'tx-fail-1', 'u-1', 1, 'TRASPASO', 10)"
                    )
                )

        with pytest.raises(IntegrityError):
            async with engine.begin() as conn:
                await conn.execute(
                    text(
                        "INSERT INTO movimiento (id_movimiento, id_transaccion_local, id_usuario, "
                        "id_producto, tipo_operacion, cantidad) "
                        "VALUES ('m-fail-2', 'tx-fail-2', 'u-1', 1, 'AJUSTE', 0)"
                    )
                )

        # 2. Aplicar migraciones
        applied_now = await run_schema_migrations(engine)
        assert "2026_02_movimiento_id_bodega_destino" in applied_now
        assert _V005_CHECK_TRASPASO in applied_now
        assert _V005_CHECK_AJUSTE_ZERO in applied_now

        # 3. Después de migrar: dato histórico intacto y TRASPASO / AJUSTE=0 permitidos
        async with engine.begin() as conn:
            hist_count = (
                await conn.execute(
                    text("SELECT COUNT(*) FROM movimiento WHERE id_movimiento = 'm-hist'")
                )
            ).scalar_one()
            assert hist_count == 1

            await conn.execute(
                text(
                    "INSERT INTO movimiento (id_movimiento, id_transaccion_local, id_usuario, "
                    "id_producto, id_bodega_destino, tipo_operacion, cantidad) "
                    "VALUES ('m-trasp', 'tx-trasp', 'u-1', 1, 2, 'TRASPASO', 10)"
                )
            )
            await conn.execute(
                text(
                    "INSERT INTO movimiento (id_movimiento, id_transaccion_local, id_usuario, "
                    "id_producto, tipo_operacion, cantidad) "
                    "VALUES ('m-aj0', 'tx-aj0', 'u-1', 1, 'AJUSTE', 0)"
                )
            )

        # 4. Restricciones válidas siguen activas: EGRESO=0 y tipo inválido rechazados
        with pytest.raises(IntegrityError):
            async with engine.begin() as conn:
                await conn.execute(
                    text(
                        "INSERT INTO movimiento (id_movimiento, id_transaccion_local, id_usuario, "
                        "id_producto, tipo_operacion, cantidad) "
                        "VALUES ('m-bad-eg', 'tx-bad-eg', 'u-1', 1, 'EGRESO', 0)"
                    )
                )

        with pytest.raises(IntegrityError):
            async with engine.begin() as conn:
                await conn.execute(
                    text(
                        "INSERT INTO movimiento (id_movimiento, id_transaccion_local, id_usuario, "
                        "id_producto, tipo_operacion, cantidad) "
                        "VALUES ('m-bad-tp', 'tx-bad-tp', 'u-1', 1, 'INVALIDO', 5)"
                    )
                )

        # 5. Re-ejecución idempotente
        assert await run_schema_migrations(engine) == []
    finally:
        await engine.dispose()


def test_migracion_checks_postgres_emite_ddl_para_constraints_legadas_y_es_idempotente():
    """Verifica el DDL PostgreSQL para constraints legadas (nombradas y anónimas) e idempotencia."""

    class _FakeResult:
        def __init__(self, rows):
            self._rows = rows

        def fetchall(self):
            return self._rows

    class _FakePGConn:
        def __init__(self, constraint_rows):
            self._rows = constraint_rows
            self.executed: list[str] = []

        def execute(self, stmt, params=None):
            sql = str(stmt)
            self.executed.append(sql)
            if "FROM pg_constraint" in sql:
                return _FakeResult(self._rows)
            return _FakeResult([])

    # Caso A: constraints legadas estilo SQLAlchemy (Railway Postgres 18)
    conn_legacy = _FakePGConn(
        [
            (
                "ck_movimiento_tipo",
                "CHECK (((tipo_operacion)::text = ANY ((ARRAY['INGRESO'::character varying, "
                "'EGRESO'::character varying, 'AJUSTE'::character varying])::text[])))",
            ),
            ("ck_movimiento_cantidad_pos", "CHECK ((cantidad > (0)::numeric))"),
            ("ck_movimiento_diio", "CHECK (((NOT requiere_diio) OR (id_animal IS NOT NULL)))"),
        ]
    )
    applied_a: set[str] = set()
    done_a = _migrate_movimiento_checks_postgres(conn_legacy, applied_a)
    assert done_a == [_V005_CHECK_TRASPASO, _V005_CHECK_AJUSTE_ZERO]
    ddl_a = "\n".join(conn_legacy.executed)
    assert 'DROP CONSTRAINT IF EXISTS "ck_movimiento_tipo"' in ddl_a
    assert "ADD CONSTRAINT ck_movimiento_tipo CHECK (tipo_operacion IN ('INGRESO', 'EGRESO', 'AJUSTE', 'TRASPASO'))" in ddl_a
    assert 'DROP CONSTRAINT IF EXISTS "ck_movimiento_cantidad_pos"' in ddl_a
    assert "ADD CONSTRAINT ck_movimiento_cantidad_pos CHECK ((cantidad > 0) OR (tipo_operacion = 'AJUSTE' AND cantidad >= 0))" in ddl_a
    assert "ck_movimiento_diio" not in ddl_a

    # Caso B: constraints anónimas estilo schema_postgres.sql (Supabase Postgres 17)
    conn_anon = _FakePGConn(
        [
            (
                "movimiento_tipo_operacion_check",
                "CHECK (((tipo_operacion)::text = ANY (ARRAY['INGRESO'::text, 'EGRESO'::text, 'AJUSTE'::text])))",
            ),
            ("movimiento_cantidad_check", "CHECK ((cantidad > (0)::numeric))"),
        ]
    )
    done_b = _migrate_movimiento_checks_postgres(conn_anon, set())
    assert done_b == [_V005_CHECK_TRASPASO, _V005_CHECK_AJUSTE_ZERO]
    ddl_b = "\n".join(conn_anon.executed)
    assert 'DROP CONSTRAINT IF EXISTS "movimiento_tipo_operacion_check"' in ddl_b
    assert 'DROP CONSTRAINT IF EXISTS "movimiento_cantidad_check"' in ddl_b

    # Caso C: esquema ya actualizado -> cero ALTER TABLE (idempotente)
    conn_fresh = _FakePGConn(
        [
            (
                "ck_movimiento_tipo",
                "CHECK (((tipo_operacion)::text = ANY (ARRAY['INGRESO'::text, 'EGRESO'::text, 'AJUSTE'::text, 'TRASPASO'::text])))",
            ),
            (
                "ck_movimiento_cantidad_pos",
                "CHECK (((cantidad > (0)::numeric) OR (((tipo_operacion)::text = 'AJUSTE'::text) AND (cantidad >= (0)::numeric))))",
            ),
        ]
    )
    done_c = _migrate_movimiento_checks_postgres(conn_fresh, set())
    assert done_c == []
    assert not any("ALTER TABLE" in s for s in conn_fresh.executed)
