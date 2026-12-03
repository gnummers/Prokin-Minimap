-- Prokin-Minimap Downrank (test module)
--
-- One mouseover macro that casts the best rank a low-level target can take.
--
-- The client only drops to a lower rank ("Target is too low level") when a spell is
-- cast from an action-bar slot; /cast in a macro always sends the top rank. So the
-- plain spell sits in a hidden action slot, and hidden secure buttons use that slot
-- on a fixed unit (type "action" is the same path a real action button takes). The
-- macro's conditionals only pick which button to click, so nothing is edited in
-- combat and it works mid-fight.
--
-- Covers the buffs, shields and heals over time with several ranks that can be cast on other
-- players: Priest, Druid, Paladin, Mage and Shaman. The other classes have none.
-- Setup runs by itself on every login and /reload (after combat if needed).
--
--   /pkm downrank auto       turn that automatic setup on or off
--   /pkm downrank            set up now: put your class's spells in hidden slots 24 and down and build
--                            their macros (see CLASS_SPELLS)
--   /pkm downrank slot <n>   use different hidden action slots (n and down; default 24 = bar page 2)
--   /pkm downrank force      set up even if the hidden slot holds something else (it gets replaced)
--   /pkm downrank debug      toggle chat lines showing which rank was cast on whom
--   /pkm downrank status     show the slot, its contents, and your mouseover/target level

local downrank = _G.ProkinMinimapDownrank or {}
_G.ProkinMinimapDownrank = downrank

local PREFIX = '|cff66ccffProkin-Minimap Downrank:|r '
-- Per class, in hidden-slot order (24, 23, 22...). Add new spells at the END of a class's list:
-- the position decides the slot. Single-rank spells are left out, there is nothing to drop to.
--   id     rank 1, used to get the spell's name in the player's language
--   key    short name for the hidden buttons (macro text is capped at 255 characters)
--   macro  macro name (capped at 16 characters)
--   ranks  only for spells the client doesn't down-rank from an action slot: every rank's ID.
--          Out of combat the button picks the exact rank itself, see PickExactRank
-- Power Word: Shield only works on party or raid members (a game rule): anyone else
-- gives "Invalid target", whatever the rank. Spells a client doesn't have are skipped.
local CLASS_SPELLS = {
	PRIEST = {
		{ id = 139, name = 'Renew', key = 'Renew', macro = 'PKM Renew' },
		{ id = 17, name = 'Power Word: Shield', key = 'PowerWordShield', macro = 'PKM PW Shield' },
		{ id = 1243, name = 'Power Word: Fortitude', key = 'PowerWordFortitude', macro = 'PKM PW Fort' },
		{ id = 14752, name = 'Divine Spirit', key = 'DivineSpirit', macro = 'PKM Div Spirit' },
		{ id = 976, name = 'Shadow Protection', key = 'ShadowProtection', macro = 'PKM Shadow Prot' },
		{ id = 21562, name = 'Prayer of Fortitude', key = 'PrayerFort', macro = 'PKM Prayer Fort' },
	},
	DRUID = {
		{ id = 1126, name = 'Mark of the Wild', key = 'Mark', macro = 'PKM Mark' },
		{ id = 467, name = 'Thorns', key = 'Thorns', macro = 'PKM Thorns' },
		{ id = 774, name = 'Rejuvenation', key = 'Rejuv', macro = 'PKM Rejuv' },
		{ id = 8936, name = 'Regrowth', key = 'Regrowth', macro = 'PKM Regrowth',
			ranks = { 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858, 26980 } },
		{ id = 21849, name = 'Gift of the Wild', key = 'Gift', macro = 'PKM Gift' },
	},
	PALADIN = {
		{ id = 19740, name = 'Blessing of Might', key = 'Might', macro = 'PKM Might' },
		{ id = 19742, name = 'Blessing of Wisdom', key = 'Wisdom', macro = 'PKM Wisdom' },
		{ id = 1022, name = 'Blessing of Protection', key = 'Protection', macro = 'PKM Protection' },
		{ id = 6940, name = 'Blessing of Sacrifice', key = 'Sacrifice', macro = 'PKM Sacrifice' },
		{ id = 25782, name = 'Greater Blessing of Might', key = 'GMight', macro = 'PKM G Might' },
		{ id = 25894, name = 'Greater Blessing of Wisdom', key = 'GWisdom', macro = 'PKM G Wisdom' },
		{ id = 20911, name = 'Blessing of Sanctuary', key = 'Sanctuary', macro = 'PKM Sanctuary' },
		{ id = 19977, name = 'Blessing of Light', key = 'Light', macro = 'PKM Light' },
	},
	MAGE = {
		{ id = 1459, name = 'Arcane Intellect', key = 'Intellect', macro = 'PKM Intellect' },
		{ id = 604, name = 'Dampen Magic', key = 'Dampen', macro = 'PKM Dampen' },
		{ id = 1008, name = 'Amplify Magic', key = 'Amplify', macro = 'PKM Amplify' },
	},
	SHAMAN = {
		{ id = 408521, name = 'Riptide', key = 'Riptide', macro = 'PKM Riptide' },
		{ id = 974, name = 'Earth Shield', key = 'EarthShield', macro = 'PKM Earth Shld' },
	},
}
local SPELLS = CLASS_SPELLS[select(2, UnitClass('player')) or ''] or {}
local UNITS = { 'mouseover', 'target', 'player' }
local DEFAULT_SLOT = 24 -- bar page 2, button 12; further spells go down from here

