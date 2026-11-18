import uuid
from typing import List, Optional
from fastapi import FastAPI, Depends, HTTPException, status
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel, Field
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession
from database import get_db

app = FastAPI(
    title="AgroStock API",
    description="Backend oficial para el control de bodega agrícola AgroStock",
    version="1.0.0"
)

# Habilitar CORS para pruebas locales y conexiones frontend
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# ---------------------------------------------------------
# MODELOS PYDANTIC (Esquemas de datos)
# ---------------------------------------------------------
class LoginRequest(BaseModel):
    identificador: str
    pin: str

class MovimientoCreate(BaseModel):
    id_transaccion_local: str = Field(..., description="UUID generado en Android para idempotencia")
    id_usuario: str
    id_producto: int
    tipo_operacion: str = Field(..., description="INGRESO, EGRESO o AJUSTE")
    cantidad: float = Field(..., gt=0, description="Debe ser mayor a 0")
    requiere_diio: bool = False
    id_animal: Optional[str] = None
    id_proveedor: Optional[int] = None
    documento_referencia: Optional[str] = None

# ---------------------------------------------------------
# ENDPOINTS BÁSICOS Y DE SALUD
# ---------------------------------------------------------
@app.get("/", tags=["Sistema"])
def read_root():
    return {"message": "Bienvenido a la API de AgroStock", "version": "1.0.0"}

@app.get("/health", tags=["Sistema"])
async def health_check(db: AsyncSession = Depends(get_db)):
    try:
        result = await db.execute(text("SELECT 1"))
        return {"status": "ok", "database": "connected", "result": result.scalar()}
    except Exception as e:
        return {"status": "error", "detail": str(e)}

# ---------------------------------------------------------
# PANTALLA 1: AUTENTICACIÓN (LoginPinScreen)
# ---------------------------------------------------------
@app.post("/api/auth/login", tags=["Autenticación"])
async def login(req: LoginRequest, db: AsyncSession = Depends(get_db)):
    query = text("""
        SELECT u.id_usuario, u.identificador, u.nombre_completo, u.pin_hash, u.activo, r.nombre_rol
        FROM usuario u
        JOIN rol r ON u.id_rol = r.id_rol
        WHERE u.identificador = :identificador
    """)
    res = await db.execute(query, {"identificador": req.identificador})
    user = res.mappings().first()

    if not user or not user["activo"]:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Usuario no encontrado o inactivo")

    # En producción utilizar hashing (ej. Argon2id / bcrypt); verificación básica compatible con datos semilla
    if user["pin_hash"] != req.pin and user["pin_hash"] != f"hash_demo_{req.pin}":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="PIN incorrecto")

    return {
        "id_usuario": str(user["id_usuario"]),
        "identificador": user["identificador"],
        "nombre_completo": user["nombre_completo"],
        "rol": user["nombre_rol"]
    }

# ---------------------------------------------------------
# PANTALLA 2: CATÁLOGO DE PRODUCTOS (CatalogoScreen)
# ---------------------------------------------------------
@app.get("/api/productos", tags=["Catálogo"])
async def listar_productos(db: AsyncSession = Depends(get_db)):
    query = text("""
        SELECT 
            p.id_producto,
            p.codigo_sku,
            p.descripcion,
            p.stock_actual,
            p.stock_minimo,
            p.unidad_medida,
            c.nombre_categoria,
            c.exige_trazabilidad,
            b.nombre_ubicacion
        FROM producto p
        JOIN categoria c ON p.id_categoria = c.id_categoria
        JOIN bodega b ON p.id_bodega = b.id_bodega
        WHERE p.activo = TRUE
        ORDER BY c.nombre_categoria, p.descripcion
    """)
    res = await db.execute(query)
    return res.mappings().all()

# ---------------------------------------------------------
# PANTALLA 3: VALIDACIÓN DIIO (RetiroDiioScreen)
# ---------------------------------------------------------
@app.get("/api/animales/{diio}", tags=["Trazabilidad Sanitaria"])
async def verificar_diio(diio: str, db: AsyncSession = Depends(get_db)):
    query = text("SELECT id_animal, diio, estado FROM animal WHERE diio = :diio")
    res = await db.execute(query, {"diio": diio})
    animal = res.mappings().first()

    if not animal:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail=f"No se encontró ningún animal con DIIO {diio}")
    if animal["estado"] != "ACTIVO":
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail=f"El animal {diio} se encuentra registrado como INACTIVO")

    return animal

