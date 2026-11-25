import asyncio
from datetime import datetime
import logging
from typing import Any

import httpx
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from backend.config import get_settings
from backend.database import get_session_maker
from backend.models import (
    Animal,
    Bodega,
    Categoria,
    Movimiento,
    Producto,
    Proveedor,
    RegistroAuditoria,
    Rol,
    SyncOutbox,
    Usuario,
)

logger = logging.getLogger("agrostock.supabase")


def _iso(dt: datetime | None) -> str | None:
    return dt.isoformat() if dt is not None else None


def is_supabase_enabled() -> bool:
    settings = get_settings()
    return bool(settings.SUPABASE_URL and settings.SUPABASE_KEY)


def _build_headers(settings) -> dict[str, str]:
    key = settings.SUPABASE_KEY or ""
    headers: dict[str, str] = {
        "apikey": key,
        "Content-Type": "application/json",
        "Prefer": "resolution=merge-duplicates,return=minimal",
    }
    # Los tokens JWT clásicos de Supabase (anon/service_role) requieren Authorization: Bearer
    if key.startswith("eyJ"):
        headers["Authorization"] = f"Bearer {key}"
    return headers


async def supabase_upsert(
    table: str,
    records: dict[str, Any] | list[dict[str, Any]],
    on_conflict: str,
) -> bool:
    """Envía un upsert idempotente a la API REST (PostgREST) de Supabase."""
    settings = get_settings()
    if not settings.SUPABASE_URL or not settings.SUPABASE_KEY:
        return False

    payload = records if isinstance(records, list) else [records]
    if not payload:
        return True

    base_url = settings.SUPABASE_URL.rstrip("/")
    url = f"{base_url}/rest/v1/{table}"
    headers = _build_headers(settings)

    try:
        async with httpx.AsyncClient(timeout=8.0) as client:
            resp = await client.post(
                url,
                params={"on_conflict": on_conflict},
                headers=headers,
                json=payload,
            )
            if resp.status_code >= 400:
                logger.warning(
                    "Supabase upsert en tabla '%s' devolvió HTTP %s: %s",
                    table,
                    resp.status_code,
                    resp.text[:200],
                )
                return False
            return True
    except Exception as exc:
        logger.warning(
            "No se pudo replicar hacia Supabase (%s): %s",
            table,
            type(exc).__name__,
        )
        return False


def fire_and_forget_supabase(coro) -> None:
    """Ejecuta una corrutina de sincronización con Supabase en segundo plano sin bloquear la respuesta."""
    try:
        loop = asyncio.get_running_loop()
        loop.create_task(coro)
    except RuntimeError:
        pass


def serialize_rol(r: Rol) -> dict[str, Any]:
    return {
        "id_rol": r.id_rol,
        "nombre_rol": r.nombre_rol,
        "descripcion": r.descripcion,
    }


def serialize_usuario(u: Usuario) -> dict[str, Any]:
    return {
        "id_usuario": u.id_usuario,
        "id_rol": u.id_rol,
        "identificador": u.identificador,
        "nombre_completo": u.nombre_completo,
        "pin_hash": u.pin_hash,
        "activo": u.activo,
        "failed_attempts": u.failed_attempts,
        "locked_until": _iso(u.locked_until),
        "creado_en": _iso(u.creado_en),
    }


def serialize_bodega(b: Bodega) -> dict[str, Any]:
    return {
        "id_bodega": b.id_bodega,
        "nombre_ubicacion": b.nombre_ubicacion,
        "sector_predio": b.sector_predio,
        "activo": b.activo,
    }


def serialize_categoria(c: Categoria) -> dict[str, Any]:
    return {
        "id_categoria": c.id_categoria,
        "nombre_categoria": c.nombre_categoria,
        "exige_trazabilidad": c.exige_trazabilidad,
    }


def serialize_producto(p: Producto) -> dict[str, Any]:
    return {
        "id_producto": p.id_producto,
        "id_bodega": p.id_bodega,
        "id_categoria": p.id_categoria,
        "codigo_sku": p.codigo_sku,
        "descripcion": p.descripcion,
        "detalle_tecnico": p.detalle_tecnico,
        "stock_actual": float(p.stock_actual),
        "stock_minimo": float(p.stock_minimo),
        "unidad_medida": p.unidad_medida,
        "activo": p.activo,
    }


def serialize_animal(a: Animal) -> dict[str, Any]:
    return {
        "id_animal": a.id_animal,
        "diio": a.diio,
        "estado": a.estado,
    }


def serialize_proveedor(p: Proveedor) -> dict[str, Any]:
    return {
        "id_proveedor": p.id_proveedor,
        "identificador": p.identificador,
        "razon_social": p.razon_social,
        "activo": p.activo,
    }


