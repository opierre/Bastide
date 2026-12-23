from logging.config import fileConfig

from alembic import context
from sqlalchemy import engine_from_config, pool

from app.core.config import get_settings
from app.core.db import Base, sqlite_url
from app.features.accounts import models as accounts_models  # noqa: F401
from app.features.auth import models as auth_models  # noqa: F401
from app.features.categories import models as categories_models  # noqa: F401
from app.features.categorization import models as categorization_models  # noqa: F401
from app.features.goals import models as goals_models  # noqa: F401
from app.features.imports import models as imports_models  # noqa: F401
from app.features.institutions import models as institutions_models  # noqa: F401
from app.features.mortgages import models as mortgages_models  # noqa: F401
from app.features.networth import models as networth_models  # noqa: F401
from app.features.placements import models as placements_models  # noqa: F401
from app.features.properties import models as properties_models  # noqa: F401
from app.features.recurring import models as recurring_models  # noqa: F401
from app.features.rules import models as rules_models  # noqa: F401
from app.features.settings import models as settings_models  # noqa: F401
from app.features.transactions import models as transactions_models  # noqa: F401

# this is the Alembic Config object, which provides
# access to the values within the .ini file in use.
config = context.config

# Interpret the config file for Python logging.
# This line sets up loggers basically.
if config.config_file_name is not None:
    fileConfig(config.config_file_name)

# Feature models above register their tables on Base.metadata via import.
target_metadata = Base.metadata

# The sidecar's own settings (env-overridable) give the
# DB URL (alembic.ini carries none), so migrations always target the real DB. The app's startup
# migration names its file explicitly instead (`app.core.schema`).
db_path = config.attributes.get("db_path") or get_settings().db_path
config.set_main_option("sqlalchemy.url", sqlite_url(str(db_path)))


def run_migrations_offline() -> None:
    """Run migrations in 'offline' mode.

    This configures the context with just a URL
    and not an Engine, though an Engine is acceptable
    here as well.  By skipping the Engine creation
    we don't even need a DBAPI to be available.

    Calls to context.execute() here emit the given string to the
    script output.

    """
    url = config.get_main_option("sqlalchemy.url")
    context.configure(
        url=url,
        target_metadata=target_metadata,
        literal_binds=True,
        dialect_opts={"paramstyle": "named"},
        render_as_batch=True,
    )

    with context.begin_transaction():
        context.run_migrations()


def run_migrations_online() -> None:
    """Run migrations in 'online' mode.

    In this scenario we need to create an Engine
    and associate a connection with the context.

    """
    connectable = engine_from_config(
        config.get_section(config.config_ini_section, {}),
        prefix="sqlalchemy.",
        poolclass=pool.NullPool,
    )

    with connectable.connect() as connection:
        context.configure(
            connection=connection, target_metadata=target_metadata, render_as_batch=True
        )

        with context.begin_transaction():
            context.run_migrations()


if context.is_offline_mode():
    run_migrations_offline()
else:
    run_migrations_online()