# ---------------------------------------------------------
# PANTALLA 4: COLA Y SINCRONIZACIÓN OFFLINE (SyncQueueScreen)
# ---------------------------------------------------------
@app.post("/api/movimientos/sync", status_code=status.HTTP_201_CREATED, tags=["Sincronización"])
async def sincronizar_movimiento(movimiento: MovimientoCreate, db: AsyncSession = Depends(get_db)):
    try:
        # A. Idempotencia: ¿Ya fue procesada antes por una retransmisión?
        q_existente = text("SELECT id_movimiento FROM movimiento WHERE id_transaccion_local = :trans_local")
        res_existente = await db.execute(q_existente, {"trans_local": movimiento.id_transaccion_local})
        if res_existente.scalar():
            return {
                "estado": "YA_PROCESADO",
                "mensaje": "La transacción ya se encontraba registrada.",
                "id_transaccion_local": movimiento.id_transaccion_local
            }

        # B. Validación de Trazabilidad DIIO
        if movimiento.requiere_diio and not movimiento.id_animal:
            raise HTTPException(
                status_code=status.HTTP_400_BAD_REQUEST,
                detail="El producto exige trazabilidad y no se ha especificado el animal (id_animal)."
            )

        # C. Validación de Stock disponible en Egresos
        if movimiento.tipo_operacion == "EGRESO":
            q_stock = text("SELECT stock_actual FROM producto WHERE id_producto = :id_prod FOR UPDATE")
            res_stock = await db.execute(q_stock, {"id_prod": movimiento.id_producto})
            stock_actual = res_stock.scalar()

            if stock_actual is None:
                raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="El producto especificado no existe.")
            if float(stock_actual) < movimiento.cantidad:
                raise HTTPException(
                    status_code=status.HTTP_400_BAD_REQUEST,
                    detail=f"Stock insuficiente. Stock actual: {stock_actual}, solicitado: {movimiento.cantidad}"
                )

        # D. Registro de Movimiento
        nuevo_id = str(uuid.uuid4())
        q_insert = text("""
            INSERT INTO movimiento (
                id_movimiento, id_transaccion_local, id_usuario, id_producto,
                id_animal, id_proveedor, tipo_operacion, cantidad,
                requiere_diio, documento_referencia, estado_sincronizacion
            ) VALUES (
                :id_mov, :id_trans_loc, :id_usu, :id_prod,
                :id_anim, :id_prov, :tipo_op, :cant,
                :req_diio, :doc_ref, 'PROCESADO'
            )
        """)
        await db.execute(q_insert, {
            "id_mov": nuevo_id,
            "id_trans_loc": movimiento.id_transaccion_local,
            "id_usu": movimiento.id_usuario,
            "id_prod": movimiento.id_producto,
            "id_anim": movimiento.id_animal,
            "id_prov": movimiento.id_proveedor,
            "tipo_op": movimiento.tipo_operacion,
            "cant": movimiento.cantidad,
            "req_diio": movimiento.requiere_diio,
            "doc_ref": movimiento.documento_referencia
        })

        # E. Actualización de inventario en producto
        if movimiento.tipo_operacion == "INGRESO":
            q_update = text("UPDATE producto SET stock_actual = stock_actual + :cant WHERE id_producto = :id_prod")
            await db.execute(q_update, {"cant": movimiento.cantidad, "id_prod": movimiento.id_producto})
        elif movimiento.tipo_operacion == "EGRESO":
            q_update = text("UPDATE producto SET stock_actual = stock_actual - :cant WHERE id_producto = :id_prod")
            await db.execute(q_update, {"cant": movimiento.cantidad, "id_prod": movimiento.id_producto})
        elif movimiento.tipo_operacion == "AJUSTE":
            q_update = text("UPDATE producto SET stock_actual = :cant WHERE id_producto = :id_prod")
            await db.execute(q_update, {"cant": movimiento.cantidad, "id_prod": movimiento.id_producto})

        await db.commit()

        return {
            "estado": "PROCESADO",
            "mensaje": "Movimiento sincronizado con éxito y stock actualizado.",
            "id_transaccion_local": movimiento.id_transaccion_local
        }

    except HTTPException as he:
        await db.rollback()
        raise he
    except Exception as e:
        await db.rollback()
        raise HTTPException(
            status_code=status.HTTP_500_INTERNAL_SERVER_ERROR,
            detail=f"Error interno procesando transacción: {str(e)}"
        )