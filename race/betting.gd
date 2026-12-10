class_name Betting
extends RefCounted
## M5: coins, bets and seasons. Only used when the Race node's betting_enabled /
## seasons_enabled are on (both off by default). Saved between runs in user://wallet.cfg.
##
## Bets: before a race the player stakes coins on one marble, to win (pays WIN_PAYOUT x the
## stake) or, when top-3 bets are on, to finish in the top three (TOP3_PAYOUT x). With fewer
## than MIN_STAKE coins after a race the wallet is topped up to REFILL.
## Seasons: every finished race adds the race points (Race.POINTS) to a season table; after
## season_length races the marble with the most points is champion, a bonus is paid if it
## is the player's, and a new season starts.

const SAVE_PATH := "user://wallet.cfg"
const START_COINS := 100
const REFILL := 50
const MIN_STAKE := 10
## Stake choices; -1 = all in. 0 = no bet.
const STAKES := [0, 10, 25, 50, -1]
const STAKE_NAMES := ["No bet", "10", "25", "50", "All in"]
const WIN_PAYOUT := 6
const TOP3_PAYOUT := 2
## Coins paid when the player's marble wins a season.
const SEASON_BONUS := 100

static var coins := START_COINS
static var season := 1
## Races finished in the current season.
static var season_race := 0
## Season points per marble (8 ints).
static var season_points: Array = [0, 0, 0, 0, 0, 0, 0, 0]
static var _loaded := false
## Off in tests, so they never touch the player's saved wallet.
static var save_enabled := true


static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	coins = maxi(0, int(cfg.get_value("wallet", "coins", START_COINS)))
	season = maxi(1, int(cfg.get_value("season", "number", 1)))
	season_race = maxi(0, int(cfg.get_value("season", "race", 0)))
	var pts: Array = cfg.get_value("season", "points", season_points)
	if pts.size() == 8:
		season_points = pts.duplicate()


static func save() -> void:
	if not save_enabled:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("wallet", "coins", coins)
	cfg.set_value("season", "number", season)
	cfg.set_value("season", "race", season_race)
	cfg.set_value("season", "points", season_points)
	cfg.save(SAVE_PATH)


## Coins a stake choice (index into STAKES) puts down now; 0 if it can't be afforded.
static func stake_amount(choice: int) -> int:
	var s: int = STAKES[clampi(choice, 0, STAKES.size() - 1)]
	if s < 0:
		return coins
	return s if s <= coins else 0


## Takes the stake for a new bet. Returns the bet ({} for no bet).
static func place(marble: int, choice: int, top3: bool) -> Dictionary:
	ensure_loaded()
	var amount := stake_amount(choice)
	if amount <= 0:
		return {}
	coins -= amount
	save()
	return {"marble": marble, "stake": amount, "top3": top3}


## Coins a bet returns for the marble's final place (0 = lost).
static func payout(bet: Dictionary, finish_place: int) -> int:
	if bet.is_empty() or finish_place <= 0:
		return 0
	if bool(bet.top3):
		return int(bet.stake) * TOP3_PAYOUT if finish_place <= 3 else 0
	return int(bet.stake) * WIN_PAYOUT if finish_place == 1 else 0


## Pays out a finished race's bet. Returns {"won": coins paid, "refill": coins topped up}.
static func settle(bet: Dictionary, finish_place: int) -> Dictionary:
	ensure_loaded()
	var won := payout(bet, finish_place)
	coins += won
	var refill := 0
	if coins < MIN_STAKE:
		refill = REFILL - coins
		coins = REFILL
	save()
	return {"won": won, "refill": refill}


## Adds a race's points to the season. When the season is over, returns
## {"season", "champion" (marble index), "points" (the final table), "bonus"} and starts the
## next season; otherwise {}.
static func add_race(race_points: Dictionary, player: int, length: int) -> Dictionary:
	ensure_loaded()
	for i in 8:
		season_points[i] = int(season_points[i]) + int(race_points.get(i, 0))
	season_race += 1
	var out := {}
	if season_race >= length:
		var champ := leader()
		var bonus := SEASON_BONUS if champ == player else 0
		coins += bonus
		out = {"season": season, "champion": champ, "points": season_points.duplicate(), "bonus": bonus}
		season += 1
		season_race = 0
		season_points = [0, 0, 0, 0, 0, 0, 0, 0]
	save()
	return out


## Marble with the most season points (lowest index on a tie).
static func leader() -> int:
	var best := 0
	for i in 8:
		if int(season_points[i]) > int(season_points[best]):
			best = i
	return best
