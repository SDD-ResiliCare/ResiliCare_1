"""Async database engine and request-scoped sessions."""

from collections.abc import AsyncIterator
from urllib.parse import urlparse

from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from src.settings import get_settings

settings = get_settings()


def _asyncpg_connect_args(database_url: str, disable_prepared_statements: bool) -> dict[str, int]:
    # Supabase's transaction pooler (port 6543) does not support prepared statements.
    parsed = urlparse(database_url)
    if disable_prepared_statements or parsed.port == 6543:
        return {"statement_cache_size": 0, "prepared_statement_cache_size": 0}
    return {}


engine = create_async_engine(
    settings.database_url,
    pool_pre_ping=True,
    pool_size=5,
    max_overflow=10,
    connect_args=_asyncpg_connect_args(
        settings.database_url,
        settings.database_disable_prepared_statements,
    ),
)
AsyncSessionFactory = async_sessionmaker(engine, expire_on_commit=False, autoflush=False)


async def get_database_session() -> AsyncIterator[AsyncSession]:
    async with AsyncSessionFactory() as session:
        try:
            yield session
        except Exception:
            await session.rollback()
            raise
