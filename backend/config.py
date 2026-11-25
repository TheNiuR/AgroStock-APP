import os
from functools import lru_cache
from dotenv import load_dotenv

load_dotenv()


class Settings:
    def __init__(self) -> None:
        self.ENV: str = os.getenv("ENV", "development")
        self.DATABASE_URL: str = os.getenv(
            "DATABASE_URL", "sqlite+aiosqlite:///./agrostock_dev.db"
        )
        # Normalizar URLs postgres:// -> postgresql+asyncpg:// si vienen de Railway/Heroku
        if self.DATABASE_URL.startswith("postgres://"):
            self.DATABASE_URL = self.DATABASE_URL.replace(
                "postgres://", "postgresql+asyncpg://", 1
            )
        elif self.DATABASE_URL.startswith("postgresql://") and "+asyncpg" not in self.DATABASE_URL:
            self.DATABASE_URL = self.DATABASE_URL.replace(
                "postgresql://", "postgresql+asyncpg://", 1
            )

        self.JWT_SECRET_KEY: str = os.getenv(
            "JWT_SECRET_KEY", "dev-insecure-secret-change-in-production-agrostock-2026"
        )
        self.JWT_ALGORITHM: str = "HS256"
        self.ACCESS_TOKEN_EXPIRE_MINUTES: int = int(
            os.getenv("ACCESS_TOKEN_EXPIRE_MINUTES", "15")
        )
        self.REFRESH_TOKEN_EXPIRE_DAYS: int = int(
            os.getenv("REFRESH_TOKEN_EXPIRE_DAYS", "7")
        )

        # MongoDB Atlas (opcional: si no se define, outbox queda en PENDIENTE)
        self.MONGODB_URI: str | None = os.getenv("MONGODB_URI")
        self.MONGODB_DB: str = os.getenv("MONGODB_DB", "agrostock_auditoria")

        # Supabase Mirror (opcional: replica automáticamente los datos hacia Supabase REST API)
        self.SUPABASE_URL: str | None = os.getenv("SUPABASE_URL")
        self.SUPABASE_KEY: str | None = (
            os.getenv("SUPABASE_SECRET_KEY")
            or os.getenv("SUPABASE_SERVICE_ROLE_KEY")
            or os.getenv("SUPABASE_PUBLISHABLE_KEY")
            or os.getenv("SUPABASE_KEY")
        )

        # CORS: restringido en producción, abierto en dev local
        raw_origins = os.getenv("CORS_ORIGINS", "*")
        self.CORS_ORIGINS: list[str] = [
            o.strip() for o in raw_origins.split(",") if o.strip()
        ]


@lru_cache
def get_settings() -> Settings:
    return Settings()
