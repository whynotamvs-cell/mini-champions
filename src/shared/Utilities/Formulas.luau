--!strict
-- Pure formulas derived from Config.Economy. No Roblox services, no side effects.

local Economy = require(script.Parent.Parent.Config.Economy)
local Tracks = require(script.Parent.Parent.Config.Tracks)
local PlayerDataTypes = require(script.Parent.Parent.Types.PlayerData)

type Medal = PlayerDataTypes.Medal

local Formulas = {}

-- XP needed to go from `level` to `level + 1`.
function Formulas.xpToNext(level: number): number
	return Economy.Level.BaseXP + Economy.Level.PerLevelXP * level
end

-- Returns level, XP accumulated inside the current level, XP needed for the next level (0 at max level).
function Formulas.levelInfo(xp: number): (number, number, number)
	local remaining = if xp ~= xp or xp < 0 then 0 else math.floor(xp)
	local level = 1
	while level < Economy.Level.MaxLevel do
		local need = Formulas.xpToNext(level)
		if remaining < need then
			return level, remaining, need
		end
		remaining -= need
		level += 1
	end
	return Economy.Level.MaxLevel, remaining, 0
end

function Formulas.levelFromXP(xp: number): number
	local level = Formulas.levelInfo(xp)
	return level
end

-- Club level = upgrades owned + 1 (range 1..9).
function Formulas.clubLevel(upgradesOwned: number): number
	return upgradesOwned + 1
end

-- Medal for a valid finish time on a track (default: Desk Dash). Limits: Economy.Tracks[trackId].
function Formulas.medalForTime(timeMs: number, trackId: string?): Medal
	local timing = (Economy.Tracks :: any)[trackId or "desk"]
	if timing == nil then
		timing = Economy.DashTiming
	end
	if timeMs <= timing.GoldMaxMs then
		return "Gold" :: Medal
	elseif timeMs <= timing.SilverMaxMs then
		return "Silver" :: Medal
	end
	return "Bronze" :: Medal
end

-- Aura of one track from the best finish time: 100 for a slow counted finish (Silver limit or slower), up to
-- 1000 at the anti-cheat minimum time. A pure function of the best time, so it cannot be farmed by repeating
-- runs and is lost only by never finishing. 0 when the track has no finish yet.
function Formulas.auraForTime(timeMs: number, trackId: string): number
	if timeMs ~= timeMs or timeMs <= 0 then
		return 0
	end
	local timing = (Economy.Tracks :: any)[trackId] or Economy.DashTiming
	local span = timing.SilverMaxMs - timing.MinValidTimeMs
	local t = math.clamp((timing.SilverMaxMs - timeMs) / span, 0, 1)
	return 100 + math.floor(900 * t)
end

-- Total Aura of a player: the sum over every track of the Aura of the best time.
function Formulas.auraTotal(data: any): number
	local total = 0
	for _, trackId in Tracks.Order do
		local record = data.Minigames[Tracks.ById[trackId].DataKey]
		if record then
			total += Formulas.auraForTime(record.BestTimeMs, trackId)
		end
	end
	return total
end

-- Aura tier 1..4 (grey, blue, purple, gold) for the colour of the counter above a player.
function Formulas.auraTier(total: number): number
	if total >= 1400 then
		return 4
	elseif total >= 700 then
		return 3
	elseif total >= 200 then
		return 2
	end
	return 1
end

-- Price of upgrade `index` (1-based), or nil when the index does not exist.
function Formulas.upgradePrice(index: number): number?
	local upgrade = Economy.Upgrades[index]
	return if upgrade then upgrade.Price else nil
end

return Formulas
