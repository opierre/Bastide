"""Pydantic I/O for declared loans and every figure derived from their schedule."""

from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.features.institutions.schemas import InstitutionName

#: The credit product the panel prints on every card. A label, never an engine input.
MortgageKind = Literal["mortgage", "works", "consumer", "auto"]

#: The maths the schedule runs on; mirrors the engine's `RepaymentType`.
RepaymentTypeName = Literal["constant_payment", "interest_only"]

#: `repaid` is user intent, never settled from the schedule: a loan whose last instalment has
#: passed simply reports `remaining_months = 0` until the user flips it.
MortgageStatus = Literal["active", "repaid", "archived"]

# Upper bounds refuse an absurd input with a 422 before the engine or the database fails on it.
#: Every amount fits a 32-bit `Integer` column, PostgreSQL's included.
MAX_AMOUNT_MINOR = 2_147_483_647
#: 100 %.
MAX_RATE_BPS = 10_000
#: 50 years, twice the HCSF limit.
MAX_TERM_MONTHS = 600
MIN_FIRST_PAYMENT = date(1900, 1, 1)
MAX_FIRST_PAYMENT = date(2100, 12, 31)


class MortgageCreate(BaseModel):
    """Payload declaring a loan.

    `currency` is absent: it is the user's, per the one-currency rule (multi-currency
    skill), and a derived figure is absent because nothing derived is stored.
    """

    model_config = ConfigDict(extra="forbid")

    label: str = Field(min_length=1, max_length=255)
    lender: InstitutionName
    kind: MortgageKind
    repayment_type: RepaymentTypeName
    principal_minor: int = Field(gt=0, le=MAX_AMOUNT_MINOR)
    annual_rate_bps: int = Field(ge=0, le=MAX_RATE_BPS)
    insurance_monthly_minor: int = Field(ge=0, le=MAX_AMOUNT_MINOR)
    term_months: int = Field(gt=0, le=MAX_TERM_MONTHS)
    first_payment_date: date = Field(ge=MIN_FIRST_PAYMENT, le=MAX_FIRST_PAYMENT)
    upfront_fees_minor: int = Field(default=0, ge=0, le=MAX_AMOUNT_MINOR)
    property_id: str | None = None


class MortgageUpdate(BaseModel):
    """Patch payload for a loan.

    Omitted fields are left alone; `None` is indistinguishable from absent, as everywhere else in
    this API, so unlinking a property is not expressible here.
    """

    model_config = ConfigDict(extra="forbid")

    label: str | None = Field(default=None, min_length=1, max_length=255)
    lender: InstitutionName | None = None
    kind: MortgageKind | None = None
    repayment_type: RepaymentTypeName | None = None
    principal_minor: int | None = Field(default=None, gt=0, le=MAX_AMOUNT_MINOR)
    annual_rate_bps: int | None = Field(default=None, ge=0, le=MAX_RATE_BPS)
    insurance_monthly_minor: int | None = Field(default=None, ge=0, le=MAX_AMOUNT_MINOR)
    term_months: int | None = Field(default=None, gt=0, le=MAX_TERM_MONTHS)
    first_payment_date: date | None = Field(
        default=None, ge=MIN_FIRST_PAYMENT, le=MAX_FIRST_PAYMENT
    )
    upfront_fees_minor: int | None = Field(default=None, ge=0, le=MAX_AMOUNT_MINOR)
    property_id: str | None = None
    status: MortgageStatus | None = None


class MortgageRead(BaseModel):
    """A loan with the figures the list derives from its schedule, as of today."""

    id: str
    label: str
    lender: str
    property_id: str | None
    kind: MortgageKind
    repayment_type: RepaymentTypeName
    principal_minor: int
    annual_rate_bps: int
    insurance_monthly_minor: int
    term_months: int
    first_payment_date: date
    upfront_fees_minor: int
    status: MortgageStatus
    currency: str
    #: The échéance, insurance excluded.
    monthly_payment_minor: int
    #: The échéance plus insurance: what leaves the account each month.
    total_instalment_minor: int
    #: Capital still owed after every instalment due on or before today.
    outstanding_principal_minor: int
    #: Share of the principal repaid, in basis points (10000 = 100 %).
    paid_principal_pct: int
    remaining_months: int
    #: Null once the last instalment has passed.
    next_payment_on: date | None
    created_at: datetime
    updated_at: datetime


