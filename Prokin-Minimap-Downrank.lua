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
--   /pkm downrank            set up: put Renew, Power Word: Shield and Power Word: Fortitude in hidden
--                            slots 24, 23, 22 and build the macros PKM Renew, PKM PW Shield, PKM PW Fort
--   /pkm downrank slot <n>   use different hidden action slots (n, n-1, n-2; default 24 = bar page 2)
--   /pkm downrank force      set up even if the hidden slot holds something else (it gets replaced)
--   /pkm downrank debug      toggle chat lines showing which rank was cast on whom
--   /pkm downrank status     show the slot, its contents, and your mouseover/target level

local downrank = _G.ProkinMinimapDownrank or {}
_G.ProkinMinimapDownrank = downrank

local PREFIX = '|cff66ccffProkin-Minimap Downrank:|r '
-- Spells handled by this test module, in hidden-slot order, with their macro names
-- (macro names are capped at 16 characters, so the long ones are shortened).
local SPELLS = { 'Renew', 'Power Word: Shield', 'Power Word: Fortitude' }
local MACRO_NAMES = {
	['Renew'] = 'PKM Renew',
	['Power Word: Shield'] = 'PKM PW Shield',
	['Power Word: Fortitude'] = 'PKM PW Fort',
}
local UNITS = { 'mouseover', 'target', 'player' }
local DEFAULT_SLOT = 24 -- bar page 2, button 12; further spells go down from here (23, 22)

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

local function GetSlot(spell)
	local db = GetDB()
	-- one slot per spell; the first spell uses the configured slot, the rest count down
	-- (counting up from 24 would run into slot 25+, the Right bar)
	local base = tonumber(db.slot) or DEFAULT_SLOT
	for index, name in ipairs(SPELLS) do
		if name == spell then
			return base - (index - 1)
		end
	end
	return base
end

local function ButtonName(spell, unit)
	return 'ProkinDownrank' .. (spell:gsub('[^%a]', '')) .. '_' .. unit
end

local function SpellName(spellID)
	if C_Spell and C_Spell.GetSpellName then
		return C_Spell.GetSpellName(spellID)
	end
	return (GetSpellInfo(spellID))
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
	return '#showtooltip ' .. spell
		.. '\n/click [@mouseover,help,nodead] ' .. click('mouseover')
		.. '; [help,nodead] ' .. click('target')
		.. '; ' .. click('player')
end

local function EnsureMacro(name, body)
	local index = GetMacroIndexByName(name)
	if index and index > 0 then
		EditMacro(index, name, 'INV_MISC_QUESTIONMARK', body)
		return GetMacroIndexByName(name)
	end
	local _, characterCount = GetNumMacros()
	if characterCount < (MAX_CHARACTER_MACROS or 18) then
		return CreateMacro(name, 'INV_MISC_QUESTIONMARK', body, true)
	end
	return CreateMacro(name, 'INV_MISC_QUESTIONMARK', body, false)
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
function downrank.Setup(force)
	if InCombatLockdown() then
		Print('Not in combat, please.')
		return
	end
	UpdateButtons()

	local lastMacro
	for _, spell in ipairs(SPELLS) do
		local slot = GetSlot(spell)
		local spellID = FindSpellID(spell)
		if not spellID then
			Print(spell .. ' is not in your spellbook - skipped.')
		else
			local kind, id = GetActionInfo(slot)
			local holdsSpell = kind == 'spell' and SpellName(id) == spell
			if kind and not holdsSpell and not force then
				Print(string.format('Action slot %d already holds %s. Use /pkm downrank slot <n> for a free slot, or /pkm downrank force to replace it.', slot, DescribeSlot(slot)))
			else
				if not holdsSpell then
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

				local macroName = MACRO_NAMES[spell] or ('PKM ' .. spell:sub(1, 12))
				local index = EnsureMacro(macroName, MacroBody(spell))
				if index and index > 0 then
					lastMacro = index
					Print(string.format('%s: plain spell in hidden slot %d, macro "%s" ready.', spell, slot, macroName))
				else
					Print('No free macro slot for ' .. macroName .. '.')
				end
			end
		end
	end

	if lastMacro then
		ClearCursor()
		PickupMacro(lastMacro)
		Print('The last macro is on your cursor - drop it on a bar; drag the others from /macro (character tab). Turn on /pkm downrank debug to see which rank goes out.')
	end
end

function downrank.Status()
	for _, spell in ipairs(SPELLS) do
		local slot = GetSlot(spell)
		Print(string.format('%s: hidden slot %d holds %s.', spell, slot, DescribeSlot(slot)))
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
		if not slot or slot < #SPELLS or slot > 120 then
			Print(string.format('Usage: /pkm downrank slot <%d-120> (the %d spells use that slot and the ones below it)', #SPELLS, #SPELLS))
			return
		end
		if InCombatLockdown() then
			Print('Not in combat, please.')
			return
		end
		GetDB().slot = math.floor(slot)
		UpdateButtons()
		Print(string.format('Hidden slot set to %d. Run /pkm downrank again to put the spell there.', GetDB().slot))
	elseif action == 'debug' then
		GetDB().debug = not GetDB().debug
		Print('Debug output is ' .. (GetDB().debug and 'on.' or 'off.'))
	elseif action == 'status' then
		downrank.Status()
	else
		Print('Commands: /pkm downrank [setup|force|slot <n>|debug|status]')
	end
end

---------------------------------------------------------------------------
-- Events: create buttons, finish deferred updates, debug output
---------------------------------------------------------------------------
local watched = {}
for _, spell in ipairs(SPELLS) do
	watched[spell] = true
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
		return
	end
	if event == 'PLAYER_REGEN_ENABLED' then
		if downrank.pendingUpdate then
			UpdateButtons()
		end
		return
	end

	if not GetDB().debug then
		return
	end

	if event == 'UNIT_SPELLCAST_SENT' then
		local unit, targetName, _, spellID = ...
		if unit == 'player' and watched[SpellName(spellID) or ''] then
			lastTargetName = targetName
		end
	elseif event == 'UNIT_SPELLCAST_SUCCEEDED' then
		local unit, _, spellID = ...
		local spell = SpellName(spellID)
		if unit == 'player' and watched[spell or ''] then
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
