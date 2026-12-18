-- Extended Target Window for WoW: Forever. This module only uses in-game addon APIs.
local ADDON_NAME = ...
local ExtendedTarget = {}
_G.ProkinMinimapExtendedTarget = ExtendedTarget
ExtendedTarget.MOB_ROLES = type(ExtendedTarget.MOB_ROLES) == 'table' and ExtendedTarget.MOB_ROLES or {}

local INTERFACE_VERSION = select(4, GetBuildInfo()) or 0
local IS_FOREVER = INTERFACE_VERSION >= 16000 and INTERFACE_VERSION < 20000
local DEFAULTS = { enabled = true, debugOptIn = false, width = 260, height = 300, rowScale = 1, orientation = 'VERTICAL', locked = false, point = 'CENTER', x = 320, y = 0 }
local ROW_HEIGHT = 42
local CARD_WIDTH = 112
-- Secure action buttons must keep stable unit tokens and positions in combat.
-- One row per nameplate token allows hardware-click targeting without trying
-- to rewrite protected attributes as aggro changes.
local MAX_ROWS = 40
local DEBUG_SAMPLE_INTERVAL = 1
local MAX_DEBUG_LINES = 9000
local MAX_DEBUG_CLICK_LINES = 500
local tracked = {}
local rows = {}
local rowOrder = {}
local observedCasters = {}
local elapsedSinceScan = 0
local lastDebugSample = 0
local scrollOffset = 0
local targetChangeCount = 0
local frame
local viewportFrame
local rowContainer
local initialized = false

local function IsSecret(value)
	if type(issecretvalue) == 'function' then
		local ok, result = pcall(issecretvalue, value)
		return not ok or result == true
	end
	return false
end

local function Read(fn, ...)
	if type(fn) ~= 'function' then return nil, 'missing' end
	local ok, value = pcall(fn, ...)
	if not ok then return nil, 'error' end
	if IsSecret(value) then return nil, 'secret' end
	if value == nil then return nil, 'nil' end
	return value, 'readable'
end

local function CallDisplay(fn, ...)
	if type(fn) ~= 'function' then return nil end
	local function Pack(...)
		return { n = select('#', ...), ... }
	end
	local result = Pack(pcall(fn, ...))
	if not result[1] then return nil end
	local values = { n = result.n - 1 }
	for i = 1, values.n do values[i] = result[i + 1] end
	return values
end

local function BooleanStatus(value, state)
	if state ~= 'readable' then return state end
	if value == true then return 'yes' end
	if value == false then return 'no' end
	return 'readable'
end

local function DisplayStatus(fn, values)
	if type(fn) ~= 'function' then return 'missing' end
	if not values then return 'error' end
	if values.n == 0 then return 'inactive' end
	if IsSecret(values[1]) then return 'secret' end
	if values[1] == nil then return 'inactive' end
	return 'readable'
end

local function HasActiveCast(values)
	-- Both Forever cast APIs return at least the first five fields while a cast is active.
	-- Use the packed return count rather than branching on a possibly secret spell name.
	return type(values) == 'table' and values.n >= 5
end

local function ReadDistance(unit)
	local values = CallDisplay(UnitDistanceSquared, unit)
	if not values then return nil, type(UnitDistanceSquared) == 'function' and 'error' or 'missing' end
	local distance, checked = values[1], values[2]
	if IsSecret(distance) or IsSecret(checked) then return nil, 'secret' end
	if checked ~= true then return nil, 'unchecked' end
	if type(distance) ~= 'number' then return nil, 'unavailable' end
	return distance, 'readable'
end

local function Database()
	if type(ProkinMinimapDB) ~= 'table' then ProkinMinimapDB = {} end
	local db = ProkinMinimapDB.extendedTarget
	if type(db) ~= 'table' then db = {}; ProkinMinimapDB.extendedTarget = db end
	-- v1.0.79 and earlier saved debugEnabled = true for everyone, so it never meant the player opted in.
	db.debugEnabled = nil
	for key, value in pairs(DEFAULTS) do if db[key] == nil then db[key] = value end end
	db.width = math.max(180, math.min(600, tonumber(db.width) or DEFAULTS.width))
	db.height = math.max(120, math.min(700, tonumber(db.height) or DEFAULTS.height))
	db.rowScale = math.max(0.75, math.min(1.5, tonumber(db.rowScale) or DEFAULTS.rowScale))
	if db.orientation ~= 'HORIZONTAL' then db.orientation = 'VERTICAL' end
	return db
end

local function DebugData()
	if type(ProkinMinimapExtendedTargetDebug) ~= 'table' then ProkinMinimapExtendedTargetDebug = {} end
	local data = ProkinMinimapExtendedTargetDebug
	if type(data.samples) ~= 'table' then data.samples = {} end
	if type(data.clickLog) ~= 'table' then data.clickLog = {} end
	if data.clickSchema ~= 3 then
		if #data.clickLog > 0 then
			data.previousClickLog = data.clickLog
			data.previousClickColumns = data.clickColumns or 'legacy click log schema'
		end
		data.clickLog = {}
		data.clickLineCount = 0
		data.clickSchema = 3
		data.clickColumns = 'timestamp,event,token,button,combat,unit_exists,target_matches,target_changed_since_press,target_change_count,unit_attribute,type1,harm_button,type_harm,unit_harm,use_on_key_down,click_sequence'
	end
	if type(data.lineCount) ~= 'number' then data.lineCount = 0 end
	if type(data.clickLineCount) ~= 'number' then data.clickLineCount = #data.clickLog end
	return data
end