class MortgageDetail(MortgageRead):
    """A loan with its cost totals and indicative TAEG on top of the list figures."""

    total_interest_minor: int
    total_insurance_minor: int
    #: Interest, insurance and upfront fees.
    total_cost_minor: int
    #: Indicative: a real TAEG includes fees the app never sees.
    taeg_bps: int
    last_payment_on: date


#: `year` aggregates the engine's month rows; it is never a second formula.
ScheduleGranularity = Literal["month", "year"]


class ScheduleMonthRow(BaseModel):
    """One instalment, exactly as the engine produced it. `instalment_minor` includes insurance."""

    ordinal: int
    due_on: date
    instalment_minor: int
    interest_minor: int
    principal_minor: int
    insurance_minor: int
    outstanding_after_minor: int


class ScheduleYearRow(BaseModel):
    """The instalments of one calendar year inside the requested window, summed."""

    year: int
    instalment_minor: int
    interest_minor: int
    principal_minor: int
    insurance_minor: int
    #: Capital still owed after the year's last instalment in the window.
    outstanding_after_minor: int


class ScheduleTotals(BaseModel):
    """Sums over the rows returned, whatever the granularity."""

    interest_minor: int
    principal_minor: int
    insurance_minor: int


class ScheduleRead(BaseModel):
    """A window of a loan's schedule, derived per request and stored nowhere."""

    granularity: ScheduleGranularity
    rows: list[ScheduleMonthRow] | list[ScheduleYearRow]
    totals: ScheduleTotals
    currency: str


#: Where the ratio's denominator came from, so the user can check it.
IncomeSource = Literal["declared", "ledger", "unknown"]


class OutstandingPoint(BaseModel):
    """Combined capital still owed across active loans after one month's instalments."""

    #: `YYYY-MM`.
    month: str
    outstanding_minor: int


class LoanEndMarker(BaseModel):
    """The month an active loan's last instalment falls in."""

    mortgage_id: str
    label: str
    #: `YYYY-MM`.
    month: str


class MortgageSummary(BaseModel):
    """Totals over **active** loans, the debt ratio and the combined trajectory.

    `over_limit` is information only: the app makes no lending decisions.
    """

    #: Sum of every active loan's `total_instalment_minor`, insurance included.
    monthly_charge_minor: int
    total_outstanding_minor: int
    total_principal_minor: int
    repaid_pct_bps: int
    #: The soonest upcoming instalment across active loans; null when none remains.
    next_payment_on: date | None
    #: How many active loans have an instalment on `next_payment_on`.
    next_payment_count: int
    debt_ratio_bps: int | None
    monthly_income_minor: int | None
    income_source: IncomeSource
    hcsf_limit_bps: int
    over_limit: bool
    active_count: int
    #: One point per month, earliest first payment to the last instalment of the longest loan.
    outstanding_series: list[OutstandingPoint]
    loan_ends: list[LoanEndMarker]
    currency: str


class SimulationCreate(BaseModel):
    """Payload saving a scenario: inputs only, never a result.

    The mortgage validation minus the loan-only fields (lender, kind, repayment type, dates,
    property link).
    """

    model_config = ConfigDict(extra="forbid")

    label: str = Field(min_length=1, max_length=255)
    property_price_minor: int = Field(gt=0, le=MAX_AMOUNT_MINOR)
    down_payment_minor: int = Field(ge=0, le=MAX_AMOUNT_MINOR)
    principal_minor: int = Field(gt=0, le=MAX_AMOUNT_MINOR)
    annual_rate_bps: int = Field(ge=0, le=MAX_RATE_BPS)
    insurance_monthly_minor: int = Field(ge=0, le=MAX_AMOUNT_MINOR)
    term_months: int = Field(gt=0, le=MAX_TERM_MONTHS)
    upfront_fees_minor: int = Field(default=0, ge=0, le=MAX_AMOUNT_MINOR)


