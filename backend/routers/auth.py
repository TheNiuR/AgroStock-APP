from datetime import datetime, timedelta, timezone
from fastapi import APIRouter, Depends, HTTPException, status
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from sqlalchemy.orm import selectinload

from backend.config import get_settings
from backend.database import get_db
from backend.models import RefreshToken, RegistroAuditoria, Usuario
from backend.schemas import (
    LoginRequest,
    RefreshTokenRequest,
    TokenResponse,
    VerifyPinRequest,
)
from backend.security import (
    create_access_token,
    create_raw_refresh_token,
    get_current_user,
    hash_token,
    normalize_rut,
    verify_pin,
)
from backend.supabase_mirror import (
    fire_and_forget_supabase,
    is_supabase_enabled,
    mirror_user_and_audit,
    serialize_auditoria,
    serialize_usuario,
)

router = APIRouter(prefix="/api/v1/auth", tags=["Autenticación"])

MAX_FAILED_ATTEMPTS = 5
LOCKOUT_MINUTES = 5


@router.post("/login", response_model=TokenResponse)
async def login(req: LoginRequest, db: AsyncSession = Depends(get_db)):
    try:
        ident = normalize_rut(req.get_identificador())
    except ValueError as e:
        raise HTTPException(status_code=status.HTTP_422_UNPROCESSABLE_ENTITY, detail=str(e))

    stmt = (
        select(Usuario)
        .options(selectinload(Usuario.rol))
        .where(Usuario.identificador == ident)
    )
    res = await db.execute(stmt)
    user = res.scalar_one_or_none()

    if not user or not user.activo:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Usuario no encontrado o inactivo.",
        )

    now = datetime.now(timezone.utc)
    if user.locked_until:
        locked_until = user.locked_until
        if locked_until.tzinfo is None:
            locked_until = locked_until.replace(tzinfo=timezone.utc)
        if locked_until > now:
            raise HTTPException(
                status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                detail="Cuenta bloqueada temporalmente por múltiples intentos fallidos.",
            )

    if not verify_pin(req.pin, user.pin_hash):
        user.failed_attempts += 1
        if user.failed_attempts >= MAX_FAILED_ATTEMPTS:
            user.locked_until = now + timedelta(minutes=LOCKOUT_MINUTES)
            user.failed_attempts = 0
        fail_audit = RegistroAuditoria(
            id_usuario=user.id_usuario,
            accion="LOGIN_FALLIDO",
            entidad="usuario",
            id_entidad=user.id_usuario,
            detalle={"failed_attempts": user.failed_attempts},
        )
        db.add(fail_audit)
        await db.commit()
        if is_supabase_enabled():
            fire_and_forget_supabase(
                mirror_user_and_audit(
                    usuario_payload=serialize_usuario(user),
                    auditoria_payload=serialize_auditoria(fail_audit),
                    rol_nombre=user.rol.nombre_rol,
                )
            )
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="PIN incorrecto.",
        )

    user.failed_attempts = 0
    user.locked_until = None

    settings = get_settings()
    access_token = create_access_token(user)
    raw_refresh = create_raw_refresh_token()
    db.add(
        RefreshToken(
            id_usuario=user.id_usuario,
            token_hash=hash_token(raw_refresh),
            expires_at=now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        )
    )
    ok_audit = RegistroAuditoria(
        id_usuario=user.id_usuario,
        accion="LOGIN_EXITOSO",
        entidad="usuario",
        id_entidad=user.id_usuario,
        detalle={"rol": user.rol.nombre_rol},
    )
    db.add(ok_audit)
    await db.commit()

    if is_supabase_enabled():
        fire_and_forget_supabase(
            mirror_user_and_audit(
                usuario_payload=serialize_usuario(user),
                auditoria_payload=serialize_auditoria(ok_audit),
                rol_nombre=user.rol.nombre_rol,
            )
        )

    return TokenResponse(
        access_token=access_token,
        refresh_token=raw_refresh,
        expires_in=settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        id_usuario=user.id_usuario,
        rut=user.identificador,
        nombre=user.nombre_completo,
        rol=user.rol.nombre_rol,
    )


@router.post("/verify-pin")
async def verify_user_pin(
    req: VerifyPinRequest,
    user: Usuario = Depends(get_current_user),
):
    if not verify_pin(req.pin, user.pin_hash):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="PIN incorrecto.",
        )
    return {"valid": True, "id_usuario": user.id_usuario}


@router.post("/refresh", response_model=TokenResponse)
async def refresh_access_token(
    req: RefreshTokenRequest,
    db: AsyncSession = Depends(get_db),
):
    token_h = hash_token(req.refresh_token)
    res = await db.execute(select(RefreshToken).where(RefreshToken.token_hash == token_h))
    stored = res.scalar_one_or_none()

    now = datetime.now(timezone.utc)
    if not stored or stored.revoked:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token inválido o revocado.",
        )

    exp = stored.expires_at
    if exp.tzinfo is None:
        exp = exp.replace(tzinfo=timezone.utc)
    if exp <= now:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Refresh token expirado.",
        )

    user_res = await db.execute(
        select(Usuario)
        .options(selectinload(Usuario.rol))
        .where(Usuario.id_usuario == stored.id_usuario)
    )
    user = user_res.scalar_one_or_none()
    if not user or not user.activo:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Usuario inactivo o no encontrado.",
        )

    # Rotación de refresh token (SC-05)
    stored.revoked = True
    settings = get_settings()
    new_access = create_access_token(user)
    new_raw_refresh = create_raw_refresh_token()
    db.add(
        RefreshToken(
            id_usuario=user.id_usuario,
            token_hash=hash_token(new_raw_refresh),
            expires_at=now + timedelta(days=settings.REFRESH_TOKEN_EXPIRE_DAYS),
        )
    )
    await db.commit()

    return TokenResponse(
        access_token=new_access,
        refresh_token=new_raw_refresh,
        expires_in=settings.ACCESS_TOKEN_EXPIRE_MINUTES * 60,
        id_usuario=user.id_usuario,
        rut=user.identificador,
        nombre=user.nombre_completo,
        rol=user.rol.nombre_rol,
    )


@router.post("/logout")
async def logout(
    req: RefreshTokenRequest,
    user: Usuario = Depends(get_current_user),
    db: AsyncSession = Depends(get_db),
):
    token_h = hash_token(req.refresh_token)
    res = await db.execute(
        select(RefreshToken).where(
            RefreshToken.token_hash == token_h,
            RefreshToken.id_usuario == user.id_usuario,
        )
    )
    stored = res.scalar_one_or_none()
    if stored:
        stored.revoked = True
        await db.commit()
    return {"status": "ok", "mensaje": "Sesión cerrada correctamente."}
