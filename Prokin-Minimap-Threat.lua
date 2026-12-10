-- Threat differential on nameplates (Plater, or Blizzard's own nameplates without it).
--
-- Each enemy nameplate in combat gets one signed difference between your threat and the actual
-- aggro holder's threat (or the strongest challenger when you hold aggro). Every calculation uses
-- that plate's mob token. Colour follows the separate distance to the aggro-change threshold.
-- Red means you hold aggro; while another unit holds aggro, the colour shifts from green toward
-- orange as your threat approaches theirs. If the holder's value is secret, your scaled threat
-- percentage can still estimate the difference; if your own values are secret too, only your raw
-- threat is shown, marked with '~' so it cannot be mistaken for the differential.
--
-- WoW Forever hides threat numbers from addons for some mobs (see C_Secrets
-- .ShouldUnitThreatValuesBeSecret). Those plates show your own value with a '~' prefix, since a
-- differential cannot be calculated while values are secret.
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
	if value == 0 then
		return '0'
	end
	local sign = value > 0 and '+' or '-'
	return sign .. Threat.Format(math.ceil(math.abs(value)))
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

local function ThreatValueSecret(unit, mob)
	if ValuesSecret(unit, mob) then
		return true
	end
	local ok, _, _, _, _, value = pcall(UnitDetailedThreatSituation, unit, mob)
	return ok and IsSecret(value)
end

-- One unit's place on a mob's threat table, in threat per point of damage, or nil when it is not
-- on the table or the numbers are hidden.
function Threat.Read(unit, mob)
	if not SafeCall(UnitExists, unit) or ValuesSecret(unit, mob) then
		return nil
	end
	local isTanking, status, scaled, raw, value = SafeCall(UnitDetailedThreatSituation, unit, mob)
	if type(value) ~= 'number' or type(status) ~= 'number' then
		return nil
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
		for index = 1, (SafeCall(GetNumGroupMembers) or 0) do
			units[#units + 1] = 'raid' .. index
			units[#units + 1] = 'raidpet' .. index
		end
	elseif IsInGroup() then
		for index = 1, 4 do
			units[#units + 1] = 'party' .. index
			units[#units + 1] = 'partypet' .. index
		end
	end
	return units
end

-- What to show for one mob: the text, and its colour as r, g, b, and font size. nil shows nothing.
function Threat.Differential(mob)
	local me = Threat.Read('player', mob)
	if not me then
		-- The API returns no threat-table row before the player has acted on this mob. Treat that
		-- readable absence as zero so a visible holder still produces a useful per-mob difference.
		if ValuesSecret('player', mob) or not SafeCall(UnitExists, mob) then
			return nil
		end
		local ok, isTanking, status, scaled, raw, value = pcall(UnitDetailedThreatSituation, 'player', mob)
		if not ok or IsSecret(isTanking) or IsSecret(status) or IsSecret(scaled) or IsSecret(raw) or IsSecret(value)
			or status ~= nil or value ~= nil then
			return nil
		end
		me = { unit = 'player', isTanking = false, status = nil, scaled = 0, raw = 0, value = 0 }
	end
	-- With no group and no active pet, there is no other unit to compare against. Show the
	-- player's actual threat as one plain value instead of a signed differential.
	if not IsInGroup() and not IsInRaid() and not SafeCall(UnitExists, 'pet') then
		return Threat.Format(me.value), me.isTanking and 1 or 0.41, me.isTanking and 0.01 or 1, 0, 11
	end

	local holder, nextHighest
	local hiddenOtherThreat = false
	for _, unit in ipairs(Threat.GroupUnits()) do
		if unit ~= 'player' and not SafeCall(UnitIsUnit, unit, 'player') then
			local other = Threat.Read(unit, mob)
			if other then
				if other.isTanking then
					holder = other
				end
				if other.value > 0 and (not nextHighest or other.value > nextHighest.value) then
					nextHighest = other
				end
			elseif SafeCall(UnitExists, unit) and ThreatValueSecret(unit, mob) then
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
		-- Show your lead over the strongest challenger; use the pull threshold for colour only.
		if hiddenOtherThreat then
			return '~' .. Threat.Format(me.value), 1, 0.01, 0, 11
		end
		if not nextHighest then
			local value = Threat.Format(me.value)
			return value, 1, 0.01, 0, 11
		end
		local difference = me.value - nextHighest.value
		-- If this challenger's percentage is unavailable, assume ranged for a conservative colour.
		local pullAt = PullPoint(nextHighest, me, false)
		distance = pullAt and math.max(0, pullAt - nextHighest.value) or 0
		local step = Threat.Step(distance)
		return FormatDifference(difference), 1, 0.01, 0, step.size
	end

	-- The player's scaled threat percentage is already measured against the aggro holder. Use it
	-- when a pet is tanking but the game's API hides the pet's own threat value.
	local pullAt = PullPoint(me, holder, inMelee)
	local holderValue
	if holder then
		holderValue = holder.value
	elseif me.scaled > 0 and me.value > 0 and pullAt then
		-- Recover the holder's threat from the player's scaled pull percentage when its row is
		-- hidden, accounting for the 110%/130% range threshold.
		holderValue = pullAt / (inMelee and Threat.MELEE_PULL or Threat.RANGED_PULL)
	elseif me.value == 0 then
		-- No holder row means this is only your own zero threat, not a calculable differential.
		return '~0', 1, 1, 1, 11
	else
		return nil
	end
	local difference = me.value - holderValue
	-- Colour uses the remaining pull margin; the displayed number is the direct threat delta.
	distance = pullAt and math.max(0, pullAt - me.value) or math.max(0, -difference)
	local step = distance <= 0 and Threat.STEPS[2] or Threat.Step(distance)
	return FormatDifference(difference), step.r, step.g, step.b, step.size
end

-- When the game hides threat numbers, Lua cannot subtract them. Pass the player's own hidden
-- threat value through to the font string as one number marked with '~'.
function Threat.HiddenValues(mob)
	local ok, _, _, _, _, mine = pcall(UnitDetailedThreatSituation, 'player', mob)
	if not ok or (type(mine) ~= 'number' and not IsSecret(mine)) then
		return nil
	end

	local found = { mine = mine }

	local status = SafeCall(UnitThreatSituation, 'player', mob)
	if type(status) ~= 'number' then
		found.r, found.g, found.b = 1, 1, 1
	elseif status >= 2 then
		found.r, found.g, found.b = 1, 0.01, 0
	elseif status == 1 then
		found.r, found.g, found.b = 1, 0.34, 0
	else
		found.r, found.g, found.b = 0.41, 1, 0
	end
	return found
end

-- Writes hidden threat values into a text without reading them, shortened the game's way (1.6K)
-- where the client can do that with hidden numbers.
function Threat.SetHiddenText(text, found)
	local abbreviate = type(AbbreviateNumbers) == 'function' and AbbreviateNumbers or nil
	if abbreviate then
		local okMine, shortMine = pcall(abbreviate, found.mine)
		if okMine then
			text:SetFormattedText('~%s', shortMine)
			return
		end
	end
	text:SetFormattedText('~%.0f', found.mine)
end

--------------------------------------------------------------------------------
-- On the nameplates
--------------------------------------------------------------------------------

local plates = {}   -- nameplate unit token -> true while its plate is shown
local plateCount = 0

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
		return
	end

	local show, r, g, b, size
	local hidden
	if Threat.IsEnabled() and plateCount <= Threat.MAX_PLATES and SafeCall(UnitCanAttack, 'player', unit)
		and not SafeCall(UnitIsPlayer, unit) and not SafeCall(UnitIsDead, unit) and SafeCall(UnitAffectingCombat, unit) then
		show, r, g, b, size = Threat.Differential(unit)
		if not show then
			hidden = Threat.HiddenValues(unit)
		end
	end

	if hidden then
		local text = TextFor(plate)
		if text then
			local font = text:GetFont()
			if font then
				text:SetFont(font, 11, 'OUTLINE')
			end
			Threat.SetHiddenText(text, hidden)
			text:SetTextColor(hidden.r, hidden.g, hidden.b)
			text:Show()
		end
		return
	end
	if not show then
		HideText(plate)
		return
	end
	local text = TextFor(plate)
	if text then
		local font = text:GetFont()
		if font then
			text:SetFont(font, size or 10, 'OUTLINE')
		end
		text:SetText(show)
		text:SetTextColor(r, g, b)
		text:Show()
	end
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
		local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit) or (plate.unitFrame and plate.unitFrame.unit)
		if type(unit) == 'string' and not IsSecret(unit) then
			Threat.OnPlateAdded(unit)
		end
	end
end

-- /pkm threat: each step of the decision for your target, to see why a number does or doesn't show.
function Threat.Diagnose(print)
	local unit = SafeCall(UnitExists, 'target') and 'target' or nil
	print(string.format('Threat differential: %s. Nameplates tracked: %d (limit %d). In combat: %s. Group: %s.',
		Threat.IsEnabled() and 'on' or 'off (Options)', plateCount, Threat.MAX_PLATES,
		tostring(SafeCall(UnitAffectingCombat, 'player') and true or false),
		IsInRaid() and 'raid' or IsInGroup() and 'party' or 'solo'))
	if not unit then
		print('Target an enemy in combat, then run /pkm threat again.')
		return
	end

	local plate = type(C_NamePlate) == 'table' and SafeCall(C_NamePlate.GetNamePlateForUnit, 'target')
	local plateUnit = plate and (plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit))
	print(string.format('Target nameplate: %s (%s). Health bar: %s. Attackable: %s. Mob in combat: %s.',
		plate and 'found' or 'NOT FOUND (turn on enemy nameplates)', tostring(plateUnit),
		plate and plate.unitFrame and plate.unitFrame.healthBar and 'Plater' or (HealthBar(plate) and 'Blizzard') or 'none',
		tostring(SafeCall(UnitCanAttack, 'player', 'target') and true or false), tostring(SafeCall(UnitAffectingCombat, 'target') and true or false)))

	local mob = plateUnit or 'target'
	local secrets = type(C_Secrets) == 'table' and C_Secrets.ShouldUnitThreatValuesBeSecret
	print(string.format('Game hides your threat values for it: %s.', secrets and tostring(SafeCall(secrets, 'player', mob)) or 'no check on this client'))
	local ok, isTanking, status, scaled, raw, value = pcall(UnitDetailedThreatSituation, 'player', mob)
	local function Show(v) if IsSecret(v) then return 'secret' end return tostring(v) end
	print(string.format('Your threat: ok=%s tanking=%s status=%s scaled=%s raw=%s value=%s (reported at %d per damage).',
		tostring(ok), Show(isTanking), Show(status), Show(scaled), Show(raw), Show(value), Threat.VALUE_SCALE))
	for _, other in ipairs(Threat.GroupUnits()) do
		if other ~= 'player' and SafeCall(UnitExists, other) then
			local entry = Threat.Read(other, mob)
			if entry then
				print(string.format('  %s (%s): tanking=%s scaled=%.0f value=%.0f', other, tostring(SafeCall(UnitName, other)), tostring(entry.isTanking), entry.scaled, entry.value))
			else
				local _, otherStatus = pcall(UnitDetailedThreatSituation, other, mob)
				print(string.format('  %s (%s): %s', other, tostring(SafeCall(UnitName, other)),
					(IsSecret(otherStatus) or ValuesSecret(other, mob)) and 'hidden by the game' or 'not on the threat table'))
			end
		end
	end
	local text = Threat.Differential(mob)
	if text then
		if text:sub(1, 1) == '~' then
			print('Shows: ' .. text .. ' (your raw threat only; another unit threat value is hidden).')
		else
			print('Shows: ' .. text)
		end
	elseif Threat.HiddenValues(mob) then
		print('Shows: ~ your raw threat only (the game hides the values needed for a differential).')
	else
		print('Shows: nothing (no readable threat data for your unit or this mob).')
	end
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