local function Print(message)
	DEFAULT_CHAT_FRAME:AddMessage(PREFIX .. message)
end

local function GetDB()
	if type(ProkinMinimapDB) ~= 'table' then
		ProkinMinimapDB = {}
	end
	if type(ProkinMinimapDB.downrank) ~= 'table' then
		ProkinMinimapDB.downrank = {}
	end
	return ProkinMinimapDB.downrank
end

local function GetSlot(entry)
	-- one slot per spell; the first spell uses the configured slot, the rest count down
	-- (counting up from 24 would run into slot 25+, the Right bar). The setting is account-wide,
	-- so keep room for classes with more spells
	local base = math.max(tonumber(GetDB().slot) or DEFAULT_SLOT, #SPELLS)
	for index, other in ipairs(SPELLS) do
		if other == entry then
			return base - (index - 1)
		end
	end
	return base
end

local function ButtonName(entry, unit)
	return 'ProkinDownrank' .. entry.key .. '_' .. unit
end

local function SpellName(spellID)
	if C_Spell and C_Spell.GetSpellName then
		return C_Spell.GetSpellName(spellID)
	end
	return (GetSpellInfo(spellID))
end

-- the spell's name in the player's language
local function EntryName(entry)
	return SpellName(entry.id) or entry.name
end

-- the level a rank is learned at, or nil when the client won't say
local function LearnedLevel(spellID)
	local get = C_Spell and C_Spell.GetSpellLevelLearned or GetSpellLevelLearned
	local level = get and get(spellID)
	if type(issecretvalue) == 'function' and issecretvalue(level) then
		return nil
	end
	return level and level > 0 and level or nil
end

local function IsKnown(spellID)
	if C_SpellBook and C_SpellBook.IsSpellKnown then
		return C_SpellBook.IsSpellKnown(spellID)
	end
	return IsSpellKnown and IsSpellKnown(spellID)
end

local function SpellRank(spellID)
	if C_Spell and C_Spell.GetSpellSubtext then
		return C_Spell.GetSpellSubtext(spellID)
	end
	if GetSpellSubtext then
		return GetSpellSubtext(spellID)
	end
	return nil
end

-- spellID of the highest known rank of a spell, from the spellbook
local function FindSpellID(spell)
	local found
	if C_SpellBook and C_SpellBook.GetNumSpellBookSkillLines then
		local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player or 0
		for tab = 1, C_SpellBook.GetNumSpellBookSkillLines() do
			local line = C_SpellBook.GetSpellBookSkillLineInfo(tab)
			if line then
				for i = line.itemIndexOffset + 1, line.itemIndexOffset + line.numSpellBookItems do
					local info = C_SpellBook.GetSpellBookItemInfo(i, bank)
					if info and info.name == spell and not info.isPassive then
						found = info.spellID or info.actionID
					end
				end
			end
		end
	else
		local book = BOOKTYPE_SPELL or 'spell'
		for tab = 1, GetNumSpellTabs() do
			local _, _, offset, count = GetSpellTabInfo(tab)
			for i = offset + 1, offset + count do
				local kind, id = GetSpellBookItemInfo(i, book)
				if kind == 'SPELL' and GetSpellBookItemName(i, book) == spell then
					found = id
				end
			end
		end
	end
	return found
end

---------------------------------------------------------------------------
-- Hidden secure buttons
---------------------------------------------------------------------------
local buttons = {}

-- The highest known rank this unit's level can take: a rank goes on players down to 10 levels
-- below the level it is learned at. nil when that can't be worked out.
local function PickExactRank(entry, unit)
	local level = UnitLevel(unit) -- 0 when there is no such unit
	if (type(issecretvalue) == 'function' and issecretvalue(level)) or not level or level <= 0 then
		return nil
	end
	local best, bestLevel
	for _, spellID in ipairs(entry.ranks) do
		local learned = IsKnown(spellID) and LearnedLevel(spellID)
		if learned and level >= learned - 10 and (not bestLevel or learned > bestLevel) then
			best, bestLevel = spellID, learned
		end
	end
	return best
end

-- Attributes can't change in combat, so the exact rank is only used out of combat and is undone
-- right after the click: a fight always starts with the action slot, never with a stale low rank.
local function AddExactRank(button, entry, unit)
	button:SetScript('PreClick', function(self)
		if InCombatLockdown() then
			return
		end
		local spellID = PickExactRank(entry, unit)
		if spellID then
			self:SetAttribute('spell', spellID)
			self:SetAttribute('type', 'spell')
		end
	end)
	button:SetScript('PostClick', function(self)
		if InCombatLockdown() then
			downrank.pendingUpdate = true
		else
			self:SetAttribute('type', 'action')
		end
	end)
end

local function UpdateButtons()
	if InCombatLockdown() then
		downrank.pendingUpdate = true
		return
	end
	downrank.pendingUpdate = nil
	for _, spell in ipairs(SPELLS) do
		for _, unit in ipairs(UNITS) do
			local name = ButtonName(spell, unit)
			local button = buttons[name]
			if not button then
				button = CreateFrame('Button', name, UIParent, 'SecureActionButtonTemplate')
				button:RegisterForClicks('AnyDown', 'AnyUp')
				button:Hide()
				buttons[name] = button
				if spell.ranks then
					AddExactRank(button, spell, unit)
				end
			end
			button:SetAttribute('type', 'action')
			button:SetAttribute('action', GetSlot(spell))
			button:SetAttribute('unit', unit)
		end
	end
end

local function MacroBody(spell)
	local function click(unit)
		return ButtonName(spell, unit) .. ' LeftButton 1'
	end
	local clicks = '\n/click [@mouseover,help,nodead] ' .. click('mouseover')
		.. '; [help,nodead] ' .. click('target')
		.. '; ' .. click('player')
	local body = '#showtooltip ' .. EntryName(spell) .. clicks
	-- long names in some languages: the clicks matter more than the tooltip
	return #body <= 255 and body or ('#showtooltip' .. clicks)
end

-- returns the macro's index (nil when there is no room) and whether it was just created
local function EnsureMacro(name, body)
	local index = GetMacroIndexByName(name)
	if index and index > 0 then
		local _, _, current = GetMacroInfo(index)
		if current ~= body then
			EditMacro(index, name, 'INV_MISC_QUESTIONMARK', body)
		end
		return GetMacroIndexByName(name), false
	end
	local accountCount, characterCount = GetNumMacros()
	if characterCount < (MAX_CHARACTER_MACROS or 18) then
		return CreateMacro(name, 'INV_MISC_QUESTIONMARK', body, true), true
	elseif accountCount < (MAX_ACCOUNT_MACROS or 120) then
		return CreateMacro(name, 'INV_MISC_QUESTIONMARK', body, false), true
	end
	return nil, false
end

-- true when newID is a higher rank than the one in the slot (learned since it was placed)
local function IsHigherRank(newID, oldID)
	if newID == oldID then
		return false
	end
	local new, old = LearnedLevel(newID), LearnedLevel(oldID)
	return new ~= nil and old ~= nil and new > old
end

local function DescribeSlot(slot)
	local kind, id = GetActionInfo(slot)
	if not kind then
		return 'empty'
	end
	if kind == 'spell' then
		local rank = SpellRank(id)
		return (SpellName(id) or ('spell ' .. id)) .. (rank and rank ~= '' and (' (' .. rank .. ')') or '')
	end
	if kind == 'macro' then
		return 'macro ' .. (GetMacroInfo(id) or tostring(id))
	end
	return kind .. ' ' .. tostring(id)
end

---------------------------------------------------------------------------
-- Setup
---------------------------------------------------------------------------
-- auto: run from AutoSetup. Only speaks up when something was created or is in the way, and
-- doesn't put a macro on the cursor
function downrank.Setup(force, auto)
	if InCombatLockdown() then
		Print('Not in combat, please.')
		return
	end
	if #SPELLS == 0 then
		Print('Your class has no buffs or heals over time with ranks to cast on other players.')
		return
	end
	UpdateButtons()

	local lastMacro, anyCreated
	local blocked = {}
	for _, entry in ipairs(SPELLS) do
		local spell = EntryName(entry)
		local slot = GetSlot(entry)
		local spellID = FindSpellID(spell)
		if not spellID then
			if not auto then
				Print(spell .. ' is not in your spellbook - skipped.')
			end
		else
			local kind, id = GetActionInfo(slot)
			local holdsSpell = kind == 'spell' and SpellName(id) == spell
			if kind and not holdsSpell and not force then
				table.insert(blocked, string.format('slot %d (for %s) holds %s', slot, spell, DescribeSlot(slot)))
			else
				if not holdsSpell or IsHigherRank(spellID, id) then
					ClearCursor()
					if kind then
						PickupAction(slot)
						ClearCursor()
					end
					if C_Spell and C_Spell.PickupSpell then
						C_Spell.PickupSpell(spellID)
					else
						PickupSpell(spellID)
					end
					PlaceAction(slot)
					ClearCursor()
				end

				local macroName = entry.macro
				local index, created = EnsureMacro(macroName, MacroBody(entry))
				if index and index > 0 then
					lastMacro = index
					anyCreated = anyCreated or created
					if created or not auto then
						Print(string.format('%s: plain spell in hidden slot %d, macro "%s" ready.', spell, slot, macroName))
					end
				else
					Print('No free macro slot for ' .. macroName .. '.')
				end
			end
		end
	end

	if #blocked > 0 then
		Print('Not set up, the hidden slot is in use: ' .. table.concat(blocked, '; ') .. '. Use /pkm downrank slot <n> for free slots, or /pkm downrank force to replace what is there.')
	end
	if auto then
		if anyCreated then
			Print('Drag the new macros from /macro to your bars.')
		end
	elseif lastMacro then
		ClearCursor()
		PickupMacro(lastMacro)
		Print('The last macro is on your cursor - drop it on a bar; drag the others from /macro (character tab). Turn on /pkm downrank debug to see which rank goes out.')
	end
end

-- Runs on every login and /reload, for classes with spells in CLASS_SPELLS, unless /pkm downrank auto turned it off.
-- Never replaces anything else that is in a hidden slot.
function downrank.AutoSetup()
	if GetDB().auto == false or #SPELLS == 0 then
		return
	end
	if InCombatLockdown() then
		downrank.pendingAuto = true
		return
	end
	downrank.pendingAuto = nil
	downrank.Setup(false, true)
end

function downrank.Status()
	for _, entry in ipairs(SPELLS) do
		local slot = GetSlot(entry)
		Print(string.format('%s: hidden slot %d holds %s.', EntryName(entry), slot, DescribeSlot(slot)))
	end
	for _, unit in ipairs({ 'mouseover', 'target' }) do
		if UnitExists(unit) then
			Print(string.format('%s: %s, level %s.', unit, UnitName(unit) or '?', tostring(UnitLevel(unit))))
		end
	end
	Print('Debug output is ' .. (GetDB().debug and 'on.' or 'off.'))
end

function downrank.HandleSlash(remainder)
	local action, value = string.match(remainder or '', '^(%S*)%s*(.-)%s*$')
	action = string.lower(action or '')

	if action == '' or action == 'setup' then
		downrank.Setup(false)
	elseif action == 'force' then
		downrank.Setup(true)
	elseif action == 'slot' then
		local slot = tonumber(value)
		if not slot or slot < math.max(#SPELLS, 1) or slot > 120 then
			Print(string.format('Usage: /pkm downrank slot <%d-120> (your %d spells use that slot and the ones below it)', math.max(#SPELLS, 1), #SPELLS))
			return
		end
		if InCombatLockdown() then
			Print('Not in combat, please.')
			return
		end
		GetDB().slot = math.floor(slot)
		UpdateButtons()
		Print(string.format('Hidden slot set to %d. Run /pkm downrank again to put the spell there.', GetDB().slot))
	elseif action == 'auto' then
		GetDB().auto = GetDB().auto == false
		Print('Automatic setup on login is ' .. (GetDB().auto and 'on.' or 'off.'))
	elseif action == 'debug' then
		GetDB().debug = not GetDB().debug
		Print('Debug output is ' .. (GetDB().debug and 'on.' or 'off.'))
	elseif action == 'status' then
		downrank.Status()
	else
		Print('Commands: /pkm downrank [setup|auto|force|slot <n>|debug|status]')
	end
end

---------------------------------------------------------------------------
-- Events: create buttons, finish deferred updates, debug output
---------------------------------------------------------------------------
local function IsWatched(spellID)
	local name = SpellName(spellID)
	for _, entry in ipairs(SPELLS) do
		if name and name == EntryName(entry) then
			return true
		end
	end
	return false
end

local lastTargetName

local events = CreateFrame('Frame')
events:RegisterEvent('PLAYER_LOGIN')
events:RegisterEvent('PLAYER_REGEN_ENABLED')
events:RegisterEvent('UNIT_SPELLCAST_SENT')
events:RegisterEvent('UNIT_SPELLCAST_SUCCEEDED')
events:RegisterEvent('UI_ERROR_MESSAGE')
events:SetScript('OnEvent', function(_, event, ...)
	if event == 'PLAYER_LOGIN' then
		UpdateButtons()
		-- give the client a moment to load the spellbook and macros
		C_Timer.After(5, downrank.AutoSetup)
		return
	end
	if event == 'PLAYER_REGEN_ENABLED' then
		if downrank.pendingUpdate then
			UpdateButtons()
		end
		if downrank.pendingAuto then
			downrank.AutoSetup()
		end
		return
	end

	if not GetDB().debug then
		return
	end

	if event == 'UNIT_SPELLCAST_SENT' then
		local unit, targetName, _, spellID = ...
		if unit == 'player' and IsWatched(spellID) then
			lastTargetName = targetName
		end
	elseif event == 'UNIT_SPELLCAST_SUCCEEDED' then
		local unit, _, spellID = ...
		local spell = SpellName(spellID)
		if unit == 'player' and IsWatched(spellID) then
			local rank = SpellRank(spellID)
			Print(string.format('Cast %s %s on %s.', spell, (rank and rank ~= '') and rank or '(no rank text)', lastTargetName and lastTargetName ~= '' and lastTargetName or '?'))
		end
	elseif event == 'UI_ERROR_MESSAGE' then
		local _, message = ...
		if type(message) == 'string' and string.find(string.lower(message), 'too low') then
			Print('|cffff5555Error:|r ' .. message)
		end
	end
end)
