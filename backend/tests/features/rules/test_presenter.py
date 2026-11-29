"""Tests for the read-model presenter: the logo each transaction, series and charge shows.

Every endpoint returning a transaction or a series builds it here, so the logo is tested once,
on rows built in memory, with the user's rules served by a stand-in repository.
"""

from datetime import UTC, date, datetime
from typing import cast

from app.features.recurring.models import RecurringSeries
from app.features.recurring.schemas import UpcomingCharge
from app.features.rules.models import CategorizationRule, RuleLogo
from app.features.rules.presenter import ReadPresenter
from app.features.rules.repository import RuleRepository
from app.features.transactions.models import Transaction

STAMP = datetime(2026, 3, 2, 9, 30, tzinfo=UTC)
CREATED = datetime(2026, 3, 1, tzinfo=UTC)


class _Rules:
    """The user's enabled rules, in priority order, as `RuleRepository` hands them out."""

    def __init__(self, *rules: CategorizationRule) -> None:
        self._rules = list(rules)
        self.loads = 0

    def list_enabled_by_user(self, user_id: str) -> list[CategorizationRule]:
        self.loads += 1
        return self._rules


def _rule(rule_id: str, pattern: str, priority: int = 1, *, logo: bool = True):
    rule = CategorizationRule(
        id=rule_id,
        user_id="user-1",
        priority=priority,
        match_field="description_clean",
        match_type="contains",
        pattern=pattern,
        category_id="category-1",
        enabled=True,
    )
    rule.logo = (
        RuleLogo(rule_id=rule_id, content_type="image/png", updated_at=STAMP) if logo else None
    )
    return rule


def _presenter(rules: _Rules) -> ReadPresenter:
    return ReadPresenter.for_user(cast(RuleRepository, rules), "user-1")


def _transaction(description: str, transaction_id: str = "tx-1") -> Transaction:
    return Transaction(
        id=transaction_id,
        account_id="account-1",
        import_batch_id="batch-1",
        booked_date=date(2026, 2, 5),
        value_date=None,
        amount_minor=-1_399,
        currency="EUR",
        description_raw=description,
        description_clean=description,
        memo=None,
        merchant=None,
        categorization_source="uncategorized",
        categorization_confidence=None,
        needs_review=True,
        fitid=None,
        dedup_hash=f"dedup-{transaction_id}",
        created_at=CREATED,
        updated_at=CREATED,
    )


def _series(series_id: str = "series-1") -> RecurringSeries:
    return RecurringSeries(
        id=series_id,
        user_id="user-1",
        account_id="account-1",
        merchant_key="streamflix",
        label="Streamflix",
        category_id=None,
        cadence="monthly",
        median_interval_days=31,
        expected_amount_minor=-1_399,
        currency="EUR",
        first_seen_date=date(2026, 1, 5),
        last_seen_date=date(2026, 2, 5),
        next_expected_date=date(2026, 3, 5),
        occurrence_count=2,
        status="detected",
        is_manual=False,
        archived=False,
        price_change_minor=None,
        price_changed_at=None,
        created_at=CREATED,
        updated_at=CREATED,
    )


# --- transactions --------------------------------------------------------------------------


def test_a_transaction_gets_its_rules_logo() -> None:
    read = _presenter(_Rules(_rule("rule-1", "CINEMA"))).transaction(_transaction("CINEMA LUMIERE"))

    assert (read.logo_rule_id, read.logo_updated_at) == ("rule-1", STAMP)
    assert read.amount_minor == -1_399


def test_no_matching_rule_no_logo() -> None:
    read = _presenter(_Rules(_rule("rule-1", "CINEMA"))).transaction(
        _transaction("BOULANGERIE DU COIN")
    )

    assert (read.logo_rule_id, read.logo_updated_at) == (None, None)


def test_a_rule_without_a_logo_leaves_the_monogram() -> None:
    read = _presenter(_Rules(_rule("rule-1", "CINEMA", logo=False))).transaction(
        _transaction("CINEMA LUMIERE")
    )

    assert read.logo_rule_id is None


def test_the_first_matching_rule_with_a_logo_wins_in_priority_order() -> None:
    rules = _Rules(
        _rule("no-logo", "CINEMA", 1, logo=False),  # matches first, but has no logo
        _rule("second", "CINEMA LUM", 2),
        _rule("third", "LUMIERE", 3),
    )

    assert _presenter(rules).transaction(_transaction("CINEMA LUMIERE")).logo_rule_id == "second"


def test_the_rules_load_once_for_many_rows() -> None:
    rules = _Rules(_rule("rule-1", "CINEMA"))

    reads = _presenter(rules).transactions(
        [_transaction("CINEMA LUMIERE", "tx-1"), _transaction("CINEMA ODEON", "tx-2")]
    )

    assert [read.id for read in reads] == ["tx-1", "tx-2"]
    assert {read.logo_rule_id for read in reads} == {"rule-1"}
    assert rules.loads == 1


# --- series and charges --------------------------------------------------------------------


def test_a_series_shows_its_latest_charges_logo() -> None:
    presenter = _presenter(_Rules(_rule("rule-1", "STREAMFLIX")))

    [read] = presenter.series([_series()], {"series-1": _transaction("STREAMFLIX")})

    assert (read.id, read.label) == ("series-1", "Streamflix")
    assert (read.logo_rule_id, read.logo_updated_at) == ("rule-1", STAMP)


def test_a_series_without_a_charge_shows_no_logo() -> None:
    [read] = _presenter(_Rules(_rule("rule-1", "STREAMFLIX"))).series([_series()], {})

    assert read.logo_rule_id is None


def test_an_upcoming_charge_takes_the_logo_of_its_subject() -> None:
    charge = UpcomingCharge(
        series_id="series-1", label="Streamflix", amount_minor=-1_399, due_on=date(2026, 3, 5)
    )

    _presenter(_Rules(_rule("rule-1", "STREAMFLIX"))).attach_logo(
        charge, _transaction("STREAMFLIX")
    )

    assert (charge.logo_rule_id, charge.logo_updated_at) == ("rule-1", STAMP)
