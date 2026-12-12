"""Idempotent seed of the rich, localized (fr/en) system category catalog.

``categories.name`` stores the i18n key for system rows; the frontend resolves
it to a localized string via its own ARB entries.  The fr/en names below are the catalog's
source of truth for those translations, not persisted columns.

``color`` holds the category's hue slot from ``docs/design/00-design-system.md`` §2.4, which the
app's theme resolves to a colour. Every top-level bucket has a slot of its own, so the panel
reads at a glance, and every child inherits its bucket's slot. Divers, the catch-all, keeps the
neutral ``cat0``. Abonnements is a top-level bucket, not a child of Loisirs, because the design
spec gives it its own slot distinct from Loisirs. It also stays childless: the categorisation
prompt only offers leaves, and the built-in rule pack files every streaming and telecom merchant
under it.

``icon`` is a Fluent UI System Icons name without size or style (§10), one fitting glyph per
entry; the app draws it from the curated set in ``frontend/lib/core/widgets/category_icons.dart``.

System rows are read-only to users, so the seed owns their icon and slot: a boot rewrites both
on a row whose values differ from the catalog's, which is how a restyle reaches every install.

Keys are permanent: rules and rule packs reference categories by key, so an entry is only ever
added, never renamed or moved to another parent. A new entry reaches existing installs through
the idempotent seed at the next boot.
"""

import logging
from dataclasses import dataclass, field
from uuid import uuid4

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.db import SessionFactory
from app.features.categories.models import Category

logger = logging.getLogger(__name__)

# The category hue slots (docs/design/00-design-system.md §2.4).
_LOGEMENT = "cat1"
_ALIMENTATION = "cat2"
_TRANSPORT = "cat3"
_ABONNEMENTS = "cat4"
_LOISIRS = "cat5"
_SANTE = "cat6"
_ACHATS = "cat7"
_FINANCES = "cat8"
_ENFANTS = "cat9"
_ANIMAUX = "cat10"
_DIVERS = "cat0"
_REVENUS = "income"


@dataclass(frozen=True)
class CategorySeed:
    """One system category node: its i18n key, fr/en names, and styling."""

    key: str
    name_fr: str
    name_en: str
    kind: str
    icon: str
    color: str
    children: tuple[CategorySeed, ...] = field(default_factory=tuple)


SYSTEM_CATEGORIES: tuple[CategorySeed, ...] = (
    CategorySeed(
        "category.housing",
        "Logement",
        "Housing",
        "expense",
        "home",
        _LOGEMENT,
        children=(
            CategorySeed("category.housing.rent", "Loyer", "Rent", "expense", "key", _LOGEMENT),
            CategorySeed(
                "category.housing.mortgage",
                "Prêt immobilier",
                "Mortgage",
                "expense",
                "building_bank",
                _LOGEMENT,
            ),
            CategorySeed(
                "category.housing.utilities", "Charges", "Utilities", "expense", "flash", _LOGEMENT
            ),
            CategorySeed(
                "category.housing.home_insurance",
                "Assurance habitation",
                "Home insurance",
                "expense",
                "shield",
                _LOGEMENT,
            ),
            CategorySeed(
                "category.housing.condo_fees",
                "Charges de copropriété",
                "Condo fees",
                "expense",
                "building_skyscraper",
                _LOGEMENT,
            ),
            CategorySeed(
                "category.housing.maintenance",
                "Travaux et entretien",
                "Repairs and maintenance",
                "expense",
                "toolbox",
                _LOGEMENT,
            ),
            CategorySeed(
                "category.housing.home_services",
                "Services à domicile",
                "Home services",
                "expense",
                "broom",
                _LOGEMENT,
            ),
        ),
    ),
    CategorySeed(
        "category.food",
        "Alimentation",
        "Food",
        "expense",
        "food",
        _ALIMENTATION,
        children=(
            CategorySeed(
                "category.food.groceries",
                "Courses",
                "Groceries",
                "expense",
                "cart",
                _ALIMENTATION,
            ),
            CategorySeed(
                "category.food.restaurants",
                "Restaurants",
                "Restaurants",
                "expense",
                "bowl_chopsticks",
                _ALIMENTATION,
            ),
            CategorySeed(
                "category.food.coffee", "Café", "Coffee", "expense", "drink_coffee", _ALIMENTATION
            ),
            CategorySeed(
                "category.food.takeaway",
                "Livraison et à emporter",
                "Takeaway and delivery",
                "expense",
                "box",
                _ALIMENTATION,
            ),
            CategorySeed(
                "category.food.canteen",
                "Cantine",
                "Canteen",
                "expense",
                "food_toast",
                _ALIMENTATION,
            ),
        ),
    ),
    CategorySeed(
        "category.transport",
        "Transport",
        "Transport",
        "expense",
        "vehicle_car",
        _TRANSPORT,
        children=(
            CategorySeed(
                "category.transport.fuel",
                "Carburant",
                "Fuel",
                "expense",
                "drop",
                _TRANSPORT,
            ),
            CategorySeed(
                "category.transport.public_transit",
                "Transports en commun",
                "Public transit",
                "expense",
                "vehicle_bus",
                _TRANSPORT,
            ),
            CategorySeed(
                "category.transport.parking",
                "Stationnement",
                "Parking",
                "expense",
                "vehicle_car_parking",
                _TRANSPORT,
            ),
            CategorySeed(
                "category.transport.car_maintenance",
                "Entretien auto",
                "Car maintenance",
                "expense",
                "wrench",
                _TRANSPORT,
            ),
            CategorySeed(
                "category.transport.car_insurance",
                "Assurance auto",
                "Car insurance",
                "expense",
                "shield_checkmark",
                _TRANSPORT,
            ),
            CategorySeed(
                "category.transport.tolls",
                "Péages",
                "Tolls",
                "expense",
                "map",
                _TRANSPORT,
            ),
            CategorySeed(
                "category.transport.taxi",
                "Taxi et VTC",
                "Taxi and ride-hailing",
                "expense",
                "vehicle_cab",
                _TRANSPORT,
            ),
            CategorySeed(
                "category.transport.rental",
                "Location de véhicule",
                "Vehicle rental",
                "expense",
                "vehicle_car_profile",
                _TRANSPORT,
            ),
        ),
    ),
    CategorySeed(
        "category.health",
        "Santé",
        "Health",
        "expense",
        "briefcase_medical",
        _SANTE,
        children=(
            CategorySeed(
                "category.health.doctor",
                "Médecin",
                "Doctor",
                "expense",
                "doctor",
                _SANTE,
            ),
            CategorySeed(
                "category.health.pharmacy",
                "Pharmacie",
                "Pharmacy",
                "expense",
                "pill",
                _SANTE,
            ),
            CategorySeed(
                "category.health.insurance",
                "Mutuelle",
                "Health insurance",
                "expense",
                "shield_add",
                _SANTE,
            ),
            CategorySeed(
                "category.health.dentist",
                "Dentiste",
                "Dentist",
                "expense",
                "emoji",
                _SANTE,
            ),
            CategorySeed(
                "category.health.optician",
                "Optique",
                "Optician",
                "expense",
                "glasses",
                _SANTE,
            ),
        ),
    ),
    CategorySeed(
        "category.leisure",
        "Loisirs",
        "Leisure",
        "expense",
        "tent",
        _LOISIRS,
        children=(
            CategorySeed(
                "category.leisure.outings",
                "Sorties",
                "Outings",
                "expense",
                "ticket_diagonal",
                _LOISIRS,
            ),
            CategorySeed(
                "category.leisure.travel", "Voyages", "Travel", "expense", "airplane", _LOISIRS
            ),
            CategorySeed(
                "category.leisure.accommodation",
                "Hébergement",
                "Accommodation",
                "expense",
                "bed",
                _LOISIRS,
            ),
            CategorySeed(
                "category.leisure.sports",
                "Sport",
                "Sports",
                "expense",
                "dumbbell",
                _LOISIRS,
            ),
            CategorySeed(
                "category.leisure.culture",
                "Culture",
                "Culture",
                "expense",
                "book_open",
                _LOISIRS,
            ),
        ),
    ),
    CategorySeed(
        "category.subscriptions",
        "Abonnements",
        "Subscriptions",
        "expense",
        "arrow_sync",
        _ABONNEMENTS,
    ),
    CategorySeed(
        "category.shopping",
        "Achats",
        "Shopping",
        "expense",
        "shopping_bag",
        _ACHATS,
        children=(
            CategorySeed(
                "category.shopping.clothing",
                "Vêtements",
                "Clothing",
                "expense",
                "clothes_hanger",
                _ACHATS,
            ),
            CategorySeed(
                "category.shopping.electronics",
                "Électronique",
                "Electronics",
                "expense",
                "phone_laptop",
                _ACHATS,
            ),
            CategorySeed(
                "category.shopping.home",
                "Maison",
                "Home",
                "expense",
                "seat",
                _ACHATS,
            ),
            CategorySeed(
                "category.shopping.personal_care",
                "Beauté et soins",
                "Personal care",
                "expense",
                "cut",
                _ACHATS,
            ),
            CategorySeed(
                "category.shopping.gifts",
                "Cadeaux",
                "Gifts",
                "expense",
                "gift",
                _ACHATS,
            ),
        ),
    ),
    CategorySeed(
        "category.finance",
        "Finances",
        "Finances",
        "expense",
        "wallet",
        _FINANCES,
        children=(
            CategorySeed(
                "category.finance.bank_fees",
                "Frais bancaires",
                "Bank fees",
                "expense",
                "receipt",
                _FINANCES,
            ),
            CategorySeed(
                "category.finance.taxes",
                "Impôts",
                "Taxes",
                "expense",
                "building_government",
                _FINANCES,
            ),
            CategorySeed(
                "category.finance.savings",
                "Épargne",
                "Savings",
                "transfer",
                "savings",
                _FINANCES,
            ),
            # The one debit a deferred-debit card makes on the current account each month. A
            # transfer, because the purchases it settles are already booked one by one on the
            # card's own account — counting the lump sum too would double the month's spending.
            CategorySeed(
                "category.finance.card_settlement",
                "Règlement carte différée",
                "Deferred card settlement",
                "transfer",
                "payment",
                _FINANCES,
            ),
            CategorySeed(
                "category.finance.interest",
                "Intérêts",
                "Interest",
                "income",
                "calculator",
                _FINANCES,
            ),
            # A transfer, like savings: money moved to a brokerage or life-insurance contract
            # still belongs to the user, so it is not spending.
            CategorySeed(
                "category.finance.investments",
                "Investissements",
                "Investments",
                "transfer",
                "data_trending",
                _FINANCES,
            ),
            CategorySeed(
                "category.finance.loans",
                "Remboursement de crédit",
                "Loan repayment",
                "expense",
                "money_hand",
                _FINANCES,
            ),
        ),
    ),
    CategorySeed(
        "category.income",
        "Revenus",
        "Income",
        "income",
        "money",
        _REVENUS,
        children=(
            CategorySeed(
                "category.income.salary", "Salaire", "Salary", "income", "briefcase", _REVENUS
            ),
            # A pension and a dividend are ordinary income a user categorises beside a salary.
            CategorySeed(
                "category.income.pension",
                "Retraite",
                "Pension",
                "income",
                "beach",
                _REVENUS,
            ),
            CategorySeed(
                "category.income.dividends",
                "Dividendes",
                "Dividends",
                "income",
                "coin_multiple",
                _REVENUS,
            ),
            CategorySeed(
                "category.income.refunds",
                "Remboursements",
                "Refunds",
                "income",
                "arrow_counterclockwise",
                _REVENUS,
            ),
            CategorySeed(
                "category.income.benefits",
                "Allocations et aides",
                "Benefits",
                "income",
                "people_community",
                _REVENUS,
            ),
            CategorySeed(
                "category.income.rental",
                "Revenus locatifs",
                "Rental income",
                "income",
                "building",
                _REVENUS,
            ),
            CategorySeed(
                "category.income.sales",
                "Ventes",
                "Sales",
                "income",
                "tag",
                _REVENUS,
            ),
            CategorySeed(
                "category.income.other",
                "Autres revenus",
                "Other income",
                "income",
                "add_circle",
                _REVENUS,
            ),
        ),
    ),
    CategorySeed(
        "category.other",
        "Divers",
        "Other",
        "expense",
        "shapes",
        _DIVERS,
        children=(
            CategorySeed(
                "category.other.uncategorized",
                "Non catégorisé",
                "Uncategorized",
                "expense",
                "question_circle",
                _DIVERS,
            ),
            # Cash leaves the account for an unknowable purpose, so a withdrawal is a category
            # in its own right rather than a guess at what the cash was later spent on. This is
            # the one operation type a rule can name outright ("RETRAIT DAB" is unambiguous on a
            # French statement); transfers deliberately get no equivalent, because a `VIR EMIS`
            # is as likely to be a reimbursement for theatre tickets as a movement between the
            # user's own accounts, and only the user knows which.
            CategorySeed(
                "category.other.cash",
                "Retraits espèces",
                "Cash withdrawals",
                "expense",
                "currency_dollar_euro",
                _DIVERS,
            ),
            CategorySeed(
                "category.other.donations",
                "Dons",
                "Donations",
                "expense",
                "heart",
                _DIVERS,
            ),
        ),
    ),
    CategorySeed(
        "category.children",
        "Enfants",
        "Children",
        "expense",
        "balloon",
        _ENFANTS,
        children=(
            CategorySeed(
                "category.children.childcare",
                "Garde d’enfants",
                "Childcare",
                "expense",
                "home_heart",
                _ENFANTS,
            ),
            CategorySeed(
                "category.children.school",
                "Scolarité",
                "Schooling",
                "expense",
                "backpack",
                _ENFANTS,
            ),
            CategorySeed(
                "category.children.activities",
                "Activités enfants",
                "Kids’ activities",
                "expense",
                "puzzle_piece",
                _ENFANTS,
            ),
        ),
    ),
    CategorySeed(
        "category.pets",
        "Animaux",
        "Pets",
        "expense",
        "animal_paw_print",
        _ANIMAUX,
        children=(
            CategorySeed(
                "category.pets.food",
                "Alimentation animaux",
                "Pet food",
                "expense",
                "food_chicken_leg",
                _ANIMAUX,
            ),
            CategorySeed(
                "category.pets.vet",
                "Vétérinaire",
                "Vet",
                "expense",
                "animal_dog",
                _ANIMAUX,
            ),
        ),
    ),
)


def ensure_system_categories(db: Session) -> int:
    """Insert the missing system categories, skipping any i18n key that already exists.

    The existing catalog is read in one query and new rows get their ids up front, so a boot
    against an already-seeded database costs a single SELECT rather than one per entry.

    A system row that already exists takes the catalog's current icon and slot when they differ:
    users can't edit system rows, so the catalog is the only source of their styling.

    Leaves the transaction open, so a caller that is already in one — the database reset, which
    empties a profile and restores the catalog atomically — commits the whole thing once.

    Returns:
        How many rows were added.
    """
    existing = {
        row.name: row for row in db.scalars(select(Category).where(Category.is_system.is_(True)))
    }
    created = 0

    def ensure(seed: CategorySeed, parent_id: str | None) -> str:
        nonlocal created
        row = existing.get(seed.key)
        if row is not None:
            # Assigned only on a change, so a boot on an up-to-date catalog writes nothing.
            if row.icon != seed.icon:
                row.icon = seed.icon
            if row.color != seed.color:
                row.color = seed.color
            return row.id
        category_id = str(uuid4())
        db.add(
            Category(
                id=category_id,
                user_id=None,
                parent_id=parent_id,
                name=seed.key,
                kind=seed.kind,
                icon=seed.icon,
                color=seed.color,
                is_system=True,
            )
        )
        created += 1
        return category_id

    for group in SYSTEM_CATEGORIES:
        parent_id = ensure(group, parent_id=None)
        for child in group.children:
            ensure(child, parent_id=parent_id)
    db.flush()
    return created


def seed_categories(db: Session) -> int:
    """Insert the system category catalog and commit; return how many rows were added."""
    created = ensure_system_categories(db)
    db.commit()
    return created


def seed_system_categories(session_factory: SessionFactory) -> int:
    """Ensure the system catalog exists at startup; return how many rows this call created.

    The catalog is global (`user_id = None`), not per-user, so there is no registration hook it
    naturally belongs to and no migration that could carry it without duplicating the catalog in
    SQL. Startup is the one place guaranteed to run before anything can reference a category —
    and every reference matters: the rule engine assigns these ids, `from-transaction` targets
    them, and rule packs resolve their `category_key` against them.

    Safe to run on every boot: `ensure_system_categories` skips keys that already exist, which is
    also how a catalog entry added in a later release reaches installs seeded before it, and
    restyles an existing row whose icon or slot the catalog has since changed.
    """
    db = session_factory()
    try:
        created = seed_categories(db)
    finally:
        db.close()
    if created:
        logger.info("Seeded %d system categor%s.", created, "y" if created == 1 else "ies")
    return created
