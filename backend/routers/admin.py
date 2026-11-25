from datetime import datetime, timezone
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from backend.database import get_db
from backend.models import Producto, RegistroAuditoria, Rol, Usuario
from backend.schemas import UsuarioCreate, UsuarioUpdate
from backend.security import Permission, hash_pin, normalize_rut, require_permission
from backend.supabase_mirror import (
    fire_and_forget_supabase,
    is_supabase_enabled,
    mirror_user_and_audit,
    serialize_auditoria,
    serialize_usuario,
    sync_all_to_supabase,
)

router = APIRouter(prefix="/api/v1/admin", tags=["Administración y Reportes"])


@router.get("/usuarios")
async def listar_usuarios(
    user: Usuario = Depends(require_permission(Permission.GESTION_USUARIOS)),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(select(Usuario).options(selectinload(Usuario.rol)))
    usuarios = res.scalars().all()
    return [
        {
            "id_usuario": u.id_usuario,
            "identificador": u.identificador,
            "nombre_completo": u.nombre_completo,
            "rol": u.rol.nombre_rol,
            "activo": u.activo,
        }
        for u in usuarios
    ]


@router.post("/usuarios", status_code=status.HTTP_201_CREATED)
async def crear_usuario(
    req: UsuarioCreate,
    user: Usuario = Depends(require_permission(Permission.GESTION_USUARIOS)),
    db: AsyncSession = Depends(get_db),
):
    ident = normalize_rut(req.identificador)
    dup = await db.execute(select(Usuario).where(Usuario.identificador == ident))
    if dup.scalar_one_or_none():
        raise HTTPException(
            status_code=status.HTTP_409_CONFLICT,
            detail="Ya existe un usuario con ese identificador.",
        )

    rol = (
        await db.execute(select(Rol).where(Rol.nombre_rol == req.nombre_rol))
    ).scalar_one_or_none()
    if not rol:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Rol inválido.")

    nuevo = Usuario(
        id_rol=rol.id_rol,
        identificador=ident,
        nombre_completo=req.nombre_completo.strip(),
        pin_hash=hash_pin(req.pin),
        activo=True,
    )
    db.add(nuevo)
    await db.flush()

    audit = RegistroAuditoria(
        id_usuario=user.id_usuario,
        accion="CREAR_USUARIO",
        entidad="usuario",
        id_entidad=nuevo.id_usuario,
        detalle={"rol": req.nombre_rol},
    )
    db.add(audit)
    await db.commit()

    if is_supabase_enabled():
        fire_and_forget_supabase(
            mirror_user_and_audit(
                usuario_payload=serialize_usuario(nuevo),
                auditoria_payload=serialize_auditoria(audit),
            )
        )
    return {
        "id_usuario": nuevo.id_usuario,
        "identificador": nuevo.identificador,
        "nombre_completo": nuevo.nombre_completo,
        "rol": req.nombre_rol,
        "activo": nuevo.activo,
    }


@router.patch("/usuarios/{id_usuario}")
async def actualizar_usuario(
    id_usuario: str,
    req: UsuarioUpdate,
    user: Usuario = Depends(require_permission(Permission.GESTION_USUARIOS)),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Usuario).options(selectinload(Usuario.rol)).where(Usuario.id_usuario == id_usuario)
    )
    objetivo = res.scalar_one_or_none()
    if not objetivo:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Usuario no encontrado.")

    if req.nombre_completo is not None:
        objetivo.nombre_completo = req.nombre_completo.strip()
    if req.activo is not None:
        objetivo.activo = req.activo
    if req.pin is not None:
        objetivo.pin_hash = hash_pin(req.pin)
    if req.nombre_rol is not None:
        rol = (
            await db.execute(select(Rol).where(Rol.nombre_rol == req.nombre_rol))
        ).scalar_one_or_none()
        if not rol:
            raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Rol inválido.")
        objetivo.id_rol = rol.id_rol

    audit = RegistroAuditoria(
        id_usuario=user.id_usuario,
        accion="ACTUALIZAR_USUARIO",
        entidad="usuario",
        id_entidad=objetivo.id_usuario,
        detalle={"activo": objetivo.activo},
    )
    db.add(audit)
    await db.commit()

    if is_supabase_enabled():
        fire_and_forget_supabase(
            mirror_user_and_audit(
                usuario_payload=serialize_usuario(objetivo),
                auditoria_payload=serialize_auditoria(audit),
            )
        )
    return {"id_usuario": objetivo.id_usuario, "activo": objetivo.activo}


@router.get("/auditoria")
async def consultar_auditoria(
    limit: int = 100,
    user: Usuario = Depends(require_permission(Permission.CONSULTAR_BITACORA_GLOBAL)),
    db: AsyncSession = Depends(get_db),
):
    stmt = (
        select(RegistroAuditoria)
        .order_by(RegistroAuditoria.creado_en.desc())
        .limit(min(limit, 500))
    )
    rows = (await db.execute(stmt)).scalars().all()
    return [
        {
            "id_auditoria": a.id_auditoria,
            "id_usuario": a.id_usuario,
            "accion": a.accion,
            "entidad": a.entidad,
            "id_entidad": a.id_entidad,
            "creado_en": a.creado_en.isoformat() if a.creado_en else None,
            "detalle": a.detalle,
        }
        for a in rows
    ]


@router.get("/reportes/stock")
async def reporte_stock(
    user: Usuario = Depends(require_permission(Permission.CONSULTAR_BITACORA_GLOBAL)),
    db: AsyncSession = Depends(get_db),
):
    res = await db.execute(
        select(Producto)
        .options(selectinload(Producto.categoria), selectinload(Producto.bodega))
        .where(Producto.activo.is_(True))
        .order_by(Producto.descripcion.asc())
    )
    productos = res.scalars().all()
    items = [
        {
            "id_producto": p.id_producto,
            "codigo_sku": p.codigo_sku,
            "descripcion": p.descripcion,
            "categoria": p.categoria.nombre_categoria,
            "bodega": p.bodega.nombre_ubicacion,
            "stock_actual": float(p.stock_actual),
            "stock_minimo": float(p.stock_minimo),
            "unidad_medida": p.unidad_medida,
            "alerta_bajo_stock": float(p.stock_actual) <= float(p.stock_minimo),
        }
        for p in productos
    ]
    return {
        "generado_en_utc": datetime.now(timezone.utc).isoformat(),
        "total_productos": len(items),
        "alertas_bajo_stock": sum(1 for i in items if i["alerta_bajo_stock"]),
        "items": items,
    }


@router.post("/sync-supabase")
async def sincronizar_supabase_manual(
    user: Usuario = Depends(require_permission(Permission.CONSULTAR_BITACORA_GLOBAL)),
    db: AsyncSession = Depends(get_db),
):
    """Sincroniza manualmente todas las tablas de PostgreSQL (Railway) hacia Supabase."""
    counts = await sync_all_to_supabase(db)
    return {
        "status": "ok" if counts else "disabled",
        "tablas_sincronizadas": counts,
    }
