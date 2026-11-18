import os
from sqlalchemy.ext.asyncio import create_async_engine, async_sessionmaker, AsyncSession
from sqlalchemy.orm import declarative_base
from dotenv import load_dotenv

# Obtiene la ruta absoluta de la carpeta donde está este archivo (BackApiApp)
base_dir = os.path.dirname(os.path.abspath(__file__))
# Construye la ruta exacta al archivo .env
env_path = os.path.join(base_dir, '.env')

# Carga el archivo .env usando la ruta exacta
load_dotenv(dotenv_path=env_path)

DATABASE_URL = os.getenv("DATABASE_URL")

# --- MANTÉN ESTE PRINT PARA VERIFICAR ---
print(f"DEBUG: La URL de la base de datos es: {DATABASE_URL}")

engine = create_async_engine(DATABASE_URL, echo=True)
AsyncSessionLocal = async_sessionmaker(engine, class_=AsyncSession, expire_on_commit=False)
Base = declarative_base()

async def get_db():
    async with AsyncSessionLocal() as session:
        yield session