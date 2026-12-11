-- Threat differential on nameplates (Plater, or Blizzard's own nameplates without it).
--
-- Each enemy nameplate in combat gets the positive whole-number difference between your threat
-- and the highest-threat other unit on that mob, or zero if no other unit has threat. Colour identifies who has aggro
-- and follows distance to the aggro-change threshold. If exact subtraction is restricted, display
-- Blizzard's relative-threat percentage instead of hiding the value.
--
-- WoW Forever hides threat numbers from addons for some mobs (see C_Secrets
-- .ShouldUnitThreatValuesBeSecret). Exact subtraction is impossible for secret values; in those
-- cases show Blizzard's relative-threat percentage using the built-in text formatting path.
--
-- The scaled percentage, pull thresholds, colour steps and nameplate limit follow Zyin's
-- "Threat to Aggro on Nameplates" WeakAura (https://wago.io/8UfXpy5hB), written anew here. The
-- 110%/130% fallback, range test and number format follow ThreatClassic2 (MIT License,
-- Copyright (c) 2019 Alexander Burt (Es / EsreverWoW) and ThreatClassic2 contributors). The
-- notices are in README.md's Credits.

local Threat = _G.ProkinMinimapThreat or {}
_G.ProkinMinimapThreat = Threat

local INTERFACE_VERSION = select(4, GetBuildInfo()) or 0
-- Classic and TBC report threat at 100 per point of damage; WoW Forever and retail at 1.
Threat.VALUE_SCALE = (INTERFACE_VERSION >= 16000 and INTERFACE_VERSION < 20000 or INTERFACE_VERSION >= 100000) and 1 or 100

Threat.UPDATE_EVERY = 0.25       -- seconds between refreshes while in combat
Threat.UPDATE_EVERY_RAID = 0.5   -- ... and in a raid, where each plate checks more people
Threat.MELEE_PULL = 1.1          -- you pull aggro at 110% of the tank's threat in melee range
Threat.RANGED_PULL = 1.3         -- ... and 130% at range
Threat.RANGED_RATIO = 1.2        -- raw / scaled threat above this means out of melee range
Threat.MAX_PLATES = 40           -- more nameplates than this showing: draw nothing (AoE farming)
-- Colour and font size by how far the next pull is, in threat (1 per point of damage).
Threat.STEPS = {
	{ below = 0, r = 1, g = 0.01, b = 0, size = 14 },          -- it has happened
	{ below = 1000, r = 1, g = 0.34, b = 0, size = 13 },       -- very close
	{ below = 4000, r = 1, g = 0.91, b = 0, size = 12 },       -- close
	{ below = 10000, r = 0.41, g = 1, b = 0, size = 11 },      -- comfortable
	{ below = math.huge, r = 0.41, g = 1, b = 0, size = 10 },  -- far away
}

local function IsSecret(value)
	if type(issecretvalue) ~= 'function' then
		return false
	end
	local ok, secret = pcall(issecretvalue, value)
	return not ok or secret == true
end

local function Value(value)
	if IsSecret(value) then
		return nil
	end
	return value
end

local function SafeCall(fn, ...)
	if type(fn) ~= 'function' then
		return nil
	end
	local ok, a, b, c, d, e = pcall(fn, ...)
	if not ok then
		return nil
	end
	return Value(a), Value(b), Value(c), Value(d), Value(e)
end

function Threat.IsEnabled()
	return type(ProkinMinimapDB) ~= 'table' or ProkinMinimapDB.showThreatDifferential ~= false
end

-- Short numbers: 850, 1.2k, 6k, 15k, 2.3m.
function Threat.Format(value)
	value = math.floor(value + 0.5)
	local text
	if value >= 1e7 then
		text = string.format('%dm', math.floor(value / 1e6))
	elseif value >= 1e6 then
		text = string.format('%.1fm', math.floor(value / 1e5) / 10)
	elseif value >= 1e4 then
		text = string.format('%dk', math.floor(value / 1e3))
	elseif value >= 1e3 then
		text = string.format('%.1fk', math.floor(value / 1e2) / 10)
	else
		text = string.format('%d', value)
	end
	return (text:gsub('%.0([km])$', '%1'))
end

local function FormatDifference(value)
	return string.format('%d', math.floor(math.abs(value) + 0.5))
end

function Threat.Step(distance)
	if distance <= 0 then
		return Threat.STEPS[1] -- reaching the pull point is pulling
	end
	for _, step in ipairs(Threat.STEPS) do
		if distance < step.below then
			return step
		end
	end
	return Threat.STEPS[#Threat.STEPS]
end

-- Whether the game will hide this pair's threat numbers.
local function ValuesSecret(unit, mob)
	local secrets = type(C_Secrets) == 'table' and C_Secrets or nil
	if secrets and secrets.ShouldUnitThreatValuesBeSecret then
		return SafeCall(secrets.ShouldUnitThreatValuesBeSecret, unit, mob) == true
	end
	return false
end

-- One unit's place on a mob's threat table, in threat per point of damage, or nil when it is not
-- on the table or the numbers are hidden.
function Threat.Read(unit, mob)
	if not SafeCall(UnitExists, unit) then
		return nil, 'unit-unavailable'
	end
	if ValuesSecret(unit, mob) then
		return nil, 'threat-values-secret'
	end
	local ok, isTanking, status, scaled, raw, value = pcall(UnitDetailedThreatSituation, unit, mob)
	if not ok then
		return nil, 'threat-api-error'
	end
	if IsSecret(isTanking) or IsSecret(status) or IsSecret(scaled) or IsSecret(raw) or IsSecret(value) then
		return nil, 'threat-api-returned-secret'
	end
	if status == nil and value == nil then
		return nil, 'no-threat-row'
	end
	if type(value) ~= 'number' or type(status) ~= 'number' then
		return nil, 'incomplete-threat-row'
	end
	return { unit = unit, isTanking = isTanking == true or status >= 2, status = status, scaled = scaled or 0, raw = raw or 0, value = value / Threat.VALUE_SCALE }
end

-- The threat at which this unit pulls aggro. The scaled percentage is the share of that point it
-- has reached, so the point follows from it, range included. Very small threat rounds the
-- percentage to 0, so then it is the tank's threat at 110% in melee or 130% at range.
local function PullPoint(entry, tank, inMelee)
	if entry.scaled > 0 and entry.value > 0 then
		return entry.value * 100 / entry.scaled
	end
	if tank and tank.value > 0 then
		return tank.value * (inMelee and Threat.MELEE_PULL or Threat.RANGED_PULL)
	end
end

-- The player, their pet, and everyone in the group with their pets.
function Threat.GroupUnits()
	local units = { 'player', 'pet' }
	if IsInRaid() then
		local playerRaidIndex = SafeCall(UnitInRaid, 'player')
		for index = 1, (SafeCall(GetNumGroupMembers) or 0) do
			if index ~= playerRaidIndex then
				units[#units + 1] = 'raid' .. index
				units[#units + 1] = 'raidpet' .. index
			end
		end
	elseif IsInGroup() then
		for index = 1, 4 do
			units[#units + 1] = 'party' .. index
			units[#units + 1] = 'partypet' .. index
		end
	end
	return units
end

-- Secret threat values cannot be subtracted in addon Lua. When the exact delta is blocked,
-- display Blizzard's own relative-threat percentage directly through FontString formatting.
local function ThreatPercentageFallback(mob, blockedReason)
	local status = SafeCall(UnitThreatSituation, 'player', mob)
	local isTanking = type(status) == 'number' and status >= 2
	local percent, mode, hasPercent
	if isTanking and type(UnitThreatPercentageOfLead) == 'function' then
		local ok, leadPercent = pcall(UnitThreatPercentageOfLead, 'player', mob)
		if ok and (type(leadPercent) == 'number' or IsSecret(leadPercent)) then
			percent, mode, hasPercent = leadPercent, 'lead', true
		end
	end
	if not hasPercent then
		local ok, _, _, _, rawPercent = pcall(UnitDetailedThreatSituation, 'player', mob)
		if ok and (type(rawPercent) == 'number' or IsSecret(rawPercent)) then
			percent, mode, hasPercent = rawPercent, 'raw', true
		end
	end
	if not hasPercent then
		return nil, blockedReason
	end
	local step
	if type(status) == 'number' and status >= 2 then
		step = Threat.STEPS[1]
	elseif status == 1 then
		step = Threat.STEPS[2]
	elseif status == 0 then
		step = Threat.STEPS[4]
	else
		step = Threat.STEPS[3]
	end
	return { kind = 'threat-percentage', value = percent, mode = mode }, step.r, step.g, step.b, step.size,
		'shown-' .. mode .. '-percentage-fallback'
end

-- What to show for one mob: the text, and its colour as r, g, b, and font size. nil shows nothing.
function Threat.Differential(mob)
	local me = Threat.Read('player', mob)
	if not me then
		-- The API returns no threat-table row before the player has acted on this mob. Treat that
		-- readable absence as zero so a visible holder still produces a useful per-mob difference.
		if ValuesSecret('player', mob) or not SafeCall(UnitExists, mob) then
			local reason = ValuesSecret('player', mob) and 'player-threat-values-secret' or 'mob-unit-unavailable'
			if reason == 'player-threat-values-secret' then
				local fallback, r, g, b, size, fallbackReason = ThreatPercentageFallback(mob, reason)
				if fallback then return fallback, r, g, b, size, fallbackReason end
			end
			return nil, reason
		end
		local ok, isTanking, status, scaled, raw, value = pcall(UnitDetailedThreatSituation, 'player', mob)
		if not ok then
			return nil, 'player-threat-api-error'
		end
		if IsSecret(isTanking) or IsSecret(status) or IsSecret(scaled) or IsSecret(raw) or IsSecret(value) then
			local fallback, r, g, b, size, fallbackReason = ThreatPercentageFallback(mob, 'player-threat-api-returned-secret')
			if fallback then return fallback, r, g, b, size, fallbackReason end
			return nil, 'player-threat-api-returned-secret'
		end
		if status ~= nil or value ~= nil then
			return nil, 'player-threat-row-incomplete'
		end
		me = { unit = 'player', isTanking = false, status = nil, scaled = 0, raw = 0, value = 0 }
	end

	local highestOther
	local hiddenOtherThreat = false
	for _, unit in ipairs(Threat.GroupUnits()) do
		if unit ~= 'player' then
			local other, otherReadReason = Threat.Read(unit, mob)
			if other then
				if other.value > 0 and (not highestOther or other.value > highestOther.value) then
					highestOther = other
				end
			elseif SafeCall(UnitExists, unit) and otherReadReason ~= 'no-threat-row' then
				hiddenOtherThreat = true
			end
		end
	end

	local inMelee = SafeCall(CheckInteractDistance, mob, 3)
	if inMelee == nil then
		inMelee = not (me.scaled > 0 and me.raw / me.scaled > Threat.RANGED_RATIO)
	end
	local distance
	if me.isTanking then
		-- The mob targets you, but another unit may still have threat. Compare against the strongest
		-- other unit on this mob; absent threat rows mean zero. Keep your aggro color red.
		if hiddenOtherThreat then
			local fallback, r, g, b, size, fallbackReason = ThreatPercentageFallback(mob, 'other-unit-threat-unreadable')
			if fallback then return fallback, r, g, b, size, fallbackReason end
			return nil, 'other-unit-threat-unreadable'
		end
		return FormatDifference(me.value - (highestOther and highestOther.value or 0)), 1, 0.01, 0, Threat.STEPS[1].size, 'shown-player-has-aggro'
	end

	-- Compare with the highest-threat other unit on this mob. A hidden unit could outrank a
	-- readable one, so do not claim an exact delta when any possible competitor is unreadable.
	if hiddenOtherThreat then
		local fallback, r, g, b, size, fallbackReason = ThreatPercentageFallback(mob, 'aggro-holder-threat-unreadable')
		if fallback then return fallback, r, g, b, size, fallbackReason end
		return nil, 'aggro-holder-threat-unreadable'
	end
	local pullAt = PullPoint(me, highestOther, inMelee)
	local difference = me.value - (highestOther and highestOther.value or 0)
	-- Colour uses the remaining pull margin; the displayed number is the direct threat delta.
	distance = pullAt and math.max(0, pullAt - me.value) or math.max(0, -difference)
	local step = distance <= 0 and Threat.STEPS[2] or Threat.Step(distance)
	return FormatDifference(difference), step.r, step.g, step.b, step.size, highestOther and 'shown-highest-other-unit' or 'shown-zero-comparator'
end

--------------------------------------------------------------------------------
-- On the nameplates
--------------------------------------------------------------------------------

local plates = {}   -- nameplate unit token -> true while its plate is shown
local plateCount = 0
local DEBUG_LOG_LIMIT = 100
local DEBUG_LOG_INTERVAL = 5
local lastDebugReason = {}

local function RecordDebug(unit, reason)
	local db = ProkinMinimapDB
	if type(db) ~= 'table' or db.threatDebugEnabled ~= true then
		return
	end
	local now = SafeCall(GetTime) or 0
	local previous = lastDebugReason[unit]
	if previous and previous.reason == reason and now - previous.time < DEBUG_LOG_INTERVAL then
		return
	end
	lastDebugReason[unit] = { reason = reason, time = now }
	local log = db.threatDebugLog
	if type(log) ~= 'table' then
		log = {}
		db.threatDebugLog = log
	end
	log[#log + 1] = string.format('%.1f %s %s', now, tostring(unit), tostring(reason))
	while #log > DEBUG_LOG_LIMIT do
		table.remove(log, 1)
	end
end

function Threat.SetDebugLogging(enabled)
	if type(ProkinMinimapDB) ~= 'table' then
		return false
	end
	ProkinMinimapDB.threatDebugEnabled = enabled == true
	if enabled then
		ProkinMinimapDB.threatDebugLog = {}
		wipe(lastDebugReason)
	end
	return true
end

function Threat.DebugLoggingStatus()
	local db = ProkinMinimapDB
	local log = type(db) == 'table' and db.threatDebugLog or nil
	return type(db) == 'table' and db.threatDebugEnabled == true or false,
		type(log) == 'table' and #log or 0
end

function Threat.PrintDebugLog(print)
	local _, count = Threat.DebugLoggingStatus()
	local log = type(ProkinMinimapDB) == 'table' and ProkinMinimapDB.threatDebugLog or nil
	print(string.format('Threat debug log: %d entries (showing up to 20 latest).', count))
	if type(log) ~= 'table' or #log == 0 then
		print('No threat debug entries yet. Enable with /pkm threat debug on, then fight a mob.')
		return
	end
	for index = math.max(1, #log - 19), #log do
		print('  ' .. tostring(log[index]))
	end
end

local function PlateUnit(plate)
	return plate and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
		or (plate.unitFrame and plate.unitFrame.unit))
end

-- The health bar to sit beside: Plater's when Plater owns the plate, otherwise Blizzard's.
local function HealthBar(plate)
	local plater = plate and plate.unitFrame
	if plater and plater.healthBar then
		return plater.healthBar
	end
	local blizzard = plate and plate.UnitFrame
	return blizzard and (blizzard.healthBar or blizzard.HealthBar)
end

local function TextFor(plate)
	local bar = HealthBar(plate)
	if not bar then
		return nil
	end
	if not plate.prokinThreatText or plate.prokinThreatBar ~= bar then
		if plate.prokinThreatText then
			plate.prokinThreatText:Hide()
		end
		-- To the right of the health bar, centred on it.
		local text = bar:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
		text:SetPoint('LEFT', bar, 'RIGHT', 4, 0)
		text:SetJustifyH('LEFT')
		plate.prokinThreatText = text
		plate.prokinThreatBar = bar
	end
	return plate.prokinThreatText
end

local function HideText(plate)
	if plate and plate.prokinThreatText then
		plate.prokinThreatText:Hide()
	end
end

function Threat.UpdatePlate(unit)
	local plate = type(C_NamePlate) == 'table' and SafeCall(C_NamePlate.GetNamePlateForUnit, unit)
	if not plate then
		RecordDebug(unit, 'no-nameplate-frame')
		return
	end

	local show, r, g, b, size, reason
	local attackable = SafeCall(UnitCanAttack, 'player', unit)
	local isPlayer = SafeCall(UnitIsPlayer, unit)
	local isDead = SafeCall(UnitIsDead, unit)
	local inCombat = SafeCall(UnitAffectingCombat, unit)
	if not Threat.IsEnabled() then
		reason = 'meter-disabled-in-options'
	elseif plateCount > Threat.MAX_PLATES then
		reason = 'nameplate-limit-exceeded'
	elseif attackable == false then
		reason = 'mob-not-attackable'
	elseif isPlayer == true then
		reason = 'nameplate-is-player'
	elseif isDead == true then
		reason = 'mob-is-dead'
	elseif inCombat == false then
		reason = 'mob-not-in-combat'
	else
		show, r, g, b, size, reason = Threat.Differential(unit)
	end

	if not show then
		RecordDebug(unit, reason or 'differential-returned-no-value')
		HideText(plate)
		return
	end
	local text = TextFor(plate)
	if not text then
		RecordDebug(unit, 'health-bar-not-found')
		HideText(plate)
		return
	end
	local font = text:GetFont()
	if font then
		text:SetFont(font, size or 10, 'OUTLINE')
	end
	if type(show) == 'table' and show.kind == 'threat-percentage' then
		-- SetFormattedText may render the Blizzard-provided secret percentage without exposing it to Lua.
		text:SetFormattedText('%1.0f%%', show.value)
	else
		text:SetText(show)
	end
	text:SetTextColor(r, g, b)
	text:Show()
	RecordDebug(unit, reason or 'shown')
end

function Threat.UpdateAll()
	for unit in pairs(plates) do
		Threat.UpdatePlate(unit)
	end
end

function Threat.OnPlateAdded(unit)
	if type(unit) == 'string' and not IsSecret(unit) and not plates[unit] then
		plates[unit] = true
		plateCount = plateCount + 1
		if plateCount == Threat.MAX_PLATES + 1 then
			Threat.UpdateAll() -- just went over the limit: clear the rest
		else
			Threat.UpdatePlate(unit)
		end
	end
end

function Threat.OnPlateRemoved(unit)
	if type(unit) ~= 'string' or IsSecret(unit) or not plates[unit] then
		return
	end
	plates[unit] = nil
	plateCount = plateCount - 1
	HideText(type(C_NamePlate) == 'table' and SafeCall(C_NamePlate.GetNamePlateForUnit, unit))
end

function Threat.PlateCount()
	return plateCount
end

-- Picks up nameplates already on screen, which got no "added" event: after a login or /reload.
function Threat.ScanPlates()
	local list = type(C_NamePlate) == 'table' and SafeCall(C_NamePlate.GetNamePlates)
	for _, plate in ipairs(type(list) == 'table' and list or {}) do
		local unit = PlateUnit(plate)
		if type(unit) == 'string' and not IsSecret(unit) then
			Threat.OnPlateAdded(unit)
		end
	end
end

-- /pkm threat: each step of the decision for your target, to see why a number does or doesn't show.
function Threat.Diagnose(print)
	local unit = SafeCall(UnitExists, 'target') and 'target' or nil
	local debugEnabled, debugCount = Threat.DebugLoggingStatus()
	print(string.format('Threat differential: %s. Nameplates tracked: %d (limit %d). In combat: %s. Group: %s.',
		Threat.IsEnabled() and 'on' or 'off (Options)', plateCount, Threat.MAX_PLATES,
		tostring(SafeCall(UnitAffectingCombat, 'player') and true or false),
		IsInRaid() and 'raid' or IsInGroup() and 'party' or 'solo'))
	print(string.format('Threat debug logging: %s (%d saved entries). Use /pkm threat debug on|off|log|clear.',
		debugEnabled and 'on' or 'off', debugCount))
	if not unit then
		print('Target an enemy in combat, then run /pkm threat again.')
		return
	end

	local plate = type(C_NamePlate) == 'table' and SafeCall(C_NamePlate.GetNamePlateForUnit, 'target')
	local plateUnit = PlateUnit(plate)
	local healthBar = HealthBar(plate)
	local attackable = SafeCall(UnitCanAttack, 'player', 'target')
	local isPlayer = SafeCall(UnitIsPlayer, 'target')
	local isDead = SafeCall(UnitIsDead, 'target')
	local inCombat = SafeCall(UnitAffectingCombat, 'target')
	print(string.format('Target nameplate: %s (%s). Health bar: %s. Attackable: %s. Dead: %s. Mob in combat: %s. Plate count allowed: %s.',
		plate and 'found' or 'NOT FOUND (turn on enemy nameplates)', tostring(plateUnit),
		plate and plate.unitFrame and plate.unitFrame.healthBar and 'Plater' or (healthBar and 'Blizzard') or 'none',
		tostring(attackable), tostring(isDead), tostring(inCombat),
		plateCount <= Threat.MAX_PLATES and 'yes' or 'no (more than 40 plates)'))

	local mob = plateUnit or 'target'
	local secrets = type(C_Secrets) == 'table' and C_Secrets or nil
	local hidesValues = secrets and secrets.ShouldUnitThreatValuesBeSecret
	local hidesState = secrets and secrets.ShouldUnitThreatStateBeSecret
	print(string.format('Threat access: values secret=%s; threat state secret=%s.',
		hidesValues and tostring(SafeCall(hidesValues, 'player', mob)) or 'API unavailable',
		hidesState and tostring(SafeCall(hidesState, 'player', mob)) or 'API unavailable'))
	local meterTypes = type(Enum) == 'table' and Enum.DamageMeterType or nil
	local hasThreatMeterType = type(meterTypes) == 'table' and type(meterTypes.Threat) == 'number'
	local meterReason = 'C_DamageMeter unavailable'
	if type(C_DamageMeter) == 'table' and type(C_DamageMeter.IsDamageMeterAvailable) == 'function' then
		local ok, available, unavailableReason = pcall(C_DamageMeter.IsDamageMeterAvailable)
		if ok then
			meterReason = available == true and 'available' or tostring(unavailableReason)
		else
			meterReason = 'availability API error'
		end
	end
	print(string.format('Blizzard damage meter: %s; threat session type: %s. Its damage/healing totals are not per-mob threat values.',
		tostring(meterReason), hasThreatMeterType and 'present' or 'not exposed'))
	local ok, isTanking, status, scaled, raw, value = pcall(UnitDetailedThreatSituation, 'player', mob)
	local function Show(v) if IsSecret(v) then return 'secret' end return tostring(v) end
	print(string.format('Your threat: ok=%s tanking=%s status=%s scaled=%s raw=%s value=%s (scale=%d).',
		tostring(ok), Show(isTanking), Show(status), Show(scaled), Show(raw), Show(value), Threat.VALUE_SCALE))
	for _, other in ipairs(Threat.GroupUnits()) do
		if other ~= 'player' and SafeCall(UnitExists, other) then
			local entry, readReason = Threat.Read(other, mob)
			if entry then
				print(string.format('  %s (%s): tanking=%s scaled=%.0f value=%.0f', other, tostring(SafeCall(UnitName, other)), tostring(entry.isTanking), entry.scaled, entry.value))
			else
				print(string.format('  %s: %s (%s)', other, readReason or 'unreadable', tostring(SafeCall(UnitName, other))))
			end
		end
	end
	local text, reason = Threat.Differential(mob)
	if type(text) == 'table' and text.kind == 'threat-percentage' then
		print(string.format('Exact integer delta blocked (%s); display fallback is Blizzard %s threat percentage.',
			tostring(reason or 'restricted values'), tostring(text.mode)))
	elseif text then
		print(string.format('Differential: %s (positive integer); calculation=%s.', text, reason or 'available'))
	else
		print('Differential: NO NUMBER (' .. tostring(reason or 'unknown reason') .. ').')
	end
	local currentReason = reason or (text and 'shown' or 'no-value')
	if not Threat.IsEnabled() then currentReason = 'meter-disabled-in-options'
	elseif not plate then currentReason = 'no-nameplate-frame'
	elseif not healthBar then currentReason = 'health-bar-not-found'
	elseif attackable == false then currentReason = 'mob-not-attackable'
	elseif isPlayer == true then currentReason = 'nameplate-is-player'
	elseif isDead == true then currentReason = 'mob-is-dead'
	elseif inCombat == false then currentReason = 'mob-not-in-combat'
	elseif plateCount > Threat.MAX_PLATES then currentReason = 'nameplate-limit-exceeded'
	end
	print('Nameplate result: ' .. currentReason .. '.')
end

if type(CreateFrame) == 'function' then
	local events = CreateFrame('Frame')
	for _, event in ipairs({ 'NAME_PLATE_UNIT_ADDED', 'NAME_PLATE_UNIT_REMOVED', 'UNIT_THREAT_LIST_UPDATE', 'PLAYER_REGEN_ENABLED', 'PLAYER_REGEN_DISABLED', 'PLAYER_ENTERING_WORLD' }) do
		pcall(events.RegisterEvent, events, event)
	end
	events:SetScript('OnEvent', function(_, event, unit)
		if event == 'NAME_PLATE_UNIT_ADDED' then
			Threat.OnPlateAdded(unit)
		elseif event == 'NAME_PLATE_UNIT_REMOVED' then
			Threat.OnPlateRemoved(unit)
		elseif event == 'UNIT_THREAT_LIST_UPDATE' then
			if type(unit) == 'string' and not IsSecret(unit) and plates[unit] then
				Threat.UpdatePlate(unit)
			end
		elseif event == 'PLAYER_REGEN_ENABLED' then
			Threat.UpdateAll() -- out of combat: clears what was shown
		else
			Threat.ScanPlates() -- a login, /reload or pull: catch plates already on screen
		end
	end)

	-- Threat keeps changing in a fight without an event for every change, so refresh on a timer.
	local elapsedSinceUpdate = 0
	events:SetScript('OnUpdate', function(_, elapsed)
		elapsedSinceUpdate = elapsedSinceUpdate + elapsed
		local every = IsInRaid() and Threat.UPDATE_EVERY_RAID or Threat.UPDATE_EVERY
		if elapsedSinceUpdate < every then
			return
		end
		elapsedSinceUpdate = 0
		if next(plates) and (SafeCall(UnitAffectingCombat, 'player') or SafeCall(InCombatLockdown)) then
			Threat.UpdateAll()
		end
	end)
end
