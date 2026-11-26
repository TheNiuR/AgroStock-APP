from datetime import datetime, timezone
from fastapi import HTTPException, status
from sqlalchemy import select, update
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from backend.models import (
    Animal,
    Movimiento,
    Producto,
    Proveedor,
    RegistroAuditoria,
    SyncOutbox,
    Usuario,
)
from backend.mongo_outbox import build_event_document
from backend.schemas import MovimientoItemIn
from backend.security import Permission, has_permission
from backend.supabase_mirror import (
    fire_and_forget_supabase,
    is_supabase_enabled,
    mirror_movimiento_bundle,
    serialize_auditoria,
    serialize_movimiento,
    serialize_outbox,
    serialize_producto,
    serialize_usuario,
)


async def procesar_movimiento_transaccional(
    db: AsyncSession,
    user: Usuario,
    item: MovimientoItemIn,
) -> dict:
    """
    Ejecuta un movimiento de inventario de forma atómica e idempotente:
    1. Idempotencia por id_transaccion_local.
    2. Verificación de permisos RBAC en servidor según tipo de operación y trazabilidad.
    3. Validación de producto, categoría (exige_trazabilidad) y DIIO en tabla animal.
    4. Actualización atómica de stock con protección contra stock negativo.
    5. Registro de auditoría y evento en sync_outbox.
    """
    tx_id = item.resolve_tx_id()
    prod_id = item.resolve_producto_id()
    tipo_op = item.resolve_tipo()
    fecha_cliente = item.resolve_fecha_cliente()
    role_name = user.rol.nombre_rol

    # 1. Idempotencia: si ya fue procesado antes, devolver resultado previo sin tocar stock
    existing_res = await db.execute(
        select(Movimiento).where(Movimiento.id_transaccion_local == tx_id)
    )
    existing = existing_res.scalar_one_or_none()
    if existing:
        return {
            "estado": "YA_PROCESADO",
            "mensaje": "La transacción ya se encontraba registrada.",
            "client_transaction_id": tx_id,
            "id_transaccion_local": tx_id,
            "server_transaction_id": existing.id_movimiento,
        }

    # 2. Verificar permisos por tipo de operación
    if tipo_op == "EGRESO" and not has_permission(role_name, Permission.EGRESO_GENERAL):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="No tiene permiso para registrar egresos.",
        )
    if tipo_op == "INGRESO" and not has_permission(role_name, Permission.INGRESO_DOCUMENTO):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"El perfil '{role_name}' no tiene permiso para registrar ingresos.",
        )
    if tipo_op == "AJUSTE" and not has_permission(role_name, Permission.AJUSTE_STOCK):
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail=f"El perfil '{role_name}' no tiene permiso para realizar ajustes de stock.",
        )

    if tipo_op == "INGRESO" and not (item.documento_referencia and item.documento_referencia.strip()):
        raise HTTPException(
            status_code=status.HTTP_400_BAD_REQUEST,
            detail="El ingreso requiere un número de guía o documento de referencia.",
        )

    # 3. Cargar producto y categoría (el servidor determina exige_trazabilidad, no el cliente)
    prod_stmt = (
        select(Producto)
        .options(selectinload(Producto.categoria))
        .where(Producto.id_producto == prod_id, Producto.activo.is_(True))
    )
    prod_res = await db.execute(prod_stmt)
    producto = prod_res.scalar_one_or_none()
    if not producto:
        raise HTTPException(
            status_code=status.HTTP_404_NOT_FOUND,
            detail="El producto especificado no existe o está inactivo.",
        )

    requiere_diio = bool(producto.categoria.exige_trazabilidad)
    stock_disponible = float(producto.stock_actual)

    # 4. Verificar permiso sanitario y DIIO si la categoría exige trazabilidad
    animal_id: str | None = None
    diio_resuelto: str | None = None
    if requiere_diio and tipo_op == "EGRESO":
        if not has_permission(role_name, Permission.EGRESO_DIIO):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail=f"El perfil '{role_name}' no tiene permiso para retirar insumos con trazabilidad DIIO.",
            )
        if not item.diio and not item.id_animal:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El producto exige trazabilidad sanitaria y requiere un DIIO válido.",
            )

        if item.id_animal:
            anim_stmt = select(Animal).where(Animal.id_animal == item.id_animal)
        else:
            anim_stmt = select(Animal).where(Animal.diio == item.diio.strip().upper())

        anim_res = await db.execute(anim_stmt)
        animal = anim_res.scalar_one_or_none()
        if not animal:
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail=f"No se encontró ningún animal registrado con DIIO {item.diio or item.id_animal}.",
            )
        if animal.estado != "ACTIVO":
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"El animal {animal.diio} se encuentra INACTIVO.",
            )
        animal_id = animal.id_animal
        diio_resuelto = animal.diio

    # Validar proveedor si viene informado
    if item.id_proveedor is not None:
        prov_res = await db.execute(
            select(Proveedor).where(
                Proveedor.id_proveedor == item.id_proveedor,
                Proveedor.activo.is_(True),
            )
        )
        if not prov_res.scalar_one_or_none():
            raise HTTPException(
                status_code=status.HTTP_404_NOT_FOUND,
                detail="Proveedor no encontrado o inactivo.",
            )

    # 5. Actualización condicional atómica de stock (evita condiciones de carrera y stock negativo)
    if tipo_op == "EGRESO":
        upd = (
            update(Producto)
            .where(
                Producto.id_producto == prod_id,
                Producto.stock_actual >= item.cantidad,
            )
            .values(stock_actual=Producto.stock_actual - item.cantidad)
        )
        upd_res = await db.execute(upd)
        if upd_res.rowcount == 0:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail=f"Stock insuficiente. Stock actual: {stock_disponible}, solicitado: {item.cantidad}",
            )
    elif tipo_op == "INGRESO":
        upd = (
            update(Producto)
            .where(Producto.id_producto == prod_id)
            .values(stock_actual=Producto.stock_actual + item.cantidad)
        )
        await db.execute(upd)
    elif tipo_op == "AJUSTE":
        upd = (
            update(Producto)
            .where(Producto.id_producto == prod_id)
            .values(stock_actual=item.cantidad)
        )
        await db.execute(upd)

    # 6. Insertar movimiento
    mov = Movimiento(
        id_transaccion_local=tx_id,
        id_usuario=user.id_usuario,
        id_producto=prod_id,
        id_animal=animal_id,
        id_proveedor=item.id_proveedor,
        tipo_operacion=tipo_op,
        cantidad=item.cantidad,
        requiere_diio=requiere_diio and tipo_op == "EGRESO",
        documento_referencia=item.documento_referencia,
        observacion=item.observacion,
        fecha_hora_cliente=fecha_cliente,
        recibido_en=datetime.now(timezone.utc),
        estado_sincronizacion="PROCESADO",
    )
    db.add(mov)
    await db.flush()

    # 7. Auditoría y Outbox documental en la misma transacción
    audit = RegistroAuditoria(
        id_usuario=user.id_usuario,
        accion=f"MOVIMIENTO_{tipo_op}",
        entidad="movimiento",
        id_entidad=mov.id_movimiento,
        detalle={
            "id_producto": prod_id,
            "cantidad": item.cantidad,
            "requiere_diio": mov.requiere_diio,
            "diio": diio_resuelto,
        },
    )
    db.add(audit)

    event_doc = build_event_document(
        id_transaccion_local=tx_id,
        event_type="MOVEMENT_ACCEPTED",
        id_producto=prod_id,
        tipo_operacion=tipo_op,
        cantidad=item.cantidad,
        diio=diio_resuelto,
    )
    outbox = SyncOutbox(
        id_movimiento=mov.id_movimiento,
        id_transaccion_local=tx_id,
        documento_json=event_doc,
        estado="PENDIENTE",
        intentos=0,
    )
    db.add(outbox)

    await db.commit()

    if is_supabase_enabled():
        await db.refresh(producto)
        fire_and_forget_supabase(
            mirror_movimiento_bundle(
                producto_payload=serialize_producto(producto),
                movimiento_payload=serialize_movimiento(mov),
                auditoria_payload=serialize_auditoria(audit),
                outbox_payload=serialize_outbox(outbox),
                usuario_payload=serialize_usuario(user),
                rol_nombre=role_name,
            )
        )

    return {
        "estado": "PROCESADO",
        "mensaje": "Movimiento sincronizado con éxito y stock actualizado.",
        "client_transaction_id": tx_id,
        "id_transaccion_local": tx_id,
        "server_transaction_id": mov.id_movimiento,
    }
