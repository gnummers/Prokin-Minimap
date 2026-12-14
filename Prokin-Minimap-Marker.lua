-- Smart dungeon marking. When the player leads a 5-player dungeon group, Prokin gives each pack
-- a kill order and crowd-control icons that suit the group:
--   Skull and Cross go to the most dangerous mobs: bosses, elites, healers and casters first,
--   then mobs above the player's level, with lower health breaking ties.
--   Moon, Square, Circle, Diamond, Triangle and Star go to mobs the group's crowd control can
--   hold (Polymorph, Freezing Trap, Shackle Undead, Banish, Hibernate, Sap).
-- In combat the kill icons cascade: when Skull dies, Cross becomes Skull and the next mob gets
-- Cross. Icons other players placed are never taken or moved.
--
-- The Burning Crusade Anniversary lets addons place icons, so packs are marked automatically as
-- the leader approaches them. WoW Forever only lets the game place icons from a key press, so
-- there the Mark Mob key binding gives the hovered or targeted mob the icon Prokin picks.

local ADDON_NAME = ...
local Marker = _G.ProkinMinimapMarker or {}
_G.ProkinMinimapMarker = Marker

local INTERFACE_VERSION = select(4, GetBuildInfo()) or 0
Marker.IS_FOREVER = INTERFACE_VERSION >= 16000 and INTERFACE_VERSION < 20000

local STAR, CIRCLE, DIAMOND, TRIANGLE, MOON, SQUARE, CROSS, SKULL = 1, 2, 3, 4, 5, 6, 7, 8
Marker.ICONS = { STAR = STAR, CIRCLE = CIRCLE, DIAMOND = DIAMOND, TRIANGLE = TRIANGLE, MOON = MOON, SQUARE = SQUARE, CROSS = CROSS, SKULL = SKULL }
Marker.ICON_NAMES = { 'Star', 'Circle', 'Diamond', 'Triangle', 'Moon', 'Square', 'Cross', 'Skull' }

-- The standard target marker convention: each crowd-control class has its own icon, and each
-- icon lists that class's crowd control, most reliable first, with the creature types it holds
-- (types = nil means any type, exclude lists types it cannot hold).
--   Moon: Mage - Polymorph
--   Square: Hunter - Freezing Trap
--   Circle: Priest - Shackle Undead, then Mind Control; without a priest, Circle goes on the
--     group's tank as the stack/tank marker
--   Diamond: Warlock - Banish, then Seduce (Succubus), then Fear
--   Triangle: Druid - Hibernate, then Entangling Roots
--   Star: Rogue - Sap (before the pull)
-- Without a rogue, Star marks the third kill target, and without a druid, Triangle marks an
-- elite for the off-tank. order is the pass in which each class's first spell is placed: the
-- spells that hold the fewest creature types go first, so Freezing Trap, which holds anything,
-- does not take a demon a warlock could banish.
Marker.CROWD_CONTROL = {
	{ class = 'MAGE', icon = MOON, order = 4, spells = {
		{ name = 'Polymorph', types = { Humanoid = true, Beast = true } } } },
	{ class = 'HUNTER', icon = SQUARE, order = 6, spells = {
		{ name = 'Freezing Trap' } } },
	{ class = 'PRIEST', icon = CIRCLE, order = 2, spells = {
		{ name = 'Shackle Undead', types = { Undead = true } },
		{ name = 'Mind Control', types = { Humanoid = true } } } },
	{ class = 'WARLOCK', icon = DIAMOND, order = 1, spells = {
		{ name = 'Banish', types = { Demon = true, Elemental = true } },
		{ name = 'Seduce', types = { Humanoid = true } },
		{ name = 'Fear', exclude = { Undead = true, Mechanical = true, Elemental = true } } } },
	{ class = 'DRUID', icon = TRIANGLE, order = 3, spells = {
		{ name = 'Hibernate', types = { Beast = true, Dragonkin = true } },
		{ name = 'Entangling Roots' } } },
	{ class = 'ROGUE', icon = STAR, order = 5, prePullOnly = true, spells = {
		{ name = 'Sap', types = { Humanoid = true } } } },
}
for _, cc in ipairs(Marker.CROWD_CONTROL) do
	local names = {}
	for _, spell in ipairs(cc.spells) do
		names[#names + 1] = spell.name
	end
	cc.spell = table.concat(names, ' / ')
end

local SKIPPED_TYPES = { Critter = true, Totem = true, ['Non-combat Pet'] = true, ['Gas Cloud'] = true, ['Wild Pet'] = true }
local HEALER_CLASSES = { PALADIN = true, PRIEST = true, SHAMAN = true, DRUID = true }

-- Kill priority for the known dangerous mobs in Prokin-Minimap-MarkerData.lua. These outrank the
-- guesses from an NPC's class, so a listed healer dies before an unlisted elite.
Marker.DANGER_WEIGHTS = { healer = 50, summoner = 45, fear = 45, dangerous = 40, caster = 35 }
local CASTER_CLASSES = { MAGE = true, WARLOCK = true }

Marker.SCAN_INTERVAL = 0.25
Marker.MAX_MARKS_PER_SCAN = 2
Marker.FORGET_AFTER = 90
Marker.PULL_RANGE_INDEX = 4 -- CheckInteractDistance index for about 28 yards

-- GUID -> { icon, seen } for icons Prokin placed. Icons are forgotten when the mob dies, when
-- another player changes them, or when the mob has not been seen for FORGET_AFTER seconds.
Marker.assigned = Marker.assigned or {}

local function IsSecret(value)
	return type(issecretvalue) == 'function' and issecretvalue(value)
end

local function Wipe(list)
	for key in pairs(list) do
		list[key] = nil
	end
end

local function Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(string.format('|cff33ff99%s|r: %s', ADDON_NAME or 'Prokin-Minimap', message))
end

local function SafeCall(fn, ...)
	if type(fn) ~= 'function' then
		return nil
	end

	local ok, a, b, c = pcall(fn, ...)
	if not ok or IsSecret(a) or IsSecret(b) or IsSecret(c) then
		return nil
	end
	return a, b, c
end

function Marker.GetSettings()
	if type(ProkinMinimapDB) ~= 'table' then
		ProkinMinimapDB = {}
	end

	local settings = ProkinMinimapDB.marker
	if type(settings) ~= 'table' then
		settings = {}
		ProkinMinimapDB.marker = settings
	end
	if type(settings.enabled) ~= 'boolean' then
		settings.enabled = true
	end
	if type(settings.priority) ~= 'table' then
		settings.priority = {}
	end
	if type(settings.ignore) ~= 'table' then
		settings.ignore = {}
	end
	return settings
end

function Marker.IsOtherMarkerLoaded()
	local isLoaded = (type(C_AddOns) == 'table' and C_AddOns.IsAddOnLoaded) or _G.IsAddOnLoaded
	return SafeCall(isLoaded, 'AutoMarkAssist') and true or false
end

-- Returns whether Prokin should mark, and a reason when it should not.
function Marker.GetActiveState()
	local settings = Marker.GetSettings()
	if not settings.enabled then
		return false, 'turned off'
	end
	if Marker.IsOtherMarkerLoaded() then
		return false, 'AutoMarkAssist is loaded'
	end
	if not IsInGroup() or IsInRaid() then
		return false, 'not in a 5-player group'
	end

	local inInstance, instanceType = IsInInstance()
	if IsSecret(inInstance) or not inInstance or instanceType ~= 'party' then
		return false, 'not in a dungeon'
	end

	local isLeader = UnitIsGroupLeader('player')
	if IsSecret(isLeader) or (not isLeader and not settings.anyMember) then
		return false, 'you are not the group leader'
	end
	return true
end

function Marker.IsActive()
	return (Marker.GetActiveState())
end

-- The NPC ID is the sixth field of a creature GUID.
function Marker.GetNpcID(guid)
	if type(guid) ~= 'string' then
		return nil
	end
	local kind, npcID = string.match(guid, '^(%a+)%-[^%-]*%-[^%-]*%-[^%-]*%-[^%-]*%-(%d+)')
	if kind == 'Creature' or kind == 'Vehicle' then
		return tonumber(npcID)
	end
end

-- Reads one unit into a plain table, or returns nil when it should not be marked.
function Marker.ReadUnit(unit)
	if not SafeCall(UnitExists, unit) or SafeCall(UnitIsDead, unit) then
		return nil
	end
	if not SafeCall(UnitCanAttack, 'player', unit) or SafeCall(UnitIsPlayer, unit) or SafeCall(UnitPlayerControlled, unit) then
		return nil
	end
	if SafeCall(UnitIsTapDenied, unit) then
		return nil
	end

	local guid = SafeCall(UnitGUID, unit)
	local npcID = Marker.GetNpcID(guid)
	if not npcID then
		return nil
	end

	local settings = Marker.GetSettings()
	if settings.ignore[npcID] then
		return nil
	end

	local classification = SafeCall(UnitClassification, unit) or 'normal'
	if classification == 'trivial' or classification == 'minus' then
		return nil
	end

	local creatureType = SafeCall(UnitCreatureType, unit)
	if creatureType and SKIPPED_TYPES[creatureType] then
		return nil
	end

	local level = SafeCall(UnitLevel, unit) or 0
	local name = SafeCall(UnitName, unit)
	local _, class = SafeCall(UnitClass, unit)
	local powerType = SafeCall(UnitPowerType, unit)
	local info = {
		unit = unit,
		guid = guid,
		npcID = npcID,
		icon = SafeCall(GetRaidTargetIndex, unit),
		creatureType = creatureType,
		health = SafeCall(UnitHealthMax, unit) or 0,
		combat = SafeCall(UnitAffectingCombat, unit) and true or false,
		-- Dungeon bosses usually show an ordinary level, so they are recognised from the boss list.
		boss = level == -1 or classification == 'worldboss' or Marker.IsDungeonBoss(npcID, name),
		danger = Marker.DANGEROUS_MOBS and Marker.DANGEROUS_MOBS[npcID] or nil,
		elite = classification == 'elite' or classification == 'rareelite',
	}
	info.score = Marker.Score(info, classification, class, powerType, level)
	return info
end

function Marker.IsDungeonBoss(npcID, name)
	if Marker.DUNGEON_BOSSES and npcID and Marker.DUNGEON_BOSSES[npcID] then
		return true
	end
	return type(name) == 'string' and Marker.DUNGEON_BOSS_NAMES ~= nil and Marker.DUNGEON_BOSS_NAMES[name] == true
end

-- Higher scores die first.
function Marker.Score(info, classification, class, powerType, level)
	local score = 0
	if info.boss then
		score = score + 100
	elseif classification == 'rareelite' then
		score = score + 35
	elseif classification == 'elite' then
		score = score + 30
	elseif classification == 'rare' then
		score = score + 15
	end

	if info.danger then
		score = score + (Marker.DANGER_WEIGHTS[info.danger] or 35)
	elseif class and HEALER_CLASSES[class] then
		score = score + 25
	elseif class and CASTER_CLASSES[class] then
		score = score + 20
	elseif powerType == 0 then
		score = score + 15
	end

	local playerLevel = SafeCall(UnitLevel, 'player') or 0
	if level and level > 0 and playerLevel > 0 then
		score = score + math.max(-12, math.min(12, (level - playerLevel) * 4))
	end

	if Marker.GetSettings().priority[info.npcID] then
		score = score + 60
	end
	return score
end

-- The group's crowd control, one entry per class present.
function Marker.GetGroupCrowdControl()
	local classes = {}
	local units = { 'player', 'party1', 'party2', 'party3', 'party4' }
	if IsInRaid() then
		units = { 'player' }
		for index = 1, (SafeCall(GetNumGroupMembers) or 0) do
			units[#units + 1] = 'raid' .. index
		end
	end
	for _, unit in ipairs(units) do
		if SafeCall(UnitExists, unit) then
			local _, class = SafeCall(UnitClass, unit)
			if class then
				classes[class] = true
			end
		end
	end

	local available = {}
	for _, cc in ipairs(Marker.CROWD_CONTROL) do
		if classes[cc.class] then
			available[#available + 1] = cc
		end
	end
	return available
end

local function SortByKillOrder(a, b)
	if a.score ~= b.score then
		return a.score > b.score
	end
	if a.health ~= b.health then
		return a.health < b.health
	end
	return a.guid < b.guid
end

local function CanHold(spell, mob)
	if mob.boss then
		return false
	end
	if spell.types and not (mob.creatureType ~= nil and spell.types[mob.creatureType]) then
		return false
	end
	return not (spell.exclude and mob.creatureType ~= nil and spell.exclude[mob.creatureType])
end

local function HasClass(crowdControl, class)
	for _, cc in ipairs(crowdControl or {}) do
		if cc.class == class then
			return true
		end
	end
	return false
end

-- Works out which icon each mob should carry. mobs is a list from ReadUnit; assigned maps GUIDs
-- to icons Prokin placed. Returns a GUID -> icon table for mobs whose icon should change.
-- Before the pull the whole pack is re-planned. In combat only the kill icons move.
function Marker.Plan(mobs, assigned, crowdControl, inCombat)
	local taken, free, changes = {}, {}, {}
	local holders = {}

	for _, mob in ipairs(mobs) do
		if mob.icon and assigned[mob.guid] ~= mob.icon then
			taken[mob.icon] = true -- another player's icon
		elseif not mob.icon then
			free[#free + 1] = mob
		elseif inCombat then
			holders[mob.icon] = mob
		else
			free[#free + 1] = mob
		end
	end

	-- Icons Prokin placed on mobs that are out of sight but alive are still in use.
	for guid, icon in pairs(assigned) do
		local visible
		for _, mob in ipairs(mobs) do
			if mob.guid == guid then
				visible = true
				break
			end
		end
		-- Before the pull, icons on mobs left behind move to the pack ahead.
		if not visible and inCombat then
			taken[icon] = true
		end
	end

	table.sort(free, SortByKillOrder)
	local function Give(mob, icon)
		taken[icon] = true
		if mob.icon ~= icon then
			changes[mob.guid] = icon
		end
	end

	if inCombat then
		-- Keep crowd control in place and only cascade the kill icons.
		for icon in pairs(holders) do
			taken[icon] = true
		end

		local candidates = {}
		for _, mob in ipairs(free) do
			if mob.combat then
				candidates[#candidates + 1] = mob
			end
		end

		-- The kill order moves up: when Skull dies, Cross becomes Skull, and without a rogue Star
		-- (the third kill target) becomes Cross. A free kill icon goes to the next mob in the fight.
		local chain = { SKULL, CROSS }
		if not HasClass(crowdControl, 'ROGUE') then
			chain[3] = STAR
		end
		for index, icon in ipairs(chain) do
			if not taken[icon] then
				local promoted
				for later = index + 1, #chain do
					local holder = holders[chain[later]]
					if holder then
						changes[holder.guid] = icon
						holders[chain[later]], holders[icon] = nil, holder
						taken[icon], taken[chain[later]] = true, nil
						promoted = true
						break
					end
				end
				if not promoted and candidates[1] then
					Give(table.remove(candidates, 1), icon)
				end
			end
		end
		return changes
	end

	local remaining = {}
	for _, mob in ipairs(free) do
		remaining[#remaining + 1] = mob
	end

	for _, icon in ipairs({ SKULL, CROSS }) do
		if not taken[icon] and remaining[1] then
			Give(table.remove(remaining, 1), icon)
		end
	end

	-- Crowd control goes to the most dangerous mobs left that it can hold. Each class's first
	-- spell is placed first, in order; then the classes still without a target try their other
	-- spells (Mind Control, Seduce, Fear, Entangling Roots).
	local function GiveCrowdControl(cc, spell)
		for index, mob in ipairs(remaining) do
			if CanHold(spell, mob) then
				Give(table.remove(remaining, index), cc.icon)
				return true
			end
		end
	end

	local ordered = {}
	for _, cc in ipairs(crowdControl or {}) do
		ordered[#ordered + 1] = cc
	end
	table.sort(ordered, function(a, b) return (a.order or 9) < (b.order or 9) end)
	for _, cc in ipairs(ordered) do
		if not taken[cc.icon] and cc.spells and cc.spells[1] then
			GiveCrowdControl(cc, cc.spells[1])
		end
	end
	for _, cc in ipairs(ordered) do
		for index = 2, #(cc.spells or {}) do
			if taken[cc.icon] then
				break
			end
			GiveCrowdControl(cc, cc.spells[index])
		end
	end

	-- Star is the third kill target when no rogue saps, and Triangle marks an elite for the
	-- off-tank when no druid holds one.
	if not taken[STAR] and remaining[1] then
		Give(table.remove(remaining, 1), STAR)
	end
	if not taken[TRIANGLE] then
		for index, mob in ipairs(remaining) do
			if mob.elite then
				Give(table.remove(remaining, index), TRIANGLE)
				break
			end
		end
	end

	-- Mobs left without an icon lose any icon Prokin gave them earlier.
	for _, mob in ipairs(remaining) do
		if mob.icon and assigned[mob.guid] == mob.icon then
			changes[mob.guid] = 0
		end
	end
	return changes
end

local function AddUnit(list, seen, unit, inCombat)
	-- A dead mob gives its icon back. This also covers WoW Forever, where addons cannot read the
	-- combat log for deaths.
	if Marker.assigned and next(Marker.assigned) and SafeCall(UnitIsDead, unit) then
		local deadGUID = SafeCall(UnitGUID, unit)
		if deadGUID and Marker.assigned[deadGUID] then
			Marker.assigned[deadGUID] = nil
		end
	end

	local mob = Marker.ReadUnit(unit)
	if not mob or seen[mob.guid] then
		return
	end

	-- Before the pull, only mobs near the player belong to the pack being marked.
	if not inCombat and not mob.combat and unit ~= 'target' and unit ~= 'mouseover' then
		local near = SafeCall(CheckInteractDistance, unit, Marker.PULL_RANGE_INDEX)
		if near == false then
			return
		end
	end

	seen[mob.guid] = true
	list[#list + 1] = mob
end

function Marker.CollectMobs(inCombat)
	local list, seen = {}, {}
	AddUnit(list, seen, 'target', inCombat)
	AddUnit(list, seen, 'mouseover', inCombat)

	local plates = type(C_NamePlate) == 'table' and SafeCall(C_NamePlate.GetNamePlates)
	if type(plates) == 'table' then
		for _, plate in ipairs(plates) do
			local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
			if type(unit) == 'string' then
				AddUnit(list, seen, unit, inCombat)
			end
		end
	else
		for index = 1, 40 do
			AddUnit(list, seen, 'nameplate' .. index, inCombat)
		end
	end
	return list
end

-- Forgets icons that were changed by someone else or belong to mobs no longer around.
function Marker.Tidy(mobs)
	local now = GetTime()
	for _, mob in ipairs(mobs) do
		local entry = Marker.assigned[mob.guid]
		if entry then
			if mob.icon ~= entry.icon then
				Marker.assigned[mob.guid] = nil
			else
				entry.seen = now
			end
		end
	end
	for guid, entry in pairs(Marker.assigned) do
		if now - entry.seen > Marker.FORGET_AFTER then
			Marker.assigned[guid] = nil
		end
	end
end

function Marker.GetAssignedIcons()
	local icons = {}
	for guid, entry in pairs(Marker.assigned) do
		icons[guid] = entry.icon
	end
	return icons
end

function Marker.Remember(guid, icon)
	for otherGUID, entry in pairs(Marker.assigned) do
		if entry.icon == icon then
			Marker.assigned[otherGUID] = nil
		end
	end
	if icon and icon > 0 then
		Marker.assigned[guid] = { icon = icon, seen = GetTime() }
	else
		Marker.assigned[guid] = nil
	end
end

-- Whether this client lets addons place icons themselves.
function Marker.CanMarkDirectly()
	return not Marker.IS_FOREVER and not Marker.directBlocked
end

function Marker.Scan()
	local direct = Marker.IsActive() and Marker.CanMarkDirectly()
	if not direct and not Marker.CanUsePack() then
		return
	end

	local inCombat = SafeCall(UnitAffectingCombat, 'player') and true or false
	local mobs = Marker.CollectMobs(inCombat)
	Marker.Tidy(mobs)
	if not direct then
		Marker.UpdateKeyButton(mobs, inCombat)
		Marker.UpdatePackButton(mobs, inCombat)
		return
	end

	local changes = Marker.Plan(mobs, Marker.GetAssignedIcons(), Marker.GetGroupCrowdControl(), inCombat)
	local placed = 0
	-- Kill icons first, so a throttled scan still gets Skull and Cross out.
	for _, icon in ipairs({ SKULL, CROSS, MOON, SQUARE, CIRCLE, DIAMOND, TRIANGLE, STAR, 0 }) do
		for _, mob in ipairs(mobs) do
			if changes[mob.guid] == icon and placed < Marker.MAX_MARKS_PER_SCAN then
				local ok = pcall(SetRaidTarget, mob.unit, icon)
				if not ok then
					Marker.directBlocked = true
					Print('The game refused a raid icon. Use the Mark Mob key binding to mark instead.')
					return
				end
				Marker.Remember(mob.guid, icon)
				placed = placed + 1
			end
		end
	end

	if not inCombat and placed < Marker.MAX_MARKS_PER_SCAN then
		local tankUnit, tankGUID = Marker.GetTankToMark(mobs, Marker.GetGroupCrowdControl())
		if tankUnit and pcall(SetRaidTarget, tankUnit, CIRCLE) then
			Marker.tankMarked[tankGUID] = true
		end
	end
end

-- Without a priest, Circle is the stack/tank marker: it goes on the player whose role is Tank (or
-- a raid's main tank), once, so the group knows whom to stack on. Returns the tank's unit and GUID
-- when Circle should be placed now.
Marker.tankMarked = Marker.tankMarked or {}

function Marker.GetTankToMark(mobs, crowdControl)
	if HasClass(crowdControl, 'PRIEST') or not IsInGroup() then
		return nil
	end

	-- Circle already on a mob (placed by someone else) is left there.
	for _, mob in ipairs(mobs or {}) do
		if mob.icon == CIRCLE then
			return nil
		end
	end

	local units = { 'player', 'party1', 'party2', 'party3', 'party4' }
	if IsInRaid() then
		units = {}
		for index = 1, (SafeCall(GetNumGroupMembers) or 0) do
			units[#units + 1] = 'raid' .. index
		end
	end
	for _, unit in ipairs(units) do
		if SafeCall(UnitExists, unit) then
			local role = SafeCall(UnitGroupRolesAssigned, unit)
			local mainTank = type(GetPartyAssignment) == 'function' and SafeCall(GetPartyAssignment, 'MAINTANK', unit)
			if role == 'TANK' or mainTank then
				local guid = SafeCall(UnitGUID, unit)
				if guid and not Marker.tankMarked[guid] and not SafeCall(GetRaidTargetIndex, unit) then
					return unit, guid
				end
				return nil
			end
		end
	end
end

-- Picks the icon for one mob, for the Mark Mob key: what the pack plan gives it, or else the
-- first free kill icon.
function Marker.PickIcon(mob, mobs, inCombat)
	if not mob then
		return nil
	end

	local list = { mob }
	for _, other in ipairs(mobs or {}) do
		if other.guid ~= mob.guid then
			list[#list + 1] = other
		end
	end

	local changes = Marker.Plan(list, Marker.GetAssignedIcons(), Marker.GetGroupCrowdControl(), inCombat)
	local icon = changes[mob.guid]
	if icon and icon > 0 then
		return icon
	end
	if mob.icon then
		return nil
	end

	local used = {}
	for _, other in ipairs(list) do
		if other.icon then
			used[other.icon] = true
		end
	end
	for _, entry in pairs(Marker.assigned) do
		used[entry.icon] = true
	end
	for _, candidate in ipairs({ SKULL, CROSS, MOON, SQUARE, CIRCLE, DIAMOND, TRIANGLE, STAR }) do
		if not used[candidate] then
			return candidate
		end
	end
end

-- The Mark Mob key presses this secure button, which places the icon through the game's own
-- raidtarget action. Its unit and icon can only change out of combat.
function Marker.EnsureKeyButton()
	if Marker.keyButton or type(CreateFrame) ~= 'function' then
		return Marker.keyButton
	end

	local button = CreateFrame('Button', 'ProkinMinimapMarkButton', UIParent, 'SecureActionButtonTemplate')
	button:SetAttribute('type', 'raidtarget')
	button:SetAttribute('action', 'set-unmarked')
	button:SetAttribute('unit', 'mouseover')
	button:SetAttribute('marker', SKULL)
	button:RegisterForClicks('AnyDown', 'AnyUp')
	button:SetScript('PostClick', function(self)
		if self.pendingGUID and self.pendingIcon then
			Marker.Remember(self.pendingGUID, self.pendingIcon)
		end
	end)
	Marker.keyButton = button

	local clear = CreateFrame('Button', 'ProkinMinimapClearMarksButton', UIParent, 'SecureActionButtonTemplate')
	clear:SetAttribute('type', 'raidtarget')
	clear:SetAttribute('action', 'clear-all')
	clear:RegisterForClicks('AnyDown', 'AnyUp')
	clear:SetScript('PostClick', function()
		Wipe(Marker.assigned)
	end)
	Marker.clearButton = clear
	return button
end

function Marker.UpdateKeyButton(mobs, inCombat)
	local button = Marker.EnsureKeyButton()
	if not button or (type(InCombatLockdown) == 'function' and InCombatLockdown()) then
		return
	end

	local unit, mob
	for _, candidate in ipairs({ 'mouseover', 'target' }) do
		for _, other in ipairs(mobs or {}) do
			if other.unit == candidate then
				unit, mob = candidate, other
				break
			end
		end
		if mob then
			break
		end
	end

	local icon = Marker.PickIcon(mob, mobs, inCombat)
	button.pendingGUID = mob and icon and mob.guid or nil
	button.pendingIcon = icon
	button:SetAttribute('unit', unit or 'mouseover')
	button:SetAttribute('marker', icon or SKULL)
end

-- Mark Pack: one key press marks the whole pack. The game's /tm command takes a unit, so a
-- secure macro with one /tm line per mob places every icon from that single press. The macro
-- is rewritten as the pack changes, but only out of combat, so this is for marking before the
-- pull; the Mark Mob key handles single mobs in a fight.
Marker.PACK_BINDING = 'CLICK ProkinMinimapMarkPackButton:LeftButton'
Marker.DEFAULT_PACK_KEY = '5'
Marker.PACK_MACRO_NAME = 'Prokin Mark Pack'
Marker.PACK_ICON_ORDER = { SKULL, CROSS, MOON, SQUARE, CIRCLE, DIAMOND, TRIANGLE, STAR, 0 }

function Marker.EnsurePackButton()
	if Marker.packButton or type(CreateFrame) ~= 'function' then
		return Marker.packButton
	end

	local button = CreateFrame('Button', 'ProkinMinimapMarkPackButton', UIParent, 'SecureActionButtonTemplate')
	button:SetAttribute('type', 'macro')
	button:SetAttribute('macrotext', '')
	button:RegisterForClicks('AnyDown', 'AnyUp')
	button:SetScript('PostClick', function(self, _, down)
		-- With both press and release registered, only count the press.
		if down == false then
			return
		end
		local pending = self.pending
		if pending and #pending > 0 then
			for _, entry in ipairs(pending) do
				if entry.tank then
					Marker.tankMarked[entry.guid] = true
				else
					Marker.Remember(entry.guid, entry.icon)
				end
			end
			self.pending = nil
		elseif not self.fallthrough and not (type(InCombatLockdown) == 'function' and InCombatLockdown()) then
			-- Said at most every 30 seconds, so a key pressed often does not flood chat.
			local now = GetTime()
			if not Marker.idleNoticeAt or now - Marker.idleNoticeAt > 30 then
				Marker.idleNoticeAt = now
				local ready, reason = Marker.CanUsePack()
				Print(ready and 'Nothing to mark: no unmarked mobs are in range. Turn on enemy nameplates (V) so Prokin can see the pack.' or ('Mark Pack is idle: ' .. reason .. '.'))
			end
		end
	end)
	Marker.packButton = button
	return button
end

-- Builds the /tm lines for the planned changes, kill icons first. Returns the macro text and the
-- icons it will place.
function Marker.BuildPackMacro(mobs, changes)
	local lines, pending = {}, {}
	for _, icon in ipairs(Marker.PACK_ICON_ORDER) do
		for _, mob in ipairs(mobs) do
			if changes[mob.guid] == icon and type(mob.unit) == 'string' and mob.unit:match('^[%a]+%d*$') then
				-- "!" keeps /tm from toggling an icon off when the mob already has it.
				lines[#lines + 1] = string.format('/tm [@%s] %s', mob.unit, icon == 0 and '0' or ('!' .. icon))
				pending[#pending + 1] = { guid = mob.guid, icon = icon }
			end
		end
	end
	return table.concat(lines, '\n'), pending
end

function Marker.UpdatePackButton(mobs, inCombat)
	local button = Marker.EnsurePackButton()
	if not button or (type(InCombatLockdown) == 'function' and InCombatLockdown()) then
		return
	end

	local text, pending = '', nil
	if mobs and Marker.CanUsePack() then
		local changes = Marker.Plan(mobs, Marker.GetAssignedIcons(), Marker.GetGroupCrowdControl(), inCombat)
		text, pending = Marker.BuildPackMacro(mobs, changes)

		local tankUnit, tankGUID = Marker.GetTankToMark(mobs, Marker.GetGroupCrowdControl())
		if tankUnit then
			text = text .. (text ~= '' and '\n' or '') .. string.format('/tm [@%s] !%d', tankUnit, CIRCLE)
			pending[#pending + 1] = { guid = tankGUID, icon = CIRCLE, tank = true }
		end
	end

	-- With nothing to mark, and all through combat, the key does its usual job.
	button.fallthrough = nil
	if text == '' then
		button.fallthrough = Marker.GetFallthroughMacro(Marker.boundPackKey)
		text = button.fallthrough or ''
	end
	if button:GetAttribute('macrotext') ~= text then
		button:SetAttribute('macrotext', text)
	end
	button.pending = pending
end

-- Whether Mark Pack may mark here: alone anywhere, as a party's leader (or any member with
-- /pkm mark anyone), or as a raid's leader or assistant, who are the only raid members the game
-- lets place icons.
function Marker.CanUsePack()
	local settings = Marker.GetSettings()
	if not settings.enabled then
		return false, 'smart marking is turned off'
	end
	if Marker.IsOtherMarkerLoaded() then
		return false, 'AutoMarkAssist is loaded'
	end

	if IsInRaid() then
		local leader = SafeCall(UnitIsGroupLeader, 'player')
		local assistant = SafeCall(UnitIsGroupAssistant, 'player')
		if not leader and not assistant then
			return false, 'only the raid leader and assistants can mark'
		end
	elseif IsInGroup() and not settings.anyMember and not SafeCall(UnitIsGroupLeader, 'player') then
		return false, 'you are not the group leader (/pkm mark anyone allows it)'
	end
	return true
end

-- Action bar bindings and the buttons they press, so a key Mark Pack holds can still use its
-- action button through /click.
Marker.BAR_BUTTONS = {
	ACTIONBUTTON = 'ActionButton',
	MULTIACTIONBAR1BUTTON = 'MultiBarBottomLeftButton',
	MULTIACTIONBAR2BUTTON = 'MultiBarBottomRightButton',
	MULTIACTIONBAR3BUTTON = 'MultiBarRightButton',
	MULTIACTIONBAR4BUTTON = 'MultiBarLeftButton',
	MULTIACTIONBAR5BUTTON = 'MultiBar5Button',
	MULTIACTIONBAR6BUTTON = 'MultiBar6Button',
	MULTIACTIONBAR7BUTTON = 'MultiBar7Button',
}

-- A /click line that does what the key normally does, or nil when that cannot be pressed for it.
function Marker.GetFallthroughMacro(key)
	if not key or type(GetBindingAction) ~= 'function' then
		return nil
	end

	local action = SafeCall(GetBindingAction, key)
	if type(action) ~= 'string' or action == '' then
		return nil
	end

	local frameName, mouseButton
	local prefix, index = action:match('^(%u[%u%d]-BUTTON)(%d+)$')
	if prefix and Marker.BAR_BUTTONS[prefix] then
		frameName, mouseButton = Marker.BAR_BUTTONS[prefix] .. index, 'LeftButton'
	else
		frameName, mouseButton = action:match('^CLICK ([^:]+):(.+)$')
	end
	if not frameName or not _G[frameName] then
		return nil
	end

	-- Action buttons act on key down or key up, following the player's setting.
	local onKeyDown = type(GetCVarBool) == 'function' and GetCVarBool('ActionButtonUseKeyDown')
	return string.format('/click %s %s%s', frameName, mouseButton, onKeyDown and ' 1' or '')
end

-- Whether the key already does something Mark Pack cannot pass on.
function Marker.KeyHasOtherAction(key)
	local action = type(GetBindingAction) == 'function' and SafeCall(GetBindingAction, key)
	return type(action) == 'string' and action ~= '' and not Marker.GetFallthroughMacro(key)
end

-- The key Mark Pack uses: one the player bound in Key Bindings wins, otherwise Prokin's setting.
function Marker.GetPackKey()
	local bound = type(GetBindingKey) == 'function' and GetBindingKey(Marker.PACK_BINDING)
	if bound then
		return bound, true
	end

	local key = Marker.GetSettings().packKey
	if key == false then
		return nil
	end
	return key or Marker.DEFAULT_PACK_KEY, false
end

-- Prokin's key is an override binding, so the player's saved bindings never change. The prepared
-- Mark Pack macro remains bound through combat lockdown. When there is nothing to mark, its normal
-- action button is passed through. Bindings cannot change in combat, so a change waits until combat ends.
function Marker.ApplyPackBinding()
	local button = Marker.EnsurePackButton()
	if not button or type(SetOverrideBindingClick) ~= 'function' then
		return
	end
	if type(InCombatLockdown) == 'function' and InCombatLockdown() then
		Marker.bindingPending = true
		return
	end
	Marker.bindingPending = nil

	local key, fromKeyBindings = Marker.GetPackKey()
	local wanted = not fromKeyBindings and key and Marker.CanUsePack() and not (Marker.IsActive() and Marker.CanMarkDirectly()) and key or nil
	if wanted and Marker.KeyHasOtherAction(wanted) and not SafeCall(IsInInstance) then
		wanted = nil
	end
	if wanted == Marker.boundPackKey then
		return
	end

	ClearOverrideBindings(button)
	Marker.boundPackKey = nil
	if wanted then
		SetOverrideBindingClick(button, true, wanted, 'ProkinMinimapMarkPackButton', 'LeftButton')
		Marker.boundPackKey = wanted
		local settings = Marker.GetSettings()
		if not settings.packKeyFallthroughNoticeShown then
			settings.packKeyFallthroughNoticeShown = true
			Print(string.format('Mark Pack is on %s: near unmarked mobs, press %s once to mark the pack. With nothing to mark, and in combat, %s still uses its action button. /pkm mark key <key> changes it, /pkm mark key none turns it off.', wanted, wanted, wanted))
		end
	end
	Marker.UpdatePackButton(nil, false)
end

-- An account-wide macro that presses Mark Pack, so every character can put it on an action bar.
-- Created once per account; if the player deletes it, Prokin leaves it deleted.
function Marker.EnsurePackMacro()
	local settings = Marker.GetSettings()
	if settings.packMacroCreated or type(CreateMacro) ~= 'function' or type(GetMacroIndexByName) ~= 'function' then
		return
	end
	if type(InCombatLockdown) == 'function' and InCombatLockdown() then
		return
	end

	local existing = SafeCall(GetMacroIndexByName, Marker.PACK_MACRO_NAME)
	if existing and existing > 0 then
		settings.packMacroCreated = true
		return
	end

	local ok, index = pcall(CreateMacro, Marker.PACK_MACRO_NAME, 'INV_Misc_QuestionMark', '#showtooltip\n/click ProkinMinimapMarkPackButton LeftButton 1', nil)
	if ok and index and index ~= 0 then
		settings.packMacroCreated = true
		Print('Created the account macro "' .. Marker.PACK_MACRO_NAME .. '" (Esc > Macros > General). Drag it to an action bar to mark packs with a click.')
	end
end

function Marker.SetPackKey(argument)
	local settings = Marker.GetSettings()
	local key = string.upper(string.match(argument or '', '^%s*(%S*)') or '')
	if key == '' then
		local current, fromKeyBindings = Marker.GetPackKey()
		Print(current and string.format('Mark Pack key: %s%s.', current, fromKeyBindings and ' (set in Key Bindings)' or '') or 'Mark Pack has no key. /pkm mark key <key> sets one.')
		return
	end

	if key == 'NONE' or key == 'OFF' then
		settings.packKey = false
		Print('Mark Pack key turned off. You can still bind it in Key Bindings > AddOns > Prokin Minimap, or use the "' .. Marker.PACK_MACRO_NAME .. '" macro.')
	elseif key == 'DEFAULT' or key == 'RESET' then
		settings.packKey = nil
		Print('Mark Pack key reset to ' .. Marker.DEFAULT_PACK_KEY .. '.')
	elseif key:match('^[%w%-]+$') then
		settings.packKey = key
		Print('Mark Pack key set to ' .. key .. '.')
	else
		Print('Usage: /pkm mark key <key>, for example /pkm mark key F or /pkm mark key SHIFT-5. /pkm mark key none turns it off.')
		return
	end

	Marker.boundPackKey = Marker.boundPackKey and '' or nil
	Marker.ApplyPackBinding()
	if Marker.bindingPending then
		Print('The key changes when combat ends.')
	end
end

function Marker.OnUnitDied(guid)
	if guid and Marker.assigned[guid] then
		Marker.assigned[guid] = nil
		if Marker.IsActive() and Marker.CanMarkDirectly() then
			Marker.Scan()
		end
	end
end

function Marker.AnnounceState()
	local active, reason = Marker.GetActiveState()
	if active == Marker.lastActive then
		return
	end
	Marker.lastActive = active

	if active then
		if Marker.CanMarkDirectly() then
			Print('Smart marking is on: you lead this dungeon group, so packs are marked as you approach them. /pkm mark off turns it off.')
		else
			Print('Smart marking is on. WoW Forever only lets the game place icons from a key press: hover a mob and press your Mark Mob key (Key Bindings > AddOns > Prokin Minimap).')
		end
	elseif reason == 'AutoMarkAssist is loaded' then
		Print('Smart marking is paused because AutoMarkAssist is loaded.')
	end
end

function Marker.PrintStatus()
	local settings = Marker.GetSettings()
	local active, reason = Marker.GetActiveState()
	Print(string.format('Smart marking: %s%s. Marks for: %s. Mode: %s.',
		settings.enabled and 'on' or 'off',
		active and ', marking now' or (settings.enabled and (' (' .. reason .. ')') or ''),
		settings.anyMember and 'any group member' or 'group leader only',
		Marker.CanMarkDirectly() and 'automatic' or 'Mark Pack and Mark Mob keys'))
	local key = Marker.GetPackKey()
	local packReady, packReason = Marker.CanUsePack()
	Print(string.format('Mark Pack key: %s. %s', key or 'none',
		packReady and 'Near unmarked mobs, press it once to mark the whole pack; otherwise it uses its usual action.' or ('Idle: ' .. packReason .. '.')))

	local crowdControl = Marker.GetGroupCrowdControl()
	local names = {}
	for _, cc in ipairs(crowdControl) do
		names[#names + 1] = cc.spell .. ' = ' .. Marker.ICON_NAMES[cc.icon]
	end
	Print('Kill order: Skull, then Cross' .. (HasClass(crowdControl, 'ROGUE') and '' or ', then Star') .. '. Crowd control: ' .. (#names > 0 and table.concat(names, ', ') or 'none in this group') .. '.' .. (HasClass(crowdControl, 'DRUID') and '' or ' Triangle marks an elite for the off-tank.') .. (HasClass(crowdControl, 'PRIEST') and '' or ' Circle goes on your tank as the stack marker.'))
end

-- Adds or removes the target's NPC ID from a settings list, returning the new state.
local function ToggleTargetNpc(listName, label)
	local guid = SafeCall(UnitGUID, 'target')
	local npcID = Marker.GetNpcID(guid)
	if not npcID then
		Print('Target an NPC first.')
		return
	end

	local list = Marker.GetSettings()[listName]
	list[npcID] = not list[npcID] or nil
	local name = SafeCall(UnitName, 'target') or ('NPC ' .. npcID)
	Print(string.format('%s %s %s.', name, list[npcID] and 'is now' or 'is no longer', label))
end

function Marker.HandleSlash(argument)
	local action = string.lower(string.match(argument or '', '^(%S*)') or '')
	local settings = Marker.GetSettings()

	if action == 'on' or action == 'off' then
		settings.enabled = action == 'on'
		if not settings.enabled then
			Wipe(Marker.assigned)
		end
		Marker.lastActive = nil
		Marker.ApplyPackBinding()
		Print('Smart marking turned ' .. action .. '.')
	elseif action == 'leader' or action == 'anyone' then
		settings.anyMember = action == 'anyone'
		Marker.lastActive = nil
		Marker.ApplyPackBinding()
		Print(settings.anyMember and 'Smart marking now marks for any group member, not only the leader.' or 'Smart marking now only marks when you lead the group.')
	elseif action == 'key' then
		Marker.SetPackKey(string.match(argument or '', '^%S*%s*(.-)%s*$'))
	elseif action == 'priority' then
		ToggleTargetNpc('priority', 'a kill priority')
	elseif action == 'ignore' then
		ToggleTargetNpc('ignore', 'ignored by smart marking')
	elseif action == 'clear' then
		Wipe(Marker.assigned)
		if Marker.CanMarkDirectly() and type(RemoveRaidTargets) == 'function' and pcall(RemoveRaidTargets) then
			Print('Cleared all raid icons.')
		else
			Print('Forgot the icons Prokin placed. Use the Clear All Marks key binding to remove them from mobs.')
		end
	else
		Marker.PrintStatus()
		Print('Commands: /pkm mark [on|off], /pkm mark key <key|none|default>, /pkm mark leader|anyone, /pkm mark priority (target), /pkm mark ignore (target), /pkm mark clear.')
	end
end

Marker.REVELATION_AURA_IDS = {
	[1248806] = true, -- From an earlier local build; not confirmed against the current client
	[1248808] = true, -- Mage
	[1323377] = true, -- Priest
	[1323392] = true, -- Warlock
	[1323400] = true, -- Druid
	[1323410] = true, -- Hunter
	[1323418] = true, -- Shaman
	[1323419] = true, -- Paladin
}

local function IsRevelationAura(spellID, auraName)
	if not IsSecret(spellID) and Marker.REVELATION_AURA_IDS[spellID] then
		return true
	end
	if type(auraName) == 'string' and not IsSecret(auraName) then
		return auraName:lower():find('revelation', 1, true) ~= nil
	end
	return false
end

local function ReadRevelationUpdateField(object, key)
	if type(object) ~= 'table' or IsSecret(object) then
		return nil
	end
	local ok, value = pcall(function()
		return object[key]
	end)
	if not ok or IsSecret(value) then
		return nil
	end
	return value
end

function Marker.CheckRevelationAura()
	local getAura = type(C_UnitAuras) == 'table' and C_UnitAuras.GetPlayerAuraBySpellID
	if type(getAura) == 'function' then
		for spellID in pairs(Marker.REVELATION_AURA_IDS) do
			local aura = SafeCall(getAura, spellID)
			local auraSpellID = ReadRevelationUpdateField(aura, 'spellId')
			local auraName = ReadRevelationUpdateField(aura, 'name')
			if aura and IsRevelationAura(auraSpellID, auraName) then
				Marker.NotifyRevelation(spellID)
				return
			end
		end
	end
	local getAuraByIndex = type(C_UnitAuras) == 'table' and C_UnitAuras.GetAuraDataByIndex
	if type(getAuraByIndex) == 'function' then
		for index = 1, 40 do
			local aura = SafeCall(getAuraByIndex, 'player', index, 'HELPFUL')
			if not aura then break end
			local spellID = ReadRevelationUpdateField(aura, 'spellId')
			local name = ReadRevelationUpdateField(aura, 'name')
			if IsRevelationAura(spellID, name) then
				Marker.NotifyRevelation(spellID)
				return
			end
		end
	end
	local found = false
	if type(UnitBuff) == 'function' then
		for index = 1, 40 do
			-- UnitBuff's 10th return is nameplateShowPersonal (or the old
			-- shouldConsolidate flag); spellID is the 11th return.
			local name, _, _, _, _, _, _, _, _, _, spellID = UnitBuff('player', index)
			if not name then break end
			if IsRevelationAura(spellID, name) then
				Marker.NotifyRevelation(spellID)
				found = true
				break
			end
		end
	end
	Marker.revelationWasActive = found
	Marker.RevelationDebug('full scan finished, found=' .. tostring(found))
end

local function CheckRevelationAuraUpdate(updateInfo)
	if type(updateInfo) ~= 'table' or IsSecret(updateInfo) or ReadRevelationUpdateField(updateInfo, 'isFullUpdate') then
		return false
	end

	local addedAuras = ReadRevelationUpdateField(updateInfo, 'addedAuras')
	if type(addedAuras) == 'table' then
		for _, aura in pairs(addedAuras) do
			local spellID = ReadRevelationUpdateField(aura, 'spellId')
			if IsRevelationAura(spellID, ReadRevelationUpdateField(aura, 'name')) then
				Marker.NotifyRevelation(spellID, true)
				return true
			end
		end
	end

	local updatedAuraInstanceIDs = ReadRevelationUpdateField(updateInfo, 'updatedAuraInstanceIDs')
	local unitAuras = type(C_UnitAuras) == 'table' and C_UnitAuras or nil
	local getAuraByInstanceID = unitAuras and unitAuras.GetAuraDataByAuraInstanceID
	if type(updatedAuraInstanceIDs) == 'table' and type(getAuraByInstanceID) == 'function' then
		for _, auraInstanceID in pairs(updatedAuraInstanceIDs) do
			local aura = SafeCall(getAuraByInstanceID, 'player', auraInstanceID)
			local spellID = ReadRevelationUpdateField(aura, 'spellId')
			if IsRevelationAura(spellID, ReadRevelationUpdateField(aura, 'name')) then
				Marker.NotifyRevelation(spellID, true)
				return true
			end
		end
	end
	return false
end

-- The Revelation sound can be turned off in Options ("Revelation proc sound").
function Marker.IsRevelationAlertEnabled()
	return type(ProkinMinimapDB) ~= 'table' or ProkinMinimapDB.showRevelationAlert ~= false
end

function Marker.NotifyRevelation(spellID, isRefresh)
	Marker.RevelationDebug(string.format('NotifyRevelation spellID=%s refresh=%s wasActive=%s', (IsSecret(spellID) and '<secret>' or tostring(spellID)), tostring(isRefresh), tostring(Marker.revelationWasActive)))
	if Marker.revelationWasActive and not isRefresh then return end
	Marker.revelationWasActive = true
	if not Marker.IsRevelationAlertEnabled() then
		return
	end
	-- A new proc is already announced by the engine sound (see SyncRevelationSounds); only a
	-- refresh, which the engine does not announce, or a client without AddAuraSound needs the
	-- addon to play the raid-warning sound itself.
	if isRefresh or not Marker.HasRevelationSounds() then
		Marker.PlayRevelationSound()
	end
end

function Marker.PlayRevelationSound()
	if type(PlaySoundFile) == 'function' and pcall(PlaySoundFile, Marker.REVELATION_SOUND_FILE_ID, 'Master') then
		return
	end
	if type(PlaySound) == 'function' then
		pcall(PlaySound, 8959, 'Master') -- RAID_WARNING sound kit
	end
end

-- In combat, WoW Forever hides aura spell IDs and names from addons, so the addon cannot tell
-- that Revelation landed until combat ends. C_UnitAuras.AddAuraSound asks the game itself to play
-- a sound the moment one of these spells is applied to the player, hidden or not. Registration
-- is refused in combat, so it happens on login and whenever combat ends.
Marker.REVELATION_SOUND_FILE_ID = 567397 -- Sound/Interface/RaidWarning.ogg

function Marker.HasRevelationSounds()
	return type(Marker.revelationSoundHandles) == 'table' and next(Marker.revelationSoundHandles) ~= nil
end

function Marker.SyncRevelationSounds()
	local unitAuras = type(C_UnitAuras) == 'table' and C_UnitAuras or nil
	if not unitAuras or type(unitAuras.AddAuraSound) ~= 'function' then
		return
	end
	if type(InCombatLockdown) == 'function' and InCombatLockdown() then
		return
	end
	local handles = Marker.revelationSoundHandles or {}
	Marker.revelationSoundHandles = handles

	if not Marker.IsRevelationAlertEnabled() then
		for spellID, handle in pairs(handles) do
			if type(unitAuras.RemoveAuraSound) == 'function' then
				pcall(unitAuras.RemoveAuraSound, handle)
			end
			handles[spellID] = nil
		end
		return
	end

	local trigger = type(Enum) == 'table' and type(Enum.UnitAuraSoundTrigger) == 'table' and Enum.UnitAuraSoundTrigger.Added or 0
	for spellID in pairs(Marker.REVELATION_AURA_IDS) do
		if not handles[spellID] then
			local ok, handle = pcall(unitAuras.AddAuraSound, trigger, {
				unitToken = 'player',
				spellID = spellID,
				soundFileID = Marker.REVELATION_SOUND_FILE_ID,
				outputChannel = 'Master',
				throttleSeconds = 1,
			})
			if ok and handle and not IsSecret(handle) then
				handles[spellID] = handle
			end
			Marker.RevelationDebug(string.format('AddAuraSound %d ok=%s handle=%s', spellID, tostring(ok), IsSecret(handle) and '<secret>' or tostring(handle)))
		end
	end
end

-- Revelation diagnostics: /pkm revelation prints a snapshot; /pkm revelation debug on records
-- every player UNIT_AURA in ProkinMinimapDB.revelationDebugLog (saved, capped) so the moment a
-- proc lands can be inspected after a /reload.
Marker.REVELATION_DEBUG_MAX = 400

local function DescribeValue(value)
	if IsSecret(value) then
		return '<secret>'
	end
	return tostring(value)
end

local function DescribeAura(aura)
	if IsSecret(aura) then
		return '<secret value>'
	end
	if aura == nil then
		return 'nil'
	end
	if type(aura) ~= 'table' then
		return type(aura)
	end
	local parts = {}
	for _, key in ipairs({ 'auraInstanceID', 'spellId', 'name', 'icon', 'sourceUnit', 'duration', 'expirationTime' }) do
		local ok, value = pcall(function()
			return aura[key]
		end)
		parts[#parts + 1] = key .. '=' .. (ok and DescribeValue(value) or '<error>')
	end
	return table.concat(parts, ' ')
end

function Marker.IsRevelationDebugOn()
	return type(ProkinMinimapDB) == 'table' and ProkinMinimapDB.revelationDebug == true
end

function Marker.RevelationDebug(message)
	if not Marker.IsRevelationDebugOn() then
		return
	end
	local log = ProkinMinimapDB.revelationDebugLog
	if type(log) ~= 'table' then
		log = {}
		ProkinMinimapDB.revelationDebugLog = log
	end
	local now = type(GetTime) == 'function' and GetTime() or 0
	local combat = type(InCombatLockdown) == 'function' and InCombatLockdown() and ' [combat]' or ''
	log[#log + 1] = string.format('%.3f%s %s', now, combat, message)
	while #log > Marker.REVELATION_DEBUG_MAX do
		table.remove(log, 1)
	end
end

function Marker.DescribeAuraUpdate(updateInfo)
	if IsSecret(updateInfo) or type(updateInfo) ~= 'table' then
		return 'updateInfo=' .. DescribeValue(updateInfo)
	end
	local secretAuras = type(C_Secrets) == 'table' and type(C_Secrets.ShouldAurasBeSecret) == 'function' and select(2, pcall(C_Secrets.ShouldAurasBeSecret))
	local parts = { 'aurasSecret=' .. DescribeValue(secretAuras), 'isFullUpdate=' .. DescribeValue(updateInfo.isFullUpdate) }
	local added = updateInfo.addedAuras
	if type(added) == 'table' and not IsSecret(added) then
		for index, aura in pairs(added) do
			parts[#parts + 1] = 'added[' .. tostring(index) .. ']{' .. DescribeAura(aura) .. '}'
			local instanceID = ReadRevelationUpdateField(aura, 'auraInstanceID')
			local getByID = type(C_UnitAuras) == 'table' and C_UnitAuras.GetAuraDataByAuraInstanceID
			if instanceID and type(getByID) == 'function' then
				local ok, fresh = pcall(getByID, 'player', instanceID)
				parts[#parts + 1] = '  byInstance{' .. (ok and DescribeAura(fresh) or 'error') .. '}'
			end
		end
	elseif IsSecret(added) or added ~= nil then
		parts[#parts + 1] = 'addedAuras=' .. DescribeValue(added)
	end
	for _, key in ipairs({ 'updatedAuraInstanceIDs', 'removedAuraInstanceIDs' }) do
		local list = updateInfo[key]
		if type(list) == 'table' and not IsSecret(list) then
			local ids = {}
			for _, id in pairs(list) do
				ids[#ids + 1] = DescribeValue(id)
			end
			parts[#parts + 1] = key .. '={' .. table.concat(ids, ',') .. '}'
		elseif IsSecret(list) or list ~= nil then
			parts[#parts + 1] = key .. '=' .. DescribeValue(list)
		end
	end
	return table.concat(parts, ' ')
end

function Marker.DiagnoseRevelation(print)
	print = print or Print
	print(string.format('Revelation: alert %s, wasActive=%s, issecretvalue=%s, combat=%s.',
		Marker.IsRevelationAlertEnabled() and 'on' or 'off', tostring(Marker.revelationWasActive),
		tostring(type(issecretvalue) == 'function'), tostring(type(InCombatLockdown) == 'function' and InCombatLockdown())))
	if type(C_Secrets) == 'table' then
		local function Ask(name, ...)
			local fn = C_Secrets[name]
			if type(fn) ~= 'function' then
				return 'n/a'
			end
			local ok, result = pcall(fn, ...)
			return ok and DescribeValue(result) or 'error'
		end
		print(string.format('  HasSecretRestrictions=%s ShouldAurasBeSecret=%s', Ask('HasSecretRestrictions'), Ask('ShouldAurasBeSecret')))
		for spellID in pairs(Marker.REVELATION_AURA_IDS) do
			print(string.format('  %d: GetSpellAuraSecrecy=%s (0 never, 1 always, 2 in combat) ShouldSpellAuraBeSecret=%s',
				spellID, Ask('GetSpellAuraSecrecy', spellID), Ask('ShouldSpellAuraBeSecret', spellID)))
		end
	end
	local soundCount = 0
	for _ in pairs(Marker.revelationSoundHandles or {}) do
		soundCount = soundCount + 1
	end
	print(string.format('  Engine proc sounds registered: %d (AddAuraSound %s).', soundCount,
		type(C_UnitAuras) == 'table' and type(C_UnitAuras.AddAuraSound) == 'function' and 'available' or 'missing'))
	local unitAuras = type(C_UnitAuras) == 'table' and C_UnitAuras or {}
	if type(unitAuras.GetPlayerAuraBySpellID) == 'function' then
		for spellID in pairs(Marker.REVELATION_AURA_IDS) do
			local ok, aura = pcall(unitAuras.GetPlayerAuraBySpellID, spellID)
			if not ok or IsSecret(aura) or aura ~= nil then
				print(string.format('  GetPlayerAuraBySpellID(%d): %s', spellID, ok and DescribeAura(aura) or 'error'))
			end
		end
	end
	if type(unitAuras.GetAuraDataByIndex) == 'function' then
		for index = 1, 40 do
			local ok, aura = pcall(unitAuras.GetAuraDataByIndex, 'player', index, 'HELPFUL')
			if not ok or (not IsSecret(aura) and aura == nil) then break end
			print(string.format('  buff %d: %s', index, DescribeAura(aura)))
		end
	elseif type(UnitBuff) == 'function' then
		for index = 1, 40 do
			local name, icon, _, _, _, _, _, _, _, _, spellID = UnitBuff('player', index)
			if not IsSecret(name) and name == nil then break end
			print(string.format('  UnitBuff %d: name=%s spellID=%s icon=%s', index, DescribeValue(name), DescribeValue(spellID), DescribeValue(icon)))
		end
	end
	local log = type(ProkinMinimapDB) == 'table' and ProkinMinimapDB.revelationDebugLog
	print(string.format('Revelation debug logging is %s; %d entries saved.', Marker.IsRevelationDebugOn() and 'on' or 'off', type(log) == 'table' and #log or 0))
end

function Marker.OnEvent(_, event, ...)
	if event == 'UNIT_AURA' then
		local unit, updateInfo = ...
		if unit == 'player' then
			if Marker.IsRevelationDebugOn() then
				Marker.RevelationDebug('UNIT_AURA ' .. Marker.DescribeAuraUpdate(updateInfo))
			end
			if not CheckRevelationAuraUpdate(updateInfo) then
				Marker.CheckRevelationAura()
			end
		end
		return
	end

	if event == 'COMBAT_LOG_EVENT_UNFILTERED' then
		if type(CombatLogGetCurrentEventInfo) == 'function' then
			local _, subevent, _, _, _, _, _, destGUID, _, _, _, spellID, spellName = CombatLogGetCurrentEventInfo()
			if not IsSecret(subevent) and (subevent == 'SPELL_AURA_APPLIED' or subevent == 'SPELL_AURA_REFRESH')
				and not IsSecret(destGUID) and destGUID == UnitGUID('player')
				and IsRevelationAura(spellID, spellName) then
				Marker.NotifyRevelation(spellID, subevent == 'SPELL_AURA_REFRESH')
				return
			end
			if not IsSecret(subevent) and subevent == 'UNIT_DIED' and not IsSecret(destGUID) then
				Marker.OnUnitDied(destGUID)
			end
		end
		return
	end

	-- A refused call does not raise a Lua error, so watch for the game blocking one.
	if event == 'ADDON_ACTION_FORBIDDEN' or event == 'ADDON_ACTION_BLOCKED' then
		local addon, fn = ...
		if addon == ADDON_NAME and type(fn) == 'string' and fn:find('SetRaidTarget', 1, true) and not Marker.directBlocked then
			Marker.directBlocked = true
			Print('The game refused a raid icon. Use the Mark Mob key binding to mark instead.')
		end
		return
	end

	if event == 'PLAYER_ENTERING_WORLD' or event == 'GROUP_ROSTER_UPDATE' or event == 'PARTY_LEADER_CHANGED' then
		if event == 'PLAYER_ENTERING_WORLD' then
			Marker.revelationWasActive = false
			Marker.SyncRevelationSounds()
			Wipe(Marker.assigned)
			Wipe(Marker.tankMarked)
			if Marker.IS_FOREVER and type(C_Timer) == 'table' and C_Timer.After then
				C_Timer.After(3, Marker.EnsurePackMacro)
			end
		end
		Marker.AnnounceState()
		Marker.ApplyPackBinding()
	end

	if event == 'PLAYER_REGEN_ENABLED' then
		Marker.SyncRevelationSounds()
	end

	if event == 'UPDATE_BINDINGS' or (event == 'PLAYER_REGEN_ENABLED' and Marker.bindingPending) then
		Marker.ApplyPackBinding()
	end

	-- The prepared Mark Pack macro and binding remain in place through combat lockdown.

	if Marker.IsActive() or Marker.CanUsePack() then
		Marker.Scan()
	elseif Marker.packButton and Marker.packButton.pending then
		Marker.UpdatePackButton(nil, false)
	end
end

if type(CreateFrame) == 'function' then
	BINDING_HEADER_PROKINMINIMAP = 'Prokin Minimap'
	_G['BINDING_NAME_CLICK ProkinMinimapMarkButton:LeftButton'] = 'Mark Mob (smart marking)'
	_G['BINDING_NAME_CLICK ProkinMinimapClearMarksButton:LeftButton'] = 'Clear All Marks'
	_G['BINDING_NAME_CLICK ProkinMinimapMarkPackButton:LeftButton'] = 'Mark Pack (smart marking)'

	Marker.EnsureKeyButton()
	Marker.EnsurePackButton()
	local events = CreateFrame('Frame')
	for _, event in ipairs({ 'UNIT_AURA', 'PLAYER_ENTERING_WORLD', 'GROUP_ROSTER_UPDATE', 'PARTY_LEADER_CHANGED', 'UPDATE_MOUSEOVER_UNIT', 'PLAYER_TARGET_CHANGED', 'NAME_PLATE_UNIT_ADDED', 'PLAYER_REGEN_DISABLED', 'PLAYER_REGEN_ENABLED', 'ADDON_ACTION_FORBIDDEN', 'ADDON_ACTION_BLOCKED', 'UPDATE_BINDINGS' }) do
		events:RegisterEvent(event)
	end
	-- WoW Forever restricts the combat log: registering it is a forbidden action there, even inside
	-- pcall. Marking on Forever comes from key presses, and deaths are seen on the mobs instead.
	if not Marker.IS_FOREVER then
		events:RegisterEvent('COMBAT_LOG_EVENT_UNFILTERED')
	end
	events:SetScript('OnEvent', Marker.OnEvent)

	local elapsedSinceScan = 0
	events:SetScript('OnUpdate', function(_, elapsed)
		elapsedSinceScan = elapsedSinceScan + elapsed
		if elapsedSinceScan >= Marker.SCAN_INTERVAL then
			elapsedSinceScan = 0
			-- Keeps the Mark Pack override current as settings and group state change.
			if not Marker.bindingPending then
				Marker.ApplyPackBinding()
			end
			if Marker.IsActive() or Marker.CanUsePack() then
				Marker.Scan()
			end
		end
	end)
end
