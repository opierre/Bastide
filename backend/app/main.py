"""FastAPI application factory for the Bastide sidecar."""

import logging
from collections.abc import AsyncIterator
from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from app.core.config import get_settings
from app.core.db import get_session_factory
from app.core.errors import register_exception_handlers
from app.core.seed import seed_system_categories
from app.core.session import SessionTokenMiddleware
from app.features.accounts.router import router as accounts_router
from app.features.auth.router import router as auth_router
from app.features.backup.router import router as backup_router
from app.features.banks.router import router as banks_router
from app.features.categories.router import router as categories_router
from app.features.categorization.router import router as categorization_router
from app.features.categorization.runner import reconcile_orphaned_runs
from app.features.dashboard.router import router as dashboard_router
from app.features.database.router import router as database_router
from app.features.goals.router import router as goals_router
from app.features.health.router import router as health_router
from app.features.imports.router import router as imports_router
from app.features.inference.router import router as inference_router
from app.features.institutions.router import router as institutions_router
from app.features.mortgages.router import router as mortgages_router
from app.features.mortgages.simulations_router import router as simulations_router
from app.features.networth.router import router as networth_router
from app.features.placements.router import router as placements_router
from app.features.properties.router import router as properties_router
from app.features.recurring.router import router as recurring_router
from app.features.rules.router import router as rules_router
from app.features.runs.router import router as runs_router
from app.features.settings.router import router as settings_router
from app.features.transactions.router import router as transactions_router
from app.features.updates.router import router as updates_router

logger = logging.getLogger(__name__)


@asynccontextmanager
async def lifespan(app: FastAPI) -> AsyncIterator[None]:
    """Seed the system categories, then reconcile runs orphaned by the previous process.

    The catalog is seeded first because everything that categorises assigns one of its ids, so
    an unseeded install has a rule engine with nothing to assign. It is global rather than
    per-user, which is why it hangs off startup and not registration, and it is idempotent, so
    this both seeds a fresh install and carries later catalog additions to an existing one.

    A categorisation run executes as an in-process task, so one still `pending`/`running` in
    the database lost its executor when that process stopped. Left alone it
    would show as in flight forever and block every future run behind the one-at-a-time check.

    The session factory is resolved through `dependency_overrides` because startup has no
    request to hang a `Depends` on, and tests must be able to point this at their own database
    exactly as they do for the routes.
    """
    provider = app.dependency_overrides.get(get_session_factory, get_session_factory)
    seed_system_categories(provider())
    reconcile_orphaned_runs(provider())
    yield


def create_app() -> FastAPI:
    """Build the FastAPI app: error envelope, session token, local-only CORS, feature routers."""
    settings = get_settings()
    app = FastAPI(title="Bastide", lifespan=lifespan)

    register_exception_handlers(app)

    if settings.session_token:
        app.add_middleware(SessionTokenMiddleware, token=settings.session_token)
    else:
        logger.warning("BASTIDE_SESSION_TOKEN is not set: the API answers any local process.")

    app.add_middleware(
        CORSMiddleware,
        allow_origin_regex=settings.frontend_origin_regex,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )

    app.include_router(health_router)
    app.include_router(auth_router)
    app.include_router(accounts_router)
    app.include_router(banks_router)
    app.include_router(institutions_router)
    app.include_router(imports_router)
    app.include_router(categories_router)
    app.include_router(rules_router)
    app.include_router(transactions_router)
    app.include_router(dashboard_router)
    app.include_router(settings_router)
    app.include_router(backup_router)
    app.include_router(database_router)
    app.include_router(inference_router)
    app.include_router(updates_router)
    app.include_router(categorization_router)
    app.include_router(runs_router)
    app.include_router(recurring_router)
    app.include_router(goals_router)
    app.include_router(mortgages_router)
    app.include_router(simulations_router)
    app.include_router(properties_router)
    app.include_router(networth_router)
    app.include_router(placements_router)

    return app


app = create_app()
