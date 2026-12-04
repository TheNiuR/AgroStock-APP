from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from backend.config import get_settings
from backend.database import Base, get_engine, get_session_maker
from backend.migrations import run_schema_migrations
from backend.models import Animal, Bodega, Categoria, Producto, Proveedor, Rol, Usuario
from backend.security import RoleName, hash_pin, normalize_rut
from backend.supabase_mirror import fire_and_forget_supabase, is_supabase_enabled, sync_all_to_supabase


async def init_db_and_seed() -> None:
    engine = get_engine()
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)
    await run_schema_migrations(engine)

    session_maker = get_session_maker()
    async with session_maker() as db:
        await seed_initial_data(db)

    if is_supabase_enabled():
        fire_and_forget_supabase(sync_all_to_supabase())


async def seed_initial_data(db: AsyncSession) -> None:
    # 1. Roles
    roles_data = [
        (RoleName.ADMINISTRADOR.value, "Gestión completa de catálogo, usuarios, reportes y auditoría"),
        (RoleName.ASISTENTE_BODEGA.value, "Ingresos con guía y egresos generales de bodega"),
        (RoleName.OPERARIO.value, "Operario de terreno: egresos generales y consulta propia"),
        (RoleName.OPERARIO_SANITARIO.value, "Operario sanitario: egresos generales y con DIIO"),
    ]
    role_map: dict[str, Rol] = {}
    for name, desc in roles_data:
        res = await db.execute(select(Rol).where(Rol.nombre_rol == name))
        rol = res.scalar_one_or_none()
        if not rol:
            rol = Rol(nombre_rol=name, descripcion=desc)
            db.add(rol)
            await db.flush()
        role_map[name] = rol

    # 2. Usuarios demo (PIN 123456 con Argon2id)
    users_data = [
        ("14821903K", "Operario Agrícola Moncopulli", RoleName.OPERARIO.value, "123456"),
        ("151112223", "Administrador AgroStock", RoleName.ADMINISTRADOR.value, "123456"),
        ("162223334", "Asistente de Bodega", RoleName.ASISTENTE_BODEGA.value, "123456"),
        ("173334445", "Operario Sanitario", RoleName.OPERARIO_SANITARIO.value, "123456"),
    ]
    if not get_settings().SEED_DEMO_USERS:
        users_data = []
    for ident, nombre, rol_name, pin in users_data:
        norm = normalize_rut(ident)
        res = await db.execute(select(Usuario).where(Usuario.identificador == norm))
        if not res.scalar_one_or_none():
            db.add(
                Usuario(
                    id_rol=role_map[rol_name].id_rol,
                    identificador=norm,
                    nombre_completo=nombre,
                    pin_hash=hash_pin(pin),
                    activo=True,
                    estado_aprobacion="APROBADO",
                )
            )

    # 3. Bodegas del predio Moncopulli (conservando ID 1 = Bodega Central Moncopulli)
    bodegas_data = [
        ("Bodega Central Moncopulli", "Sector Principal Puyehue"),
        ("Bodega de Fertilizantes", "Sector Norte · Galpón Praderas"),
        ("Bodega de Fitosanitarios", "Sector Químicos Certificados SAG"),
        ("Bodega de Higiene y Sala", "Sala de Ordeña y Estanque Frío"),
        ("Bodega Sanitaria y Medicamentos", "Clínica Veterinaria y Manga"),
        ("Bodega de Nutrición Animal", "Patio de Alimentación y Silos"),
        ("Bodega de Repuestos y SAG", "Taller de Herramientas y Trazabilidad"),
    ]
    bod_map: dict[str, Bodega] = {}
    for bname, bsec in bodegas_data:
        res_bod = await db.execute(select(Bodega).where(Bodega.nombre_ubicacion == bname))
        bod = res_bod.scalar_one_or_none()
        if not bod:
            bod = Bodega(nombre_ubicacion=bname, sector_predio=bsec, activo=True)
            db.add(bod)
            await db.flush()
        bod_map[bname] = bod
    bodega = bod_map["Bodega Central Moncopulli"]

    # 4. Categorías (conservando IDs 1..4 compatibles con producción y tests)
    cats_data = [
        ("Fertilizante", False),
        ("Herbicida", False),
        ("Fungicida", False),
        ("Sanitario Animal", True),
        ("Higiene y Sala", False),
        ("Nutrición Animal", False),
        ("Identificación y SAG", True),
    ]
    cat_map: dict[str, Categoria] = {}
    for cname, req_diio in cats_data:
        res = await db.execute(select(Categoria).where(Categoria.nombre_categoria == cname))
        cat = res.scalar_one_or_none()
        if not cat:
            cat = Categoria(nombre_categoria=cname, exige_trazabilidad=req_diio)
            db.add(cat)
            await db.flush()
        cat_map[cname] = cat

    # 5. Productos (IDs 1..9 compatibles con Railway/Supabase + catálogo de lechería)
    productos_data = [
        ("INS-001", "Urea Granulada", "Fertilizante", "Fertilizante nitrogenado de alta pureza (46% N).", 120.0, 20.0, "kg", "Bodega Central Moncopulli"),
        ("INS-002", "Glifosato", "Herbicida", "Herbicida sistémico no selectivo.", 45.0, 10.0, "L", "Bodega Central Moncopulli"),
        ("INS-003", "Fosfato Diamónico", "Fertilizante", "Fuente concentrada de fósforo y nitrógeno.", 200.0, 30.0, "kg", "Bodega Central Moncopulli"),
        ("INS-004", "Atrazina", "Herbicida", "Herbicida selectivo para cultivo de maíz forrajero.", 28.0, 10.0, "L", "Bodega Central Moncopulli"),
        ("INS-005", "Sulfato de Amonio", "Fertilizante", "Fertilizante con aporte de nitrógeno amoniacal y azufre.", 150.0, 25.0, "kg", "Bodega Central Moncopulli"),
        ("INS-006", "2,4-D", "Herbicida", "Herbicida hormonal selectivo para pasturas.", 60.0, 15.0, "L", "Bodega Central Moncopulli"),
        ("INS-007", "Cloruro de Potasio", "Fertilizante", "Aporte de potasio soluble para pastoreo.", 300.0, 40.0, "kg", "Bodega Central Moncopulli"),
        ("INS-008", "Mancozeb", "Fungicida", "Fungicida protector de amplio espectro.", 75.0, 15.0, "kg", "Bodega Central Moncopulli"),
        ("INS-009", "Cefalexina Lactancia (Mastitis)", "Sanitario Animal", "Antibiótico intramamario. Requiere DIIO obligatorio.", 40.0, 10.0, "dosis", "Bodega Sanitaria y Medicamentos"),
        ("HIG-0010", "Detergente Alcalino Clorado CIP", "Higiene y Sala", "Remoción de grasas y proteínas en circuito cerrado de ordeña.", 80.0, 30.0, "L", "Bodega de Higiene y Sala"),
        ("HIG-0011", "Detergente Ácido Desincrustante CIP", "Higiene y Sala", "Eliminación de piedra de leche y depósitos minerales en tuberías.", 25.0, 30.0, "L", "Bodega de Higiene y Sala"),
        ("SAL-0012", "Sales Minerales Magnesianas 25 kg", "Nutrición Animal", "Previene hipomagnesemia en vacas lecheras.", 500.0, 100.0, "kg", "Bodega de Nutrición Animal"),
        ("FAR-0013", "Ivermectina 1 % · 500 ml", "Sanitario Animal", "Endectocida inyectable. Exige DIIO obligatorio.", 24.0, 10.0, "frascos", "Bodega Sanitaria y Medicamentos"),
    ]
    for sku, desc, cat_name, det, stock, smin, um, bod_name in productos_data:
        res = await db.execute(select(Producto).where(Producto.codigo_sku == sku))
        if not res.scalar_one_or_none():
            db.add(
                Producto(
                    id_bodega=bod_map.get(bod_name, bodega).id_bodega,
                    id_categoria=cat_map[cat_name].id_categoria,
                    codigo_sku=sku,
                    descripcion=desc,
                    detalle_tecnico=det,
                    stock_actual=stock,
                    stock_minimo=smin,
                    unidad_medida=um,
                    activo=True,
                )
            )

    # 6. Animales de prueba (DIIO alineados con Flutter)
    animales_data = [
        ("CL-123456789", "ACTIVO"),
        ("CL-987654321", "ACTIVO"),
        ("CL-152034871", "ACTIVO"),
        ("CL-000000000", "INACTIVO"),
    ]
    for diio, estado in animales_data:
        res = await db.execute(select(Animal).where(Animal.diio == diio))
        if not res.scalar_one_or_none():
            db.add(Animal(diio=diio, estado=estado))

    # 7. Proveedor de prueba
    res_prov = await db.execute(select(Proveedor).where(Proveedor.identificador == "761234567"))
    if not res_prov.scalar_one_or_none():
        db.add(
            Proveedor(
                identificador="761234567",
                razon_social="Insumos Agrícolas del Sur Ltda.",
                activo=True,
            )
        )

    await db.commit()