def serialize_movimiento(m: Movimiento) -> dict[str, Any]:
    return {
        "id_movimiento": m.id_movimiento,
        "id_transaccion_local": m.id_transaccion_local,
        "id_usuario": m.id_usuario,
        "id_producto": m.id_producto,
        "id_animal": m.id_animal,
        "id_proveedor": m.id_proveedor,
        "tipo_operacion": m.tipo_operacion,
        "cantidad": float(m.cantidad),
        "requiere_diio": m.requiere_diio,
        "documento_referencia": m.documento_referencia,
        "observacion": m.observacion,
        "fecha_hora_cliente": _iso(m.fecha_hora_cliente),
        "recibido_en": _iso(m.recibido_en),
        "estado_sincronizacion": m.estado_sincronizacion,
    }


def serialize_auditoria(a: RegistroAuditoria) -> dict[str, Any]:
    return {
        "id_auditoria": a.id_auditoria,
        "id_usuario": a.id_usuario,
        "accion": a.accion,
        "entidad": a.entidad,
        "id_entidad": a.id_entidad,
        "creado_en": _iso(a.creado_en),
        "detalle": a.detalle or {},
    }


def serialize_outbox(o: SyncOutbox) -> dict[str, Any]:
    return {
        "id_evento": o.id_evento,
        "id_movimiento": o.id_movimiento,
        "id_transaccion_local": o.id_transaccion_local,
        "documento_json": o.documento_json or {},
        "estado": o.estado,
        "intentos": o.intentos,
        "last_error_code": o.last_error_code,
        "creado_en": _iso(o.creado_en),
        "procesado_en": _iso(o.procesado_en),
    }


async def mirror_movimiento_bundle(
    *,
    producto_payload: dict[str, Any],
    movimiento_payload: dict[str, Any],
    auditoria_payload: dict[str, Any],
    outbox_payload: dict[str, Any],
) -> None:
    """Replica producto actualizado, movimiento, auditoría y outbox hacia Supabase en orden."""
    if not is_supabase_enabled():
        return
    await supabase_upsert("producto", producto_payload, "id_producto")
    await supabase_upsert("movimiento", movimiento_payload, "id_movimiento")
    await supabase_upsert("registro_auditoria", auditoria_payload, "id_auditoria")
    await supabase_upsert("sync_outbox", outbox_payload, "id_evento")


async def mirror_user_and_audit(
    *,
    usuario_payload: dict[str, Any],
    auditoria_payload: dict[str, Any],
) -> None:
    """Replica usuario y registro de auditoría hacia Supabase en orden de clave foránea."""
    if not is_supabase_enabled():
        return
    await supabase_upsert("usuario", usuario_payload, "id_usuario")
    await supabase_upsert("registro_auditoria", auditoria_payload, "id_auditoria")


async def mirror_product_and_audit(
    *,
    producto_payload: dict[str, Any],
    auditoria_payload: dict[str, Any],
) -> None:
    """Replica producto y registro de auditoría hacia Supabase."""
    if not is_supabase_enabled():
        return
    await supabase_upsert("producto", producto_payload, "id_producto")
    await supabase_upsert("registro_auditoria", auditoria_payload, "id_auditoria")


async def sync_all_to_supabase(db: AsyncSession | None = None) -> dict[str, int]:
    """
    Sincroniza todas las tablas de PostgreSQL principal (Railway) hacia Supabase
    respetando el orden de claves foráneas.
    """
    if not is_supabase_enabled():
        return {}

    if db is None:
        session_maker = get_session_maker()
        async with session_maker() as session:
            return await _sync_all_with_session(session)
    return await _sync_all_with_session(db)


async def _sync_all_with_session(db: AsyncSession) -> dict[str, int]:
    counts: dict[str, int] = {}

    table_plan = [
        ("rol", Rol, serialize_rol, "id_rol"),
        ("usuario", Usuario, serialize_usuario, "id_usuario"),
        ("bodega", Bodega, serialize_bodega, "id_bodega"),
        ("categoria", Categoria, serialize_categoria, "id_categoria"),
        ("producto", Producto, serialize_producto, "id_producto"),
        ("animal", Animal, serialize_animal, "id_animal"),
        ("proveedor", Proveedor, serialize_proveedor, "id_proveedor"),
        ("movimiento", Movimiento, serialize_movimiento, "id_movimiento"),
        ("registro_auditoria", RegistroAuditoria, serialize_auditoria, "id_auditoria"),
        ("sync_outbox", SyncOutbox, serialize_outbox, "id_evento"),
    ]

    for table_name, model_cls, serializer, conflict_col in table_plan:
        rows = (await db.execute(select(model_cls))).scalars().all()
        payloads = [serializer(r) for r in rows]
        if payloads:
            ok = await supabase_upsert(table_name, payloads, conflict_col)
            counts[table_name] = len(payloads) if ok else 0
        else:
            counts[table_name] = 0

    return counts