local function GroupUnits()
	local candidates = { 'player', 'pet' }
	if IsInRaid() then
		for i = 1, (GetNumGroupMembers() or 0) do candidates[#candidates + 1] = 'raid' .. i; candidates[#candidates + 1] = 'raidpet' .. i end
	elseif IsInGroup() then
		for i = 1, 4 do candidates[#candidates + 1] = 'party' .. i; candidates[#candidates + 1] = 'partypet' .. i end
	end
	local units, unknownState = {}, nil
	for _, unit in ipairs(candidates) do
		local exists, state = Read(UnitExists, unit)
		if exists then
			units[#units + 1] = unit
		elseif exists == nil and not unknownState then
			unknownState = state
		end
	end
	return units, unknownState
end

local function IsAggro(unit, diagnostic, groupUnits, groupUnitsState)
	local victim = unit .. 'target'
	local victimExists, victimState = Read(UnitExists, victim)
	if diagnostic then diagnostic.victimExists = BooleanStatus(victimExists, victimState) end
	if victimExists == nil then
		if diagnostic then diagnostic.groupMatch = victimState end
		return nil, victimState
	end
	if not victimExists then
		if diagnostic then diagnostic.groupMatch = 'no_target' end
		return false, 'readable'
	end
	if type(UnitIsPlayerControlledOrGroupMember) == 'function' then
		-- Forever exposes a direct group-membership predicate for a unit token. Unlike
		-- UnitIsUnit, its return is not marked secret for unit-comparison restrictions.
		local member, memberState = Read(UnitIsPlayerControlledOrGroupMember, victim)
		if member ~= nil then
			if diagnostic then diagnostic.groupMatch = member and 'match' or 'no_match' end
			return member, 'readable'
		end
		if memberState ~= 'error' then
			if diagnostic then diagnostic.groupMatch = memberState end
			return nil, memberState
		end
		groupUnits, groupUnitsState = GroupUnits()
	end
	local unknown = groupUnitsState ~= nil
	local unknownState = groupUnitsState or 'unknown'
	for _, member in ipairs(groupUnits) do
		local comparison, comparisonState = Read(UnitIsUnit, victim, member)
		if comparison == nil then
			unknown = true
			unknownState = comparisonState
		elseif comparison then
			if diagnostic then diagnostic.groupMatch = 'match' end
			return true, 'readable'
		end
	end
	if unknown then
		if diagnostic then diagnostic.groupMatch = unknownState end
		return nil, unknownState
	end
	if diagnostic then diagnostic.groupMatch = 'no_match' end
	return false, 'readable'
end

local function AppendDebugSample(records)
	local db = Database()
	if db.debugOptIn ~= true then return end
	local now = GetTime()
	if now - lastDebugSample < DEBUG_SAMPLE_INTERVAL then return end
	lastDebugSample = now

	local data = DebugData()
	data.schema = 2
	data.description = 'API states and click diagnostics use synthetic nameplate tokens only; no unit names, GUIDs, health values, spell names, or victim identities.'
	data.aggroMethod = type(UnitIsPlayerControlledOrGroupMember) == 'function'
		and 'UnitIsPlayerControlledOrGroupMember(nameplateNtarget); UnitIsUnit fallback only when unavailable or errored'
		or 'UnitIsUnit comparisons against player/group/raid units'
	data.columns = 'timestamp,interface,context,token,exists,attackable,alive,victim_exists,group_match,aggro,included,role,order,health,health_max,cast,interruptibility,distance'

	local timestamp = string.format('uptime=%.1f', now)
	if type(date) == 'function' then
		local ok, value = pcall(date, '!%Y-%m-%dT%H:%M:%SZ')
		if ok and type(value) == 'string' then timestamp = value end
	end
	local context = IsInRaid() and 'raid' or (IsInGroup() and 'party' or 'solo')
	local sampleLines = {}
	local function append(record)
		sampleLines[#sampleLines + 1] = table.concat({ timestamp, INTERFACE_VERSION, context, record.token,
			record.exists, record.attackable, record.alive, record.victimExists, record.groupMatch,
			record.aggro, record.included, record.role, record.order, record.health, record.healthMax, record.cast,
			record.interruptibility, record.distance }, ',')
	end

	if #records == 0 then
		append({ token = 'no_nameplates', exists = 'not_checked', attackable = 'not_checked', alive = 'not_checked',
			victimExists = 'not_checked', groupMatch = 'not_checked', aggro = 'not_checked', included = 'no',
			role = 'not_checked', order = 'not_checked',
			health = 'not_checked', healthMax = 'not_checked', cast = 'not_checked',
			interruptibility = 'not_checked', distance = 'not_checked' })
	else
		for _, record in ipairs(records) do append(record) end
	end

	data.samples[#data.samples + 1] = { lineCount = #sampleLines, text = table.concat(sampleLines, '\n') }
	data.lineCount = data.lineCount + #sampleLines
	while data.lineCount > MAX_DEBUG_LINES and #data.samples > 0 do
		local removed = table.remove(data.samples, 1)
		data.lineCount = math.max(0, data.lineCount - (removed.lineCount or 0))
	end
	data.updatedAt = timestamp
	data.interfaceVersion = INTERFACE_VERSION
end

local function AppendClickDebug(row, button)
	local db = Database()
	if db.enabled == false or db.debugOptIn ~= true then return end
	local unit = row.secureUnitToken
	local exists, existsState = Read(UnitExists, unit)
	local targetMatch, targetState = Read(UnitIsUnit, unit, 'target')
	local combat, combatState = Read(InCombatLockdown)
	local function AttributeStatus(name, expected)
		local value, state = Read(row.GetAttribute, row, name)
		if state ~= 'readable' then return state end
		return value == expected and 'ok' or 'mismatch'
	end
	local timestamp = string.format('uptime=%.1f', GetTime())
	if type(date) == 'function' then
		local ok, value = pcall(date, '!%Y-%m-%dT%H:%M:%SZ')
		if ok and type(value) == 'string' then timestamp = value end
	end
	local safeButton = button == 'LeftButton' and 'left' or (button == 'RightButton' and 'right' or 'other')
	local event = button == 'setup' and 'setup' or 'post_click'
	local targetChanged = 'not_checked'
	if event == 'post_click' and type(row.targetChangeCountAtPress) == 'number' then
		targetChanged = targetChangeCount > row.targetChangeCountAtPress and 'yes' or 'no'
	end
	local line = table.concat({ timestamp, event, unit or 'unknown', safeButton, BooleanStatus(combat, combatState),
		BooleanStatus(exists, existsState), button == 'setup' and 'not_checked' or BooleanStatus(targetMatch, targetState),
		targetChanged, tostring(targetChangeCount),
		AttributeStatus('unit', unit), AttributeStatus('*type1', nil), AttributeStatus('*harmbutton1', 'harm'),
		AttributeStatus('type-harm', 'target'), AttributeStatus('unit-harm', unit), AttributeStatus('useOnKeyDown', false),
		tostring(row.clickSequence or 0) }, ',')
	local data = DebugData()
	data.clickButtonTemplate = 'SecureActionButtonTemplate'
	data.clickNote = 'target_changed_since_press records whether PLAYER_TARGET_CHANGED fired between the row mouse-down and PostClick. target_matches may be secret or unreadable; target_change_count is session-local. SecureActionButtonTemplate executes on LeftButtonUp regardless of ActionButtonUseKeyDown.'
	data.clickLog[#data.clickLog + 1] = line
	while #data.clickLog > MAX_DEBUG_CLICK_LINES do table.remove(data.clickLog, 1) end
	data.clickLineCount = #data.clickLog
	data.clickUpdatedAt = timestamp
end

local function AppendDelayedTargetChangeDebug(row, targetCountAtPress, clickSequence)
	local db = Database()
	if db.enabled == false or db.debugOptIn ~= true then return end
	local unit = row.secureUnitToken
	local targetMatch, targetState = Read(UnitIsUnit, unit, 'target')
	local combat, combatState = Read(InCombatLockdown)
	local changed = targetChangeCount > targetCountAtPress and 'yes' or 'no'
	local timestamp = string.format('uptime=%.1f', GetTime())
	if type(date) == 'function' then
		local ok, value = pcall(date, '!%Y-%m-%dT%H:%M:%SZ')
		if ok and type(value) == 'string' then timestamp = value end
	end
	local data = DebugData()
	data.clickLog[#data.clickLog + 1] = table.concat({ timestamp, 'target_check', unit or 'unknown', 'left',
		BooleanStatus(combat, combatState), 'not_checked', BooleanStatus(targetMatch, targetState), changed,
		tostring(targetChangeCount), 'not_checked', 'not_checked', 'not_checked', 'not_checked',
		'not_checked', 'not_checked', tostring(clickSequence) }, ',')
	while #data.clickLog > MAX_DEBUG_CLICK_LINES do table.remove(data.clickLog, 1) end
	data.clickLineCount = #data.clickLog
	data.clickUpdatedAt = timestamp
end

local function CreateRow(index)
	local unit = 'nameplate' .. index
	-- SecureUnitButtonTemplate routes clicks through C_ClickBindings on Forever
	-- and can discard "target" actions when no interaction binding is mapped.
	-- SecureActionButtonTemplate runs Blizzard's protected target action directly
	-- from the hardware click, including during combat.
	local row = CreateFrame('Button', nil, rowContainer, 'SecureActionButtonTemplate')
	row.secureUnitToken = unit
	row:SetAttribute('unit', unit)
	-- Only hostile clicks should target. Avoid a type1 fallback that could target
	-- a friendly or neutral nameplate when the harmful-unit mapping does not apply.
	row:SetAttribute('*harmbutton1', 'harm')
	row:SetAttribute('type-harm', 'target')
	row:SetAttribute('unit-harm', unit)
	-- SecureActionButton_OnClick otherwise inherits ActionButtonUseKeyDown; if enabled,
	-- an up-only registered click never executes its target action on modern clients.
	row:SetAttribute('useOnKeyDown', false)
	row:RegisterForClicks('LeftButtonUp')
	if RegisterUnitWatch then RegisterUnitWatch(row) end
	row:SetFrameStrata('DIALOG')
	row:SetFrameLevel(rowContainer:GetFrameLevel() + index)
	row:SetHeight(ROW_HEIGHT)
	row.visual = CreateFrame('Frame', nil, row, 'BackdropTemplate')
	row.visual:SetAllPoints(row)
	row.visual:SetBackdrop({ bgFile = 'Interface/Tooltips/UI-Tooltip-Background', edgeFile = 'Interface/Tooltips/UI-Tooltip-Border', tile = true, tileSize = 16, edgeSize = 10, insets = { left = 2, right = 2, top = 2, bottom = 2 } })
	row.visual:SetBackdropColor(0.05, 0.05, 0.05, 0.92)
	row.name = row.visual:CreateFontString(nil, 'OVERLAY', 'GameFontNormalSmall')
	row.name:SetPoint('TOPLEFT', 7, -4); row.name:SetJustifyH('LEFT')
	row.health = CreateFrame('StatusBar', nil, row.visual)
	row.health:SetPoint('TOPLEFT', 7, -20); row.health:SetPoint('TOPRIGHT', -7, -20); row.health:SetHeight(7)
	row.health:SetStatusBarTexture('Interface/TargetingFrame/UI-StatusBar')
	row.health:SetStatusBarColor(0.15, 0.78, 0.18)
	row.health:SetMinMaxValues(0, 100)
	row.cast = CreateFrame('StatusBar', nil, row.visual)
	row.cast:SetPoint('TOPLEFT', row.health, 'BOTTOMLEFT', 0, -3); row.cast:SetPoint('TOPRIGHT', row.health, 'BOTTOMRIGHT', 0, -3); row.cast:SetHeight(6)
	row.cast:SetStatusBarTexture('Interface/TargetingFrame/UI-StatusBar'); row.cast:SetMinMaxValues(0, 100)
	row.cast:SetAlpha(0)
	row.cast.name = row.visual:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall')
	row.cast.name:SetPoint('LEFT', row.cast, 'LEFT', 2, 0); row.cast.name:SetPoint('RIGHT', row.cast, 'RIGHT', -2, 0); row.cast.name:SetJustifyH('LEFT')
	row.cast.name:SetAlpha(0)
	row.aggro = row.visual:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall')
	row.aggro:SetPoint('TOPRIGHT', row.visual, 'TOPRIGHT', -7, -4)
	row.aggro:SetJustifyH('RIGHT')
	row.aggro:SetText('?')
	row.aggro:SetTextColor(0.8, 0.8, 0.8)
	row.name:SetPoint('TOPRIGHT', row.visual, 'TOPRIGHT', -48, -4)
	row:SetScript('OnEnter', function(self) if self.unit then GameTooltip:SetOwner(self, 'ANCHOR_RIGHT'); GameTooltip:SetUnit(self.unit); GameTooltip:Show() end end)
	row:SetScript('OnLeave', GameTooltip_Hide)
	row:SetScript('OnMouseDown', function(self, button)
		if button == 'LeftButton' then
			self.targetChangeCountAtPress = targetChangeCount
			self.clickSequence = (self.clickSequence or 0) + 1
		end
	end)
	row:SetScript('PostClick', function(self, button)
		AppendClickDebug(self, button)
		if button == 'LeftButton' and type(self.targetChangeCountAtPress) == 'number' then
			local targetCountAtPress = self.targetChangeCountAtPress
			local clickSequence = self.clickSequence
			C_Timer.After(0.1, function()
				AppendDelayedTargetChangeDebug(self, targetCountAtPress, clickSequence)
			end)
		end
	end)
	row.unit = unit
	AppendClickDebug(row, 'setup')
	rows[index] = row
	return row
end

local function PlaceRows()
	local db = Database()
	if not initialized or (InCombatLockdown and InCombatLockdown()) then return end
	local savedOffset = rowContainer:GetAttribute('scrollOffset')
	if type(savedOffset) == 'number' then scrollOffset = savedOffset end
	local scale = db.rowScale
	local viewportWidth = math.max(1, viewportFrame:GetWidth())
	for position, index in ipairs(rowOrder) do
		local row = rows[index]
		row:ClearAllPoints()
		row:SetScale(scale)
		if db.orientation == 'HORIZONTAL' then
			row:SetPoint('LEFT', rowContainer, 'LEFT', (position - 1) * (CARD_WIDTH + 4) * scale, 0)
			row:SetWidth(CARD_WIDTH)
		else
			row:SetPoint('TOPLEFT', rowContainer, 'TOPLEFT', 0, -(position - 1) * ROW_HEIGHT * scale)
			row:SetWidth(viewportWidth / scale)
		end
	end
	local maxOffset
	local step
	local horizontal = db.orientation == 'HORIZONTAL'
	if horizontal then
		local contentWidth = MAX_ROWS * (CARD_WIDTH + 4) * scale
		rowContainer:SetSize(contentWidth, (ROW_HEIGHT + 4) * scale)
		maxOffset = math.max(0, contentWidth - viewportFrame:GetWidth())
		step = (CARD_WIDTH + 4) * scale
	else
		local contentHeight = MAX_ROWS * ROW_HEIGHT * scale
		rowContainer:SetSize(viewportWidth, contentHeight)
		maxOffset = math.max(0, contentHeight - viewportFrame:GetHeight())
		step = ROW_HEIGHT * scale
	end
	scrollOffset = math.max(0, math.min(maxOffset, scrollOffset))
	rowContainer:SetAttribute('scrollOffset', scrollOffset)
	rowContainer:SetAttribute('maxScrollOffset', maxOffset)
	rowContainer:SetAttribute('scrollStep', step)
	rowContainer:SetAttribute('scrollHorizontal', horizontal)
	rowContainer:ClearAllPoints()
	if horizontal then
		rowContainer:SetPoint('TOPLEFT', viewportFrame, 'TOPLEFT', -scrollOffset, 0)
	else
		rowContainer:SetPoint('TOPLEFT', viewportFrame, 'TOPLEFT', 0, -scrollOffset)
	end
end

local function Classify(unit, cast, channel)
	local id = Read(UnitCreatureID, unit)
	local role = id and ExtendedTarget.MOB_ROLES[id]
	if not role and id and _G.ProkinMinimapMarker and _G.ProkinMinimapMarker.DANGEROUS_MOBS then
		role = _G.ProkinMinimapMarker.DANGEROUS_MOBS[id]
	end
	if role == 'CASTER' or role == 'caster' or role == 'healer' or role == 'summoner' then return 1, 'caster' end
	if role == 'RANGED' or role == 'ranged' then return 2, 'ranged' end
	if observedCasters[unit] then return 1, 'caster' end
	if HasActiveCast(cast) or HasActiveCast(channel) then
		observedCasters[unit] = true
		return 1, 'caster'
	end
	return 3, 'other'
end

local function BuildRowOrder(active)
	local entries = {}
	for index = 1, MAX_ROWS do
		local entry = active['nameplate' .. index]
		entries[#entries + 1] = { index = index, role = entry and entry.role or 3, distance = entry and entry.distance }
	end
	table.sort(entries, function(a, b)
		if a.role ~= b.role then return a.role < b.role end
		-- The final (other) category is nearest-first. Missing ranges follow known ranges,
		-- and ties retain the fixed nameplate-token order for deterministic placement.
		if a.role == 3 then
			if a.distance ~= nil and b.distance ~= nil and a.distance ~= b.distance then return a.distance < b.distance end
			if (a.distance ~= nil) ~= (b.distance ~= nil) then return a.distance ~= nil end
		end
		return a.index < b.index
	end)
	local order = {}
	for position, entry in ipairs(entries) do order[position] = entry.index end
	return order
end

local function SameOrder(a, b)
	if #a ~= #b then return false end
	for i = 1, #a do if a[i] ~= b[i] then return false end end
	return true
end

local function UpdateFrameVisibility()
	if not frame or (InCombatLockdown and InCombatLockdown()) then return end
	local shouldShow = Database().enabled == true
	if frame:IsShown() ~= shouldShow then frame:SetShown(shouldShow) end
end

local function Refresh()
	if not frame or not IS_FOREVER or not initialized then return end
	local db = Database()
	-- Secure target rows protect their parent window during combat. Defer any
	-- parent Show/Hide transition until PLAYER_REGEN_ENABLED calls Refresh again.
	UpdateFrameVisibility()
	local inCombat = InCombatLockdown and InCombatLockdown()
	if not db.enabled then
		if inCombat then frame.status:SetText('Disabled; secure rows hide after combat') end
		return
	end
	local plates, platesState = Read(C_NamePlate and C_NamePlate.GetNamePlates)
	if type(plates) ~= 'table' then
		tracked = {}
		for _, row in ipairs(rows) do
			-- Do not hide secure buttons here. Their unit watches own visibility;
			-- keeping a visible placeholder prevents a stale clickable row appearing blank.
			row.unit = nil
			row.name:SetText('Target data unavailable')
			row.aggro:SetText('UNKNOWN')
			row.health:SetValue(0)
			row.cast:SetAlpha(0)
			row.cast.name:SetAlpha(0)
			row:SetAlpha(1)
		end
		frame.status:SetText(inCombat and 'Nameplate data unavailable; preserving secure rows' or 'Enemy nameplates are unavailable')
		AppendDebugSample({ { token = 'nameplates_api', exists = platesState, attackable = 'not_checked', alive = 'not_checked',
			victimExists = 'not_checked', groupMatch = 'not_checked', aggro = 'not_checked', included = 'no',
			health = 'not_checked', healthMax = 'not_checked', cast = 'not_checked',
			interruptibility = 'not_checked', distance = 'not_checked', role = 'not_checked', order = 'not_checked' } })
		if not inCombat then
			rowOrder = {}
			for index = 1, MAX_ROWS do rowOrder[index] = index end
		end
		PlaceRows()
		return
	end
	local active = {}
	local diagnostics = {}
	local aggroRestricted = false
	local groupUnits, groupUnitsState = {}, nil
	if type(UnitIsPlayerControlledOrGroupMember) ~= 'function' then
		groupUnits, groupUnitsState = GroupUnits()
	end
	for _, plate in ipairs(plates) do
		local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit) or (plate.unitFrame and plate.unitFrame.unit)
		if type(unit) == 'string' then
			local diagnostic = {
				token = unit:match('^nameplate%d+$') and unit or 'other',
				exists = 'not_checked', attackable = 'not_checked', alive = 'not_checked',
				victimExists = 'not_checked', groupMatch = 'not_checked', aggro = 'not_checked', included = 'no',
				role = 'not_checked', order = 'not_included',
				health = 'not_checked', healthMax = 'not_checked', cast = 'not_checked',
				interruptibility = 'not_checked', distance = 'not_checked',
			}
			diagnostics[#diagnostics + 1] = diagnostic
			local exists, existsState = Read(UnitExists, unit)
			diagnostic.exists = BooleanStatus(exists, existsState)
			if exists == nil then aggroRestricted = true end
			if exists == false then
				diagnostic.attackable = 'not_applicable'
				diagnostic.alive = 'not_applicable'
				diagnostic.aggro = 'not_applicable'
			else
				local cast = CallDisplay(UnitCastingInfo, unit)
				local channel = CallDisplay(UnitChannelInfo, unit)
				local attackable, attackableState = Read(UnitCanAttack, 'player', unit)
				diagnostic.attackable = BooleanStatus(attackable, attackableState)
				if attackable == nil then aggroRestricted = true end
				local dead, deadState = Read(UnitIsDeadOrGhost, unit)
				diagnostic.alive = dead == false and 'yes' or (dead == true and 'no' or deadState)
				if dead == nil then aggroRestricted = true end
				local aggro, aggroState
				if attackable and dead == false then
					aggro, aggroState = IsAggro(unit, diagnostic, groupUnits, groupUnitsState)
					diagnostic.aggro = BooleanStatus(aggro, aggroState)
					if aggro == nil then aggroRestricted = true end
				else
					diagnostic.groupMatch = 'not_applicable'
					diagnostic.aggro = 'not_applicable'
				end
				local distance, distanceState = ReadDistance(unit)
				local role, roleLabel = Classify(unit, cast, channel)
				diagnostic.distance = distanceState
				diagnostic.included = 'yes'
				diagnostic.role = roleLabel
				active[unit] = { unit = unit, role = role, distance = distance, cast = cast, channel = channel,
					attackable = attackable, dead = dead, aggro = aggro, aggroState = aggroState,
					diagnostic = diagnostic }
			end
		else
			-- Keep malformed nameplate entries out of the roster; a nil key would abort
			-- the entire refresh and leave every row stale.
			aggroRestricted = true
			diagnostics[#diagnostics + 1] = {
				token = 'missing_unit_token', exists = 'unknown', attackable = 'unknown', alive = 'unknown',
				victimExists = 'unknown', groupMatch = 'unknown', aggro = 'unknown', included = 'unknown',
				role = 'unknown', order = 'unknown', health = 'unknown', healthMax = 'unknown',
				cast = 'unknown', interruptibility = 'unknown', distance = 'unknown',
			}
		end
	end
	tracked = active
	local orderChanged = false
	if not inCombat then
		local nextOrder = BuildRowOrder(active)
		if not SameOrder(rowOrder, nextOrder) then rowOrder = nextOrder; orderChanged = true end
	end
	local rowPosition = {}
	for position, index in ipairs(rowOrder) do rowPosition[index] = position end
	for i = 1, MAX_ROWS do
		local row = rows[i] or CreateRow(i)
		local unit = 'nameplate' .. i
		local entry = tracked[unit]
		local diagnostic = entry and entry.diagnostic
		if diagnostic then diagnostic.order = tostring(rowPosition[i] or i) end
		if entry then
			row.unit = unit
			local name
			if not entry.unavailable then name = CallDisplay(UnitName, entry.unit) end
			local nameDisplayed = name and name.n > 0 and pcall(row.name.SetText, row.name, name[1])
			if not nameDisplayed then row.name:SetText('Target data restricted') end
			local aggroText, aggroRed, aggroGreen, aggroBlue = '?', 0.8, 0.8, 0.8
			if entry.unavailable then
				aggroText = 'UNKNOWN'
			elseif entry.attackable == false then
				aggroText, aggroRed, aggroGreen, aggroBlue = 'FRIEND', 0.65, 0.75, 0.9
			elseif entry.dead == true then
				aggroText, aggroRed, aggroGreen, aggroBlue = 'DEAD', 0.65, 0.65, 0.65
			elseif entry.aggro == true then
				aggroText, aggroRed, aggroGreen, aggroBlue = 'AGGRO', 1, 0.35, 0.2
			elseif entry.aggro == false then
				aggroText, aggroRed, aggroGreen, aggroBlue = 'OTHER', 0.7, 0.7, 0.7
			else
				aggroText = 'UNKNOWN'
			end
			row.aggro:SetText(aggroText)
			row.aggro:SetTextColor(aggroRed, aggroGreen, aggroBlue)
			local maxHealth, health
			if not entry.unavailable then
				maxHealth = CallDisplay(UnitHealthMax, entry.unit)
				health = CallDisplay(UnitHealth, entry.unit)
			end
			local diagnostic = entry.diagnostic
			diagnostic.health = DisplayStatus(UnitHealth, health)
			diagnostic.healthMax = DisplayStatus(UnitHealthMax, maxHealth)
			local healthDisplayed = false
			if maxHealth and maxHealth.n > 0 and health and health.n > 0 then
				local rangeOk = pcall(row.health.SetMinMaxValues, row.health, 0, maxHealth[1])
				local valueOk = pcall(row.health.SetValue, row.health, health[1])
				healthDisplayed = rangeOk and valueOk
			end
			if not healthDisplayed then
				row.health:SetMinMaxValues(0, 100)
				row.health:SetValue(0)
			end
			local cast, channel = entry.cast, entry.channel
			local castStatus = DisplayStatus(UnitCastingInfo, cast)
			local channelStatus = DisplayStatus(UnitChannelInfo, channel)
			diagnostic.cast = castStatus == 'inactive' and channelStatus or castStatus
			local castName, uninterruptible, startTimeMs, endTimeMs, isChannel
			local castActive = HasActiveCast(cast)
			local channelActive = HasActiveCast(channel)
			if castActive then
				castName, uninterruptible, startTimeMs, endTimeMs = cast[1], cast[8], cast[4], cast[5]
				if IsSecret(cast[8]) then diagnostic.interruptibility = 'secret'
				elseif cast[8] == nil then diagnostic.interruptibility = 'unknown'
				else diagnostic.interruptibility = 'readable' end
			elseif channelActive then
				castName, uninterruptible, startTimeMs, endTimeMs, isChannel = channel[1], channel[7], channel[4], channel[5], true
				if IsSecret(channel[7]) then diagnostic.interruptibility = 'secret'
				elseif channel[7] == nil then diagnostic.interruptibility = 'unknown'
				else diagnostic.interruptibility = 'readable' end
			else
				diagnostic.interruptibility = diagnostic.cast == 'secret' and 'secret' or 'inactive'
			end
			if castActive or channelActive then
				local nameOk = pcall(row.cast.name.SetText, row.cast.name, castName)
				local rangeOk = pcall(row.cast.SetMinMaxValues, row.cast, startTimeMs, endTimeMs)
				local valueOk = pcall(row.cast.SetValue, row.cast, GetTime() * 1000)
				pcall(row.cast.SetReverseFill, row.cast, isChannel == true)
				if nameOk and rangeOk and valueOk then
					local colorSet
					if C_CurveUtil and C_CurveUtil.EvaluateColorFromBoolean then
						local ok, color = pcall(C_CurveUtil.EvaluateColorFromBoolean, uninterruptible, CreateColor(0.55, 0.55, 0.55), CreateColor(0.85, 0.55, 0.1))
						if ok then
							-- The curve can return a secret color. Forward its components directly to
							-- the secret-aware StatusBar API; do not inspect or compare them in Lua.
							colorSet = pcall(function() row.cast:SetStatusBarColor(color:GetRGBA()) end)
						end
					end
					if not colorSet then
						if not IsSecret(uninterruptible) and uninterruptible == true then
							row.cast:SetStatusBarColor(0.55, 0.55, 0.55)
						else
							row.cast:SetStatusBarColor(0.85, 0.55, 0.1)
						end
					end
					row.cast:SetAlpha(1); row.cast.name:SetAlpha(1)
				else
					row.cast:SetMinMaxValues(0, 100); row.cast:SetValue(0); row.cast:SetAlpha(0)
					row.cast.name:SetText('Cast data restricted'); row.cast.name:SetAlpha(1)
				end
			else row.cast:SetAlpha(0); row.cast.name:SetAlpha(0) end
			row:SetAlpha(1)
		else
			row.unit = nil
			row.name:SetText('Target data unavailable')
			row.aggro:SetText('UNKNOWN')
			row.aggro:SetTextColor(0.8, 0.8, 0.8)
			row.health:SetValue(0)
			row.cast:SetAlpha(0); row.cast.name:SetAlpha(0)
			row:SetAlpha(1)
		end
	end
	if aggroRestricted then
		frame.status:SetText('Aggro data restricted; target list may be incomplete')
	else
		local hasAggro = false
		for _, entry in pairs(active) do if entry.aggro == true then hasAggro = true; break end end
		frame.status:SetText(hasAggro and '' or (next(active) and 'No visible nameplate is verified on your group' or 'No enemy nameplates'))
	end
	AppendDebugSample(diagnostics)
	if orderChanged then PlaceRows() end
end

function ExtendedTarget.Toggle()
	if not IS_FOREVER then print('|cffff5555Prokin Extended Target is available only on WoW: Forever.|r'); return end
	local db = Database(); db.enabled = not db.enabled; Refresh()
end

function ExtendedTarget.IsAvailable()
	return IS_FOREVER
end

function ExtendedTarget.CanAdjustLayout()
	return IS_FOREVER and not (InCombatLockdown and InCombatLockdown())
end

function ExtendedTarget.SetEnabled(enabled)
	if not IS_FOREVER then return false end
	local db = Database(); db.enabled = enabled == true; Refresh()
	return true
end

function ExtendedTarget.SetOrientation(value)
	if not IS_FOREVER then return false end
	if InCombatLockdown and InCombatLockdown() then return false end
	local db = Database(); db.orientation = value == 'HORIZONTAL' and value or 'VERTICAL'; scrollOffset = 0
	if rowContainer then rowContainer:SetAttribute('scrollOffset', 0) end
	PlaceRows()
	Refresh()
	return true
end

function ExtendedTarget.SetRowScale(value)
	if not IS_FOREVER or (InCombatLockdown and InCombatLockdown()) then return false end
	local scale = tonumber(value)
	if not scale then return false end
	local db = Database(); db.rowScale = math.max(0.75, math.min(1.5, scale))
	scrollOffset = 0
	if rowContainer then rowContainer:SetAttribute('scrollOffset', 0) end
	PlaceRows()
	return true
end

function ExtendedTarget.SetLocked(locked)
	if not IS_FOREVER then return false end
	if InCombatLockdown and InCombatLockdown() then return false end
	local db = Database(); db.locked = locked == true
	if frame then frame:EnableMouse(not db.locked); frame.resize:SetShown(not db.locked) end
	return true
end

function ExtendedTarget.SetDebugEnabled(enabled)
	local db = Database()
	db.debugOptIn = enabled == true
	if db.debugOptIn then lastDebugSample = 0 end
	return db.debugOptIn
end

function ExtendedTarget.GetDebugStatus()
	local db = Database()
	local data = DebugData()
	return db.debugOptIn == true, data.lineCount + (data.clickLineCount or 0), data.clickUpdatedAt or data.updatedAt
end

function ExtendedTarget.ClearDebugLog()
	local data = DebugData()
	data.samples = {}
	data.clickLog = {}
	data.lineCount = 0
	data.clickLineCount = 0
	data.previousClickLog = nil
	data.previousClickColumns = nil
	data.updatedAt = nil
	data.clickUpdatedAt = nil
	lastDebugSample = 0
	return true
end

function ExtendedTarget.Reset()
	if not IS_FOREVER or not frame then return false end
	if InCombatLockdown and InCombatLockdown() then return false end
	local db = Database()
	for key, value in pairs(DEFAULTS) do db[key] = value end
	scrollOffset = 0
	if rowContainer then rowContainer:SetAttribute('scrollOffset', 0) end
	frame:ClearAllPoints(); frame:SetPoint(db.point, UIParent, db.point, db.x, db.y); frame:SetSize(db.width, db.height); PlaceRows(); Refresh()
	return true
end

if IS_FOREVER then
	frame = CreateFrame('Frame', 'ProkinMinimapExtendedTargetFrame', UIParent, 'BackdropTemplate')
	frame:Hide()
	frame:SetClampedToScreen(true); frame:SetMovable(true); frame:SetResizable(true); frame:SetResizeBounds(180, 120, 600, 700)
	frame:SetBackdrop({ bgFile = 'Interface/Tooltips/UI-Tooltip-Background', edgeFile = 'Interface/Tooltips/UI-Tooltip-Border', tile = true, tileSize = 16, edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 } }); frame:SetBackdropColor(0.02, 0.02, 0.02, 0.88)
	frame.header = frame:CreateFontString(nil, 'OVERLAY', 'GameFontNormal'); frame.header:SetPoint('TOPLEFT', 8, -7); frame.header:SetText('Extended Targets')
	frame.status = frame:CreateFontString(nil, 'OVERLAY', 'GameFontDisableSmall'); frame.status:SetPoint('TOPLEFT', frame, 'TOPLEFT', 8, -20); frame.status:SetPoint('TOPRIGHT', frame, 'TOPRIGHT', -8, -20); frame.status:SetJustifyH('LEFT'); frame.status:SetText('Waiting for nameplates')
	viewportFrame = CreateFrame('Frame', 'ProkinMinimapExtendedTargetScrollFrame', frame)
	viewportFrame:SetPoint('TOPLEFT', frame, 'TOPLEFT', 10, -38); viewportFrame:SetPoint('BOTTOMRIGHT', frame, 'BOTTOMRIGHT', -24, 8)
	viewportFrame:SetClipsChildren(true)
	viewportFrame:SetScript('OnSizeChanged', function(self)
		if not (InCombatLockdown and InCombatLockdown()) then
			PlaceRows()
		end
	end)
	rowContainer = CreateFrame('Frame', nil, viewportFrame, 'SecureHandlerMouseWheelTemplate')
	rowContainer:EnableMouseWheel(true)
	rowContainer:SetAttribute('_onmousewheel', [[
		local offset = self:GetAttribute('scrollOffset') or 0
		local maximum = self:GetAttribute('maxScrollOffset') or 0
		local step = self:GetAttribute('scrollStep') or 42
		offset = offset - (delta * step)
		if offset < 0 then offset = 0 elseif offset > maximum then offset = maximum end
		self:SetAttribute('scrollOffset', offset)
		self:ClearAllPoints()
		if self:GetAttribute('scrollHorizontal') then
			self:SetPoint('TOPLEFT', '$parent', 'TOPLEFT', -offset, 0)
		else
			self:SetPoint('TOPLEFT', '$parent', 'TOPLEFT', 0, -offset)
		end
	]])
	frame:EnableMouse(true)
	frame:SetScript('OnMouseDown', function(self, button) local db = Database(); if button == 'LeftButton' and not db.locked and not (InCombatLockdown and InCombatLockdown()) then self:StartMoving() end end)
	frame:SetScript('OnMouseUp', function(self)
		if InCombatLockdown and InCombatLockdown() then return end
		self:StopMovingOrSizing()
		local db = Database()
		local _, _, _, x, y = self:GetPoint()
		db.x, db.y = x or 0, y or 0
	end)
	frame.header:SetPoint('TOPRIGHT', -8, -7)
	frame.dragHandle = CreateFrame('Button', nil, frame)
	frame.dragHandle:SetPoint('TOPLEFT', frame, 'TOPLEFT', 3, -3)
	frame.dragHandle:SetPoint('TOPRIGHT', frame, 'TOPRIGHT', -3, -3)
	frame.dragHandle:SetHeight(24)
	frame.dragHandle:EnableMouse(true)
	frame.dragHandle:SetScript('OnMouseDown', function(self, button)
		if button == 'LeftButton' and not Database().locked and not (InCombatLockdown and InCombatLockdown()) then frame:StartMoving() end
	end)
	frame.dragHandle:SetScript('OnMouseUp', function()
		if InCombatLockdown and InCombatLockdown() then return end
		frame:StopMovingOrSizing()
		local db = Database()
		local _, _, _, x, y = frame:GetPoint()
		db.x, db.y = x or 0, y or 0
	end)
	frame.resize = CreateFrame('Button', nil, frame); frame.resize:SetSize(16, 16); frame.resize:SetPoint('BOTTOMRIGHT', -2, 2); frame.resize:EnableMouse(true)
	frame.resize:SetNormalTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Up]]); frame.resize:SetHighlightTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Highlight]]); frame.resize:SetPushedTexture([[Interface\ChatFrame\UI-ChatIM-SizeGrabber-Down]])
	frame.resize:SetScript('OnMouseDown', function() if not (InCombatLockdown and InCombatLockdown()) then frame:StartSizing('BOTTOMRIGHT') end end)
	frame.resize:SetScript('OnMouseUp', function()
		if InCombatLockdown and InCombatLockdown() then return end
		frame:StopMovingOrSizing()
		local db = Database()
		db.width, db.height = frame:GetSize()
		PlaceRows()
		Refresh()
	end)
	local events = CreateFrame('Frame')
	for _, event in ipairs({ 'NAME_PLATE_UNIT_ADDED', 'NAME_PLATE_UNIT_REMOVED', 'UNIT_TARGET', 'UNIT_HEALTH', 'UNIT_MAXHEALTH', 'UNIT_SPELLCAST_START', 'UNIT_SPELLCAST_STOP', 'UNIT_SPELLCAST_FAILED', 'UNIT_SPELLCAST_INTERRUPTED', 'GROUP_ROSTER_UPDATE', 'PLAYER_ENTERING_WORLD', 'PLAYER_TARGET_CHANGED', 'PLAYER_REGEN_ENABLED' }) do events:RegisterEvent(event) end
	events:SetScript('OnEvent', function(_, event, unit)
		if event == 'PLAYER_TARGET_CHANGED' then targetChangeCount = targetChangeCount + 1 end
		if event == 'NAME_PLATE_UNIT_REMOVED' or event == 'NAME_PLATE_UNIT_ADDED' then
			if type(unit) == 'string' then observedCasters[unit] = nil end
		end
		if event == 'PLAYER_REGEN_ENABLED' then PlaceRows() end
		Refresh()
	end)
	events:SetScript('OnUpdate', function(_, elapsed) elapsedSinceScan = elapsedSinceScan + elapsed; if elapsedSinceScan >= 0.25 then elapsedSinceScan = 0; Refresh() end end)
	local init = CreateFrame('Frame'); init:RegisterEvent('PLAYER_LOGIN'); init:SetScript('OnEvent', function()
		local db = Database()
		frame:SetSize(db.width, db.height); frame:ClearAllPoints(); frame:SetPoint(db.point, UIParent, db.point, db.x, db.y)
		for i = 1, MAX_ROWS do CreateRow(i) end
		for i = 1, MAX_ROWS do rowOrder[i] = i end
		initialized = true
		PlaceRows()
		ExtendedTarget.SetLocked(db.locked); frame:SetShown(db.enabled); Refresh()
	end)
end
