extends RefCounted
## Converts simulation seconds to the fixed mission calendar in UTC.

const START_UNIX := 16031087922 # 2478-01-01 23:58:42 UTC
const MAX_EPOCH := 3155760000.0
const SECONDS_PER_DAY := 86400.0
const START_DAY_OFFSET := float(START_UNIX % int(SECONDS_PER_DAY))
const WATCH_START_YEAR := 3250
const WATCH_START_HOUR := 12
const DAYS_PER_CYCLE := 1461
const MONTH_DAYS := [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]


static func next_midnight(epoch: float, watch := false) -> float:
	if not is_finite(epoch) or epoch < 0.0 or epoch >= MAX_EPOCH:
		return -1.0
	var offset := WATCH_START_HOUR * 3600.0 if watch else START_DAY_OFFSET
	var next := (floorf((epoch + offset) / SECONDS_PER_DAY) + 1.0) * SECONDS_PER_DAY - offset
	return next if next <= MAX_EPOCH else -1.0


static func next_minute(epoch: float, watch := false) -> float:
	if not is_finite(epoch) or epoch < 0.0 or epoch >= MAX_EPOCH:
		return -1.0
	var offset := 0.0 if watch else float(START_UNIX % 60)
	var next := (floorf((epoch + offset) / 60.0) + 1.0) * 60.0 - offset
	return minf(next, MAX_EPOCH)


static func shift_month(epoch: float, delta: int, watch := false) -> float:
	var parts := _parts(epoch, watch)
	if parts.is_empty() or delta == 0 or delta < -1200 or delta > 1200:
		return epoch
	var index := int(parts.year) * 12 + int(parts.month) - 1 + delta
	parts.year = floori(float(index) / 12.0)
	parts.month = posmod(index, 12) + 1
	parts.day = mini(int(parts.day), _month_days(int(parts.year), int(parts.month), watch))
	var shifted := _watch_epoch(parts) if watch else float(Time.get_unix_time_from_datetime_dict(parts) - START_UNIX)
	return clampf(shifted, 0.0, MAX_EPOCH)


static func release_index(epoch: float, days: int, seconds_of_day: int) -> int:
	return maxi(0, floori((epoch + START_DAY_OFFSET - seconds_of_day) / (float(days) * SECONDS_PER_DAY)))


static func release_epoch(index: int, days: int, seconds_of_day: int) -> float:
	return maxf(0.0, float(index) * float(days) * SECONDS_PER_DAY + seconds_of_day - START_DAY_OFFSET)


static func stamp(epoch: float, watch := false) -> String:
	var parts := _parts(epoch, watch)
	if parts.is_empty():
		return ""
	return "%s · %s" % [_format_date(parts), _format_clock(parts)]


static func date(epoch: float) -> String:
	var parts := _parts(epoch)
	return "" if parts.is_empty() else _format_date(parts)


static func clock(epoch: float) -> String:
	var parts := _parts(epoch)
	return "" if parts.is_empty() else _format_clock(parts)


static func _parts(epoch: float, watch := false) -> Dictionary:
	# A scheduled deadline can fall after the last saveable instant.
	if not is_finite(epoch) or epoch < 0.0 or epoch > MAX_EPOCH + SECONDS_PER_DAY:
		return {}
	if watch:
		return _watch_parts(epoch)
	return Time.get_datetime_dict_from_unix_time(START_UNIX + floori(epoch))


static func _month_days(year: int, month: int, watch: bool) -> int:
	var leap := year % 4 == 0 and (watch or year % 100 != 0 or year % 400 == 0)
	return MONTH_DAYS[month - 1] + int(month == 2 and leap)


@warning_ignore("integer_division")
static func _watch_parts(epoch: float) -> Dictionary:
	# Begin each cycle with three common years followed by one leap year.
	const CYCLE_YEAR := WATCH_START_YEAR - 1
	var seconds := floori(epoch) + WATCH_START_HOUR * 3600
	var day := 365 + seconds / int(SECONDS_PER_DAY)
	var year := CYCLE_YEAR + (day / DAYS_PER_CYCLE) * 4
	day %= DAYS_PER_CYCLE
	var year_in_cycle := mini(3, day / 365)
	year += year_in_cycle
	day -= year_in_cycle * 365
	var month := 1
	while day >= _month_days(year, month, true):
		day -= _month_days(year, month, true)
		month += 1
	var clock_seconds := seconds % int(SECONDS_PER_DAY)
	return {"year": year, "month": month, "day": day + 1,
		"hour": clock_seconds / 3600, "minute": (clock_seconds / 60) % 60, "second": clock_seconds % 60}


@warning_ignore("integer_division")
static func _watch_epoch(parts: Dictionary) -> float:
	var year := int(parts.year)
	var day := (year - WATCH_START_YEAR) * 365 + (year - 1) / 4 - (WATCH_START_YEAR - 1) / 4
	for month in range(1, int(parts.month)):
		day += _month_days(year, month, true)
	day += int(parts.day) - 1
	return float(day) * SECONDS_PER_DAY + (int(parts.hour) - WATCH_START_HOUR) * 3600 \
		+ int(parts.minute) * 60 + int(parts.second)


static func _format_date(parts: Dictionary) -> String:
	return "%02d.%02d.%04d" % [parts.day, parts.month, parts.year]


static func _format_clock(parts: Dictionary) -> String:
	return "%02d:%02d:%02d" % [parts.hour, parts.minute, parts.second]
