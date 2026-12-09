"""Main entry point for Aitizen Realm Backend FastAPI Application."""

from collections.abc import AsyncGenerator
from contextlib import asynccontextmanager
import asyncio
from contextlib import suppress

from fastapi import FastAPI

from app.core.config import settings
from app.core.logging import setup_logging
from app.infrastructure.api.v1.observer import router as observer_router
from app.infrastructure.api.dependencies import (
    get_engine_service,
    get_event_bus,
)
from app.infrastructure.api.v1.actions import router as actions_router
from app.infrastructure.api.v1.checkpoints import router as checkpoints_router
from app.infrastructure.api.v1.communications import router as communications_router
from app.infrastructure.api.v1.entities import router as entities_router
from app.infrastructure.api.v1.research import router as research_router
from app.infrastructure.api.v1.simulation import (
    register_event_broadcaster,
)
from app.infrastructure.api.v1.simulation import (
    router as simulation_router,
)
from app.infrastructure.api.v1.society import router as society_router
from app.infrastructure.api.v1.world import router as world_router


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncGenerator[None]:
    """Lifespan context manager for startup and shutdown procedures."""
    # 1. Setup logging
    setup_logging()

    # 2. Register event subscribers (e.g. WebSocket broadcaster)
    event_bus = get_event_bus()
    await register_event_broadcaster(event_bus)

    from app.application.services.recovery_service import restore_recovery
    await restore_recovery()

    from app.application.services.instabox_lease import activity_lease
    lease_task = asyncio.create_task(activity_lease.run())
    try:
        yield
    finally:
        lease_task.cancel()
        with suppress(asyncio.CancelledError):
            await lease_task
        engine_service = get_engine_service()
        await engine_service.stop_simulation()


app = FastAPI(
    title=settings.PROJECT_NAME,
    openapi_url=f"{settings.API_V1_STR}/openapi.json",
    lifespan=lifespan,
)
app.include_router(observer_router, prefix=f"{settings.API_V1_STR}/observer", tags=["observer"])

app.include_router(
    checkpoints_router,
    prefix=f"{settings.API_V1_STR}/checkpoints",
    tags=["checkpoints"],
)


@app.get("/")
def read_root() -> dict[str, str]:
    """Root endpoint returning service identity."""
    return {
        "project": settings.PROJECT_NAME,
        "message": "Welcome to Aitizen Realm Simulation Platform Backend.",
        "status": "online",
    }


app.include_router(
    simulation_router,
    prefix=f"{settings.API_V1_STR}/simulation",
    tags=["simulation"],
)

app.include_router(
    society_router,
    prefix=f"{settings.API_V1_STR}/society",
    tags=["society"],
)

app.include_router(
    research_router,
    prefix=f"{settings.API_V1_STR}/research",
    tags=["research"],
)

app.include_router(
    actions_router,
    prefix=f"{settings.API_V1_STR}/actions",
    tags=["actions"],
)

app.include_router(
    entities_router,
    prefix=f"{settings.API_V1_STR}/entities",
    tags=["entities"],
)

app.include_router(
    communications_router,
    prefix=f"{settings.API_V1_STR}/communications",
    tags=["communications"],
)

app.include_router(
    world_router,
    prefix=f"{settings.API_V1_STR}/world",
    tags=["world"],
)
