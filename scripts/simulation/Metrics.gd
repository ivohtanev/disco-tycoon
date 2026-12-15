class_name Metrics
extends RefCounted

## Shared counter keys. Keeping them in one place avoids typo-driven
## telemetry bugs.

const POTENTIAL_GROUPS := "potential_groups"
const VISIT_ACCEPTED := "visit_accepted"
const VISIT_REFUSED_BEFORE_ENTRY := "visit_refused_before_entry"
const ARRIVALS := "arrivals"
const REFUSED_AT_DOOR := "refused_at_door"
const SPECIAL_GUESTS := "special_guests"
const SPECIAL_REFUSED := "special_refused"
const CAPACITY_REFUSALS := "capacity_refusals"
const LEFT_NO_CAPACITY := "left_no_capacity"
const LEFT_IMPATIENT := "left_impatient"
const HAPPY_DEPARTURES := "happy_departures"
const UNHAPPY_DEPARTURES := "unhappy_departures"
const SHARED_TABLE_ASSIGNMENTS := "shared_table_assignments"
const VIP_REFUSALS := "vip_refusals"
const SEAT_DECISIONS := "seat_decisions"
const SEAT_WAIT_DECISIONS := "seat_wait_decisions"
const SEAT_LEAVE_DECISIONS := "seat_leave_decisions"
const BAR_ASSIGNMENTS := "bar_assignments"
const TABLE_ASSIGNMENTS := "table_assignments"
const VIP_ASSIGNMENTS := "vip_assignments"

const SEATING_TIME_SUM := "seating_time_sum"
const SEATING_TIME_COUNT := "seating_time_count"
const WAIT_TIME_SUM := "wait_time_sum"
const WAIT_TIME_COUNT := "wait_time_count"
const BLOCKED_PATHS := "blocked_paths"
const POPULARITY_GAINS := "popularity_gains"
const POPULARITY_LOSSES := "popularity_losses"
const PAYMENTS_MADE := "payments_made"
const PAYMENT_VALUE_SUM := "payment_value_sum"
