class_name MonsoonCalendar
extends RefCounted
## The game's date for the monsoon (decision G-1433): pure logic. A new game starts on 1 November,
## in the northeast monsoon; each time the game clock passes midnight the date moves on a day.
## November and December are the monsoon season: the flood's damage to the roads lasts longer
## then (`RoadDamage`). The date runs on through the year and wraps.

## Day of the year (0 = 1 January) a new game starts on: 1 November.
const START_DAY := 304
const MONTH_DAYS: Array[int] = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
## November and December (month numbers 1-12).
const SEASON_MONTHS: Array[int] = [11, 12]

## Game days since the start.
var days: int = 0
var _last_hour: float = -1.0


## Follow the game clock: a day passes when the hour wraps past midnight. Returns true then.
func follow(hour: float) -> bool:
	var passed := _last_hour >= 0.0 and hour + 12.0 < _last_hour
	_last_hour = hour
	if passed:
		days += 1
	return passed


func day_of_year() -> int:
	return (START_DAY + days) % 365


## 1-12.
func month() -> int:
	var d := day_of_year()
	for i in MONTH_DAYS.size():
		if d < MONTH_DAYS[i]:
			return i + 1
		d -= MONTH_DAYS[i]
	return 12


## 1-31.
func day_of_month() -> int:
	var d := day_of_year()
	for i in MONTH_DAYS.size():
		if d < MONTH_DAYS[i]:
			return d + 1
		d -= MONTH_DAYS[i]
	return 31


func in_season() -> bool:
	return SEASON_MONTHS.has(month())
