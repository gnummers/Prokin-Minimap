-- Threat differential on nameplates (Plater, or Blizzard's own nameplates without it).
--
-- Each enemy nameplate in combat gets a number above the right end of its health bar:
--   You are tanking:   how much more threat the next-highest group member must build before they
--                      pull aggro off you, e.g. "+4.2k". Their pull point is read from their own
--                      scaled threat, so it already allows for 110% in melee and 130% at range.
--   You are not:       how much more threat you can build before you pull aggro, e.g. "-850", or a
--                      red "PULL" once you are past it. A "!" means stepping from range into melee
--                      would pull it (aggro moves at 110% in melee, but 130% at range).
-- Colours and size follow how close the next pull is, in threat: green from 4,000 up, yellow
-- under 4,000, orange under 1,000, red once it has happened, larger as it gets closer. When the
-- mob is on a group member who is not a tank, their class-coloured name is shown beside it.
--
-- WoW Forever hides threat numbers from addons for some mobs (see C_Secrets
-- .ShouldUnitThreatValuesBeSecret). Those plates show nothing rather than a guess.
--
-- Methods: the pull point from the scaled threat percentage, the tank's lead to the next
-- player's pull point, the melee warning, the colour steps and the nameplate limit follow Zyin's
-- "Threat to Aggro on Nameplates" WeakAura (https://wago.io/8UfXpy5hB), written anew here. The
-- 110%/130% fallback, the range test and number format follow ThreatClassic2 (MIT License,
-- Copyright (c) 2019 Alexander Burt (Es / EsreverWoW) and ThreatClassic2 contributors). The
-- notices are in README.md's Credits.

local ADDON_NAME = ...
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
Threat.WARNING = ' !'            -- would pull by moving into melee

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
	if not SafeCall(UnitExists, unit) or ValuesSecret(unit, mob) then
		return nil
	end
	local isTanking, status, scaled, raw, value = SafeCall(UnitDetailedThreatSituation, unit, mob)
	if type(value) ~= 'number' or type(status) ~= 'number' then
		return nil
	end
	return { unit = unit, isTanking = isTanking == true, status = status, scaled = scaled or 0, raw = raw or 0, value = value / Threat.VALUE_SCALE }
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

local function IsTank(unit)
	return (type(GetPartyAssignment) == 'function' and SafeCall(GetPartyAssignment, 'MAINTANK', unit)) or SafeCall(UnitGroupRolesAssigned, unit) == 'TANK'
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

local function ColoredName(unit)
	local name = SafeCall(UnitName, unit)
	if type(name) ~= 'string' then
		return nil
	end
	local _, class = SafeCall(UnitClass, unit)
	local color = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
	if color and color.colorStr then
		return '|c' .. color.colorStr .. name .. '|r'
	end
	return name
end

-- What to show for one mob: the text, and its colour as r, g, b, and font size. nil shows nothing.
function Threat.Differential(mob)
	local me = Threat.Read('player', mob)
	if not me then
		return nil
	end

	local tank, nextNonTank
	for _, unit in ipairs(Threat.GroupUnits()) do
		if unit ~= 'player' and not SafeCall(UnitIsUnit, unit, 'player') then
			local other = Threat.Read(unit, mob)
			if other then
				if other.isTanking then
					tank = other
				elseif other.scaled > 0 and (not nextNonTank or other.scaled > nextNonTank.scaled) then
					nextNonTank = other
				end
			end
		end
	end

	local inMelee = SafeCall(CheckInteractDistance, mob, 3)
	local distance, suffix
	if me.isTanking then
		-- How much the closest challenger still needs before pulling it off you.
		if not nextNonTank then
			return nil
		end
		distance = PullPoint(nextNonTank) - nextNonTank.value
		local step = Threat.Step(distance)
		return '+' .. Threat.Format(math.max(distance, 0)), step.r, step.g, step.b, step.size
	end

	if not tank then
		return nil
	end
	if inMelee == nil then
		inMelee = not (me.scaled > 0 and me.raw / me.scaled > Threat.RANGED_RATIO)
	end
	local pullAt = PullPoint(me, tank, inMelee)
	if not pullAt then
		return nil
	end
	distance = pullAt - me.value

	-- At range, aggro moves at 130%; stepping into melee drops that to 110%.
	if not inMelee and distance > 0 and pullAt * (Threat.MELEE_PULL / Threat.RANGED_PULL) < me.value then
		suffix = Threat.WARNING
	end

	-- Whose it is, when that is a group member who isn't a tank (a pet holding aggro is normal).
	if not IsTank(tank.unit) and not tank.unit:find('pet', 1, true) and IsInGroup() then
		local name = ColoredName(tank.unit)
		if name then
			suffix = (suffix or '') .. ' ' .. name
		end
	end

	local step = Threat.Step(distance)
	local text = distance <= 0 and 'PULL' or ('-' .. Threat.Format(distance))
	return text .. (suffix or ''), step.r, step.g, step.b, step.size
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
		local text = bar:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
		text:SetPoint('BOTTOMRIGHT', bar, 'TOPRIGHT', 0, 2)
		text:SetJustifyH('RIGHT')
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
	if Threat.IsEnabled() and plateCount <= Threat.MAX_PLATES and SafeCall(UnitCanAttack, 'player', unit)
		and not SafeCall(UnitIsPlayer, unit) and not SafeCall(UnitIsDead, unit) and SafeCall(UnitAffectingCombat, unit) then
		show, r, g, b, size = Threat.Differential(unit)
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

if type(CreateFrame) == 'function' then
	local events = CreateFrame('Frame')
	for _, event in ipairs({ 'NAME_PLATE_UNIT_ADDED', 'NAME_PLATE_UNIT_REMOVED', 'UNIT_THREAT_LIST_UPDATE', 'PLAYER_REGEN_ENABLED' }) do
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