class SimulationUpdate(BaseModel):
    """Patch payload for a scenario; omitted fields are left alone."""

    model_config = ConfigDict(extra="forbid")

    label: str | None = Field(default=None, min_length=1, max_length=255)
    property_price_minor: int | None = Field(default=None, gt=0, le=MAX_AMOUNT_MINOR)
    down_payment_minor: int | None = Field(default=None, ge=0, le=MAX_AMOUNT_MINOR)
    principal_minor: int | None = Field(default=None, gt=0, le=MAX_AMOUNT_MINOR)
    annual_rate_bps: int | None = Field(default=None, ge=0, le=MAX_RATE_BPS)
    insurance_monthly_minor: int | None = Field(default=None, ge=0, le=MAX_AMOUNT_MINOR)
    term_months: int | None = Field(default=None, gt=0, le=MAX_TERM_MONTHS)
    upfront_fees_minor: int | None = Field(default=None, ge=0, le=MAX_AMOUNT_MINOR)


class SimulationRead(BaseModel):
    """A saved scenario's inputs. Its figures come from `/simulations/compute`, never the row."""

    id: str
    label: str
    property_price_minor: int
    down_payment_minor: int
    principal_minor: int
    annual_rate_bps: int
    insurance_monthly_minor: int
    term_months: int
    upfront_fees_minor: int
    currency: str
    created_at: datetime
    updated_at: datetime


class SimulationCompute(BaseModel):
    """Inputs of a stateless simulation; POST only because they travel as a body."""

    model_config = ConfigDict(extra="forbid")

    principal_minor: int = Field(gt=0, le=MAX_AMOUNT_MINOR)
    annual_rate_bps: int = Field(ge=0, le=MAX_RATE_BPS)
    insurance_monthly_minor: int = Field(ge=0, le=MAX_AMOUNT_MINOR)
    term_months: int = Field(gt=0, le=MAX_TERM_MONTHS)
    upfront_fees_minor: int = Field(default=0, ge=0, le=MAX_AMOUNT_MINOR)
    #: Without a price, `cost_over_price_bps` is null rather than 0.
    property_price_minor: int | None = Field(default=None, gt=0, le=MAX_AMOUNT_MINOR)
    down_payment_minor: int | None = Field(default=None, ge=0, le=MAX_AMOUNT_MINOR)
    #: Adds the caller's active loans to the charge side of the ratio, and nothing else.
    include_existing_loans: bool = False


class SimulationYearRow(BaseModel):
    """The simulated instalments of one calendar year, summed from the engine's month rows.

    Capital and interest are split — and insurance kept apart — because the panel stacks exactly
    those and must not derive the split itself.
    """

    year: int
    instalment_minor: int
    interest_minor: int
    principal_minor: int
    insurance_minor: int
    outstanding_after_minor: int


class HcsfReading(BaseModel):
    """The HCSF reference points and where the simulation sits against them — data, never a
    refusal."""

    #: Null when income is unknown: there is no ratio to hold against the limit.
    within_ratio: bool | None
    within_term: bool
    limit_bps: int
    max_term_months: int


class SimulationResult(BaseModel):
    """What a simulated loan costs and how it reads against the HCSF references. Stored nowhere."""

    #: The échéance, insurance excluded.
    monthly_payment_minor: int
    #: The échéance plus insurance.
    total_instalment_minor: int
    total_interest_minor: int
    total_insurance_minor: int
    #: Interest, insurance and upfront fees.
    total_cost_minor: int
    cost_over_price_bps: int | None
    #: Indicative.
    taeg_bps: int
    yearly: list[SimulationYearRow]
    debt_ratio_bps: int | None
    hcsf: HcsfReading
    #: The principal landing the ratio on the limit at this rate, term and insurance ratio.
    max_borrowable_minor: int | None
    #: The instalment still available under the limit, which `max_borrowable_minor` is scaled
    #: from — so a small capacity can be explained by its cause.
    available_instalment_minor: int | None
    currency: str
