-- Hides the warlock Imp's "says" lines from chat, and their speech bubbles, for every player's Imp.
--
-- The Imp grumbles in chat whenever it is sent to attack, and everyone nearby sees it as an NPC
-- "says" line under whatever name the pet was given. A line is hidden when its speaker's GUID is
-- an Imp (creature 416, a pet or a summoned NPC), which works in every client language. When the
-- game withholds the GUID, the line is matched against the Imp's English text instead, and in
-- chat lockdown, when the text is hidden too, a Demonic line is hidden. Its speech bubble is hidden
-- too, outside instances (see below).
--
-- Lines are matched by the speaker's GUID, by name against your pet and your group's pets, and
-- by Demonic from any pet. Turn it off with "Hide Imp speech" in Options or /pkm imp off.

local PetChatter = _G.ProkinMinimapPetChatter or {}
_G.ProkinMinimapPetChatter = PetChatter

PetChatter.IMP_CREATURE_ID = 416
PetChatter.DEMONIC_LANGUAGE_ID = 8
PetChatter.IMP_FAMILY = 'Imp'      -- UnitCreatureFamily in the English client
-- The Imp talks as an NPC; these cover every way its line could arrive. Player lines are never hidden.
PetChatter.EVENTS = { 'CHAT_MSG_MONSTER_SAY', 'CHAT_MSG_MONSTER_YELL', 'CHAT_MSG_MONSTER_PARTY', 'CHAT_MSG_MONSTER_EMOTE', 'CHAT_MSG_MONSTER_WHISPER', 'CHAT_MSG_SAY' }

-- The Imp's lines in the English client, as Wowhead lists them for Classic and WoW Forever.
PetChatter.IMP_LINES = {
	["Alright I'm going! Stop yelling!"] = true,
	["Just release me already! I've had enough!"] = true,
	['Make yourself useful and help me out here!'] = true,
	['This better be the last one!'] = true,
	["What? You mean you can't kill this one by yourself?"] = true,
	['You better back me up on this one!'] = true,
}

local function IsSecret(value)
	return type(issecretvalue) == 'function' and issecretvalue(value)
end

function PetChatter.IsEnabled()
	return type(ProkinMinimapDB) ~= 'table' or ProkinMinimapDB.hideImpChatter ~= false
end

-- Pet and creature GUIDs read "Pet-0-server-instance-zone-creatureID-spawn".
-- Players read "Player-server-id"; returns the type and, for NPCs and pets, the creature ID.
function PetChatter.GetCreatureID(guid)
	if type(guid) ~= 'string' or IsSecret(guid) then
		return nil
	end
	local unitType = guid:match('^(%a+)%-')
	local creatureID = guid:match('^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-')
	return unitType, tonumber(creatureID)
end
local GetCreatureID = PetChatter.GetCreatureID

function PetChatter.IsImpGUID(guid)
	local unitType, creatureID = PetChatter.GetCreatureID(guid)
	return (unitType == 'Pet' or unitType == 'Creature') and creatureID == PetChatter.IMP_CREATURE_ID
end

-- Your pet and your group's pets, by name: the speaker's name is the pet's name.
local function GetGroupPetUnits()
	local units = { 'pet' }
	if IsInRaid and IsInRaid() then
		for i = 1, 40 do
			units[#units + 1] = 'raidpet' .. i
		end
	else
		for i = 1, 4 do
			units[#units + 1] = 'partypet' .. i
		end
	end
	return units
end

-- Returns 'imp' when the speaker is a group pet that is an Imp, 'pet' for any other group pet.
function PetChatter.FindGroupPet(author)
	if type(author) ~= 'string' or IsSecret(author) or author == '' or not UnitExists then
		return nil
	end
	for _, unit in ipairs(GetGroupPetUnits()) do
		if UnitExists(unit) then
			local name = UnitName(unit)
			if not IsSecret(name) and name == author then
				local _, creatureID = GetCreatureID(UnitGUID and UnitGUID(unit))
				local family = UnitCreatureFamily and UnitCreatureFamily(unit)
				if creatureID == PetChatter.IMP_CREATURE_ID or (not IsSecret(family) and family == PetChatter.IMP_FAMILY) then
					return 'imp'
				end
				return 'pet'
			end
		end
	end
	return nil
end

function PetChatter.IsImpLine(message, guid, languageID, author)
	local unitType = GetCreatureID(guid)
	if PetChatter.IsImpGUID(guid) then
		return true
	end
	local groupPet = PetChatter.FindGroupPet(author)
	if groupPet == 'imp' then
		return true
	end
	-- The Imp's other lines are untranslated Demonic. Any warlock demon's Demonic goes: from a pet
	-- GUID, from a group pet by name, or, in chat lockdown when Forever hides the speaker and the
	-- text but never the language, from a hidden speaker.
	if languageID == PetChatter.DEMONIC_LANGUAGE_ID and (unitType == 'Pet' or groupPet == 'pet' or IsSecret(guid)) then
		return true
	end
	if unitType == 'Player' or type(message) ~= 'string' or IsSecret(message) then
		return false             -- a player typing an Imp line is left alone
	end
	return PetChatter.IMP_LINES[message:match('^%s*(.-)%s*$')] == true
end

-- Imp lines seen and hidden this session, by chat line ID, for /pkm imp.
local seenLines, hiddenLines = {}, {}

function PetChatter.GetCounts()
	local seen, hidden = 0, 0
	for lineID in pairs(seenLines) do
		seen = seen + 1
		if hiddenLines[lineID] then
			hidden = hidden + 1
		end
	end
	return seen, hidden
end

-- Chat filter: returning true drops the line from every chat window. During chat lockdown Forever
-- does not run addon filters at all, so those lines still show.
function PetChatter.Filter(_, _, message, author, _, _, _, _, _, _, _, languageID, lineID, guid)
	local hide = PetChatter.IsEnabled() and PetChatter.IsImpLine(message, guid, languageID, author)
	if hide and type(lineID) == 'number' then
		hiddenLines[lineID] = true
	end
	return hide
end

-- /pkm imp debug: for this session, print what the game sends for each NPC or pet line, so a line
-- that still shows can be traced. Player lines are skipped.
local function Describe(value)
	if IsSecret(value) then
		return '(hidden by the game)'
	end
	if value == nil or value == '' then
		return '(none)'
	end
	return tostring(value)
end

function PetChatter.DebugLine(event, author, guid, languageID, isImp)
	if GetCreatureID(guid) == 'Player' then
		return
	end
	local unitType, creatureID = GetCreatureID(guid)
	local frame = DEFAULT_CHAT_FRAME
	if frame then
		frame:AddMessage(string.format('|cff33ff99Prokin Imp debug:|r %s from %s, GUID type %s, creature %s, language %s, group pet %s -> %s',
			event, Describe(author), Describe(unitType or guid), Describe(creatureID), Describe(languageID),
			Describe(PetChatter.FindGroupPet(author)), isImp and 'hidden' or 'shown'))
	end
end

-- Speech bubbles. The engine builds the bubble when the line arrives, or only once the Imp comes
-- on screen, and hides and re-shows it as the Imp goes off screen and back. A bubble is the
-- Imp's when it shows that line's text or, when the game won't let addons read a bubble's text,
-- when it appears just after the line. It is made invisible and kept that way while it lasts.
-- WoW reuses bubbles for other speakers, so one is made visible again when it comes back with
-- other text, or long after its line. Bubbles inside instances are forbidden to addons.
PetChatter.BUBBLE_WATCH = 10     -- seconds an Imp line's bubble may still turn up
PetChatter.UNREAD_WINDOW = 0.75  -- seconds after a line in which an unreadable new bubble is the Imp's
PetChatter.BUBBLE_LIFE = 8       -- seconds a hidden bubble whose text can't be read stays hidden
PetChatter.RESHOW_WATCH = 0.5    -- seconds to look at a bubble after the engine shows it again
PetChatter.LOG_MAX = 400
local pendingLines = {}          -- { text or false, at, stopAt, claimed }
local hiddenBubbles = {}         -- outer bubble frame -> { holder, text or false, hiddenAt, reshown }
local hookedBubbles = setmetatable({}, { __mode = 'k' })
local shownBefore = setmetatable({}, { __mode = 'k' })   -- bubble -> was shown at the last scan
local justShown = setmetatable({}, { __mode = 'k' })     -- bubble -> its OnShow fired since the last scan
local logSigs = setmetatable({}, { __mode = 'k' })
local rescanUntil, logUntil = 0, 0
local bubbleWatcher

local function Trim(text)
	return text:match('^%s*(.-)%s*$')
end

local function ListBubbles(includeForbidden)
	if not (C_ChatBubbles and C_ChatBubbles.GetAllChatBubbles) then
		return false
	end
	return pcall(C_ChatBubbles.GetAllChatBubbles, includeForbidden)
end

-- Saved with /pkm imp debug on, readable in SavedVariables after /reload or logout.
function PetChatter.Log(text)
	if not PetChatter.debug or type(ProkinMinimapDB) ~= 'table' then
		return
	end
	local log = ProkinMinimapDB.impBubbleLog
	if type(log) ~= 'table' then
		log = {}
		ProkinMinimapDB.impBubbleLog = log
	end
	log[#log + 1] = string.format('%.2f %s', GetTime(), text)
	while #log > PetChatter.LOG_MAX do
		table.remove(log, 1)
	end
end

-- Returns the frame drawing the balloon and its font string. Guarded: a bubble can turn
-- forbidden on a zone change, and touching a forbidden frame raises.
local function GetBubbleParts(bubble)
	local ok, holder, fontString = pcall(function()
		if bubble.IsForbidden and bubble:IsForbidden() then
			return nil
		end
		local child = bubble:GetChildren()
		if child and child.String then
			return child, child.String
		end
		for _, region in ipairs({ bubble:GetRegions() }) do
			if region.GetObjectType and region:GetObjectType() == 'FontString' then
				return bubble, region
			end
		end
	end)
	if ok then
		return holder, fontString
	end
end

-- Returns the text, or false when the game hides it from addons, or nil when there is none.
local function GetBubbleText(fontString)
	if not fontString then
		return nil
	end
	local ok, text = pcall(fontString.GetText, fontString)
	if not ok or IsSecret(text) then
		return false
	end
	if type(text) == 'string' and text ~= '' then
		return text
	end
	return nil
end

local function SetHidden(holder, hidden)
	pcall(holder.SetAlpha, holder, hidden and 0 or 1)
end

local function GetAlpha(frame)
	local ok, alpha = pcall(frame.GetAlpha, frame)
	if ok and type(alpha) == 'number' and not IsSecret(alpha) then
		return string.format('%.2f', alpha)
	end
	return '?'
end

local function IsBubbleShown(bubble)
	local ok, shown = pcall(bubble.IsShown, bubble)
	return ok and shown == true
end

-- The pending line whose text the bubble shows; the bubble may pad or wrap it.
local function FindLineByText(text)
	if not text then
		return nil
	end
	local trimmed = Trim(text)
	for _, line in ipairs(pendingLines) do
		if line[1] and (line[1] == trimmed or (#line[1] >= 8 and text:find(line[1], 1, true))) then
			return line
		end
	end
end

-- For a bubble whose text can't be read: the newest line not yet given a bubble, if recent.
local function FindLineByTime(now)
	for i = #pendingLines, 1, -1 do
		local line = pendingLines[i]
		if not line[4] and now - line[2] <= PetChatter.UNREAD_WINDOW then
			return line
		end
	end
end

-- The engine shows a bubble again when its speaker comes back on screen, or for a new speaker.
local function OnBubbleShow(bubble)
	justShown[bubble] = true
	local info = hiddenBubbles[bubble]
	if info then
		info[4] = true
		-- Hidden again at once, before it draws, when it is still the Imp's.
		SetHidden(info[1], true)
	end
	rescanUntil = GetTime() + PetChatter.RESHOW_WATCH
	if bubbleWatcher then
		bubbleWatcher:Show()
	end
end

local function HookBubble(bubble)
	if hookedBubbles[bubble] then
		return
	end
	hookedBubbles[bubble] = true
	pcall(bubble.HookScript, bubble, 'OnShow', OnBubbleShow)
end

function PetChatter.RestoreBubbles()
	for bubble, info in pairs(hiddenBubbles) do
		SetHidden(info[1], false)
		hiddenBubbles[bubble] = nil
	end
end

local function Describe(text)
	if text == false then
		return '(hidden by the game)'
	end
	return text and ('"' .. text .. '"') or '(none)'
end

local function LogBubble(index, bubble, holder, text, shown, note)
	if not PetChatter.debug then
		return
	end
	local sig = string.format('bubble %d: shown %s, text %s, alpha %s/%s%s', index, tostring(shown), Describe(text),
		GetAlpha(bubble), holder and GetAlpha(holder) or '-', note or '')
	if note or logSigs[bubble] ~= sig then
		logSigs[bubble] = sig
		PetChatter.Log(sig)
	end
end

local function HideBubble(bubble, holder, text, now, how)
	SetHidden(holder, true)
	hiddenBubbles[bubble] = { holder, text, now, false }
	PetChatter.bubblesHidden = (PetChatter.bubblesHidden or 0) + 1
	if PetChatter.debug and DEFAULT_CHAT_FRAME then
		DEFAULT_CHAT_FRAME:AddMessage('|cff33ff99Prokin Imp debug:|r speech bubble hidden (' .. how .. ')')
	end
	return ' -> hidden (' .. how .. ')'
end

-- Inside dungeons and raids bubbles are forbidden to addons, so the only way to stop the Imp's
-- is WoW's own chatBubbles setting (say, yell and NPC bubbles). After an Imp line there, it is
-- turned off for a few seconds and then put back as it was. Party and raid chat bubbles have
-- settings of their own and are not touched. A flag in the saved settings puts it back at the
-- next login should the game close while it is off.
PetChatter.INSTANCE_MUTE = 7     -- seconds chatBubbles stays off after an Imp line in an instance
local muteUntil = 0
local lastForbidden

local function GetBubblesCVar()
	if C_CVar and C_CVar.GetCVar then
		return C_CVar.GetCVar('chatBubbles')
	end
	return GetCVar and GetCVar('chatBubbles')
end

local function SetBubblesCVar(value)
	if C_CVar and C_CVar.SetCVar then
		return pcall(C_CVar.SetCVar, 'chatBubbles', value)
	end
	return pcall(SetCVar, 'chatBubbles', value)
end

local function IsInstanced()
	local inInstance, kind = IsInInstance and IsInInstance()
	return inInstance and kind ~= 'none'
end

function PetChatter.UnmuteBubbles(why)
	local db = type(ProkinMinimapDB) == 'table' and ProkinMinimapDB
	if not (db and db.impMutedBubbles) then
		return
	end
	if GetBubblesCVar() == '0' then
		local ok = SetBubblesCVar(db.impMutedBubbles)
		PetChatter.Log(string.format('chatBubbles put back to %s (%s)%s', tostring(db.impMutedBubbles), why, ok and '' or ', failed'))
	end
	db.impMutedBubbles = nil
	muteUntil = 0
end

function PetChatter.MuteBubbles(now)
	if not IsInstanced() or type(ProkinMinimapDB) ~= 'table' then
		return
	end
	muteUntil = now + PetChatter.INSTANCE_MUTE
	if ProkinMinimapDB.impMutedBubbles then
		return                       -- already off; just kept off longer
	end
	local current = GetBubblesCVar()
	if current == '0' or current == nil then
		return                       -- the player has them off already
	end
	ProkinMinimapDB.impMutedBubbles = current
	if PetChatter.debug then
		logUntil = math.max(logUntil, now + PetChatter.INSTANCE_MUTE + 1)
	end
	local ok, err = SetBubblesCVar('0')
	PetChatter.Log(string.format('chatBubbles turned off for %ds: %s, now %s', PetChatter.INSTANCE_MUTE,
		ok and 'ok' or ('failed: ' .. tostring(err)), tostring(GetBubblesCVar())))
	if not ok then
		ProkinMinimapDB.impMutedBubbles = nil
		muteUntil = 0
	end
end

local function LogForbidden()
	if not PetChatter.debug then
		return
	end
	local ok, all = ListBubbles(true)
	local count = ok and type(all) == 'table' and #all or '?'
	if count ~= lastForbidden then
		lastForbidden = count
		PetChatter.Log('bubbles including forbidden: ' .. tostring(count) .. ', chatBubbles ' .. tostring(GetBubblesCVar()))
	end
end

function PetChatter.ScanBubbles(now)
	for i = #pendingLines, 1, -1 do
		if now > pendingLines[i][3] then
			table.remove(pendingLines, i)
		end
	end
	if muteUntil > 0 and (now > muteUntil or not PetChatter.IsEnabled()) then
		PetChatter.UnmuteBubbles('time up')
	end
	if now < logUntil then
		LogForbidden()
	end
	if not PetChatter.IsEnabled() then
		PetChatter.RestoreBubbles()
		return false
	end
	local ok, list = ListBubbles()
	if not ok or type(list) ~= 'table' then
		list = {}
	end
	local anyHiddenShown = false
	for index, bubble in ipairs(list) do
		HookBubble(bubble)
		local holder, fontString = GetBubbleParts(bubble)
		local text = GetBubbleText(fontString)
		local shown = IsBubbleShown(bubble)
		local isNew = shown and (justShown[bubble] or not shownBefore[bubble])
		justShown[bubble] = nil
		shownBefore[bubble] = shown
		local info = hiddenBubbles[bubble]
		local note
		if info then
			local someoneElse
			if text and info[2] and text ~= info[2] and not FindLineByText(text) then
				someoneElse = true          -- reused, showing other text
			elseif info[4] and shown and isNew and ((info[2] and not FindLineByText(info[2])) or (not info[2] and now - info[3] > PetChatter.BUBBLE_LIFE)) then
				someoneElse = true          -- re-shown long after its line
			end
			if someoneElse then
				SetHidden(info[1], false)
				hiddenBubbles[bubble] = nil
				note = ' -> visible again'
			else
				SetHidden(info[1], true)
				anyHiddenShown = anyHiddenShown or shown
			end
		elseif holder and shown then
			local line = FindLineByText(text)
			if line then
				line[4] = true
				note = HideBubble(bubble, holder, text, now, 'text')
			elseif text == false and isNew then
				line = FindLineByTime(now)
				if line then
					line[4] = true
					note = HideBubble(bubble, holder, false, now, 'timing')
				end
			end
		end
		if now < logUntil or note then
			LogBubble(index, bubble, holder, text, shown, note)
		end
	end
	return #pendingLines > 0 or now < rescanUntil or now < logUntil or muteUntil > 0
end

bubbleWatcher = CreateFrame('Frame')
bubbleWatcher:Hide()
bubbleWatcher:SetScript('OnUpdate', function(self)
	local ok, busy = pcall(PetChatter.ScanBubbles, GetTime())
	if not ok then
		PetChatter.Log('bubble scan error: ' .. tostring(busy))
	end
	if not ok or not busy then
		self:Hide()
	end
end)

-- Once a second, notes which bubbles are standing and hooks new ones, so a bubble seen for the
-- first time just after an Imp line is one that has only just appeared.
local function NoteStandingBubbles()
	if bubbleWatcher:IsShown() then
		return                       -- the scan keeps this up to date while it runs
	end
	local ok, list = ListBubbles()
	if ok and type(list) == 'table' then
		for _, bubble in ipairs(list) do
			HookBubble(bubble)
			shownBefore[bubble] = IsBubbleShown(bubble)
		end
	end
end
if C_Timer and C_Timer.NewTicker and C_ChatBubbles and C_ChatBubbles.GetAllChatBubbles then
	C_Timer.NewTicker(1, function()
		if PetChatter.IsEnabled() then
			pcall(NoteStandingBubbles)
		end
	end)
end

local function LogLine(event, text)
	if not PetChatter.debug then
		return
	end
	local okAll, all = ListBubbles(true)
	local okOpen, open = ListBubbles()
	local inInstance = IsInInstance and IsInInstance()
	PetChatter.Log(string.format('Imp line %s %s: %s open bubbles, %s including forbidden, in instance %s, chatBubbles %s',
		event, Describe(text), okOpen and type(open) == 'table' and #open or '?', okAll and type(all) == 'table' and #all or '?',
		inInstance and 'yes' or 'no', GetCVar and tostring(GetCVar('chatBubbles')) or '?'))
	logUntil = GetTime() + 3
end

-- /pkm imp test: the next line you /say is treated as an Imp line, to test bubbles without an Imp.
function PetChatter.StartTest()
	PetChatter.testUntil = GetTime() + 60
end

-- Watches the event itself, so bubbles go even when no chat window shows NPC speech.
for _, event in ipairs(PetChatter.EVENTS) do
	bubbleWatcher:RegisterEvent(event)
end
bubbleWatcher:RegisterEvent('PLAYER_LEAVING_WORLD')
bubbleWatcher:RegisterEvent('PLAYER_LOGOUT')
bubbleWatcher:RegisterEvent('PLAYER_ENTERING_WORLD')
bubbleWatcher:SetScript('OnEvent', function(self, event, message, author, _, _, _, _, _, _, _, languageID, lineID, guid)
	if event == 'PLAYER_ENTERING_WORLD' or event == 'PLAYER_LOGOUT' then
		PetChatter.UnmuteBubbles(event == 'PLAYER_LOGOUT' and 'logout' or 'left over from last session')
		if event == 'PLAYER_LOGOUT' then
			PetChatter.RestoreBubbles()
		end
		return
	end
	if event == 'PLAYER_LEAVING_WORLD' then
		PetChatter.UnmuteBubbles('zone change')
		-- Bubbles can turn forbidden in the next zone, where they could no longer be restored.
		PetChatter.RestoreBubbles()
		wipe(pendingLines)
		return
	end
	local isImp = PetChatter.IsImpLine(message, guid, languageID, author)
	local isTest = false
	if not isImp and event == 'CHAT_MSG_SAY' and (PetChatter.testUntil or 0) > GetTime() and GetCreatureID(guid) == 'Player'
		and UnitGUID and not IsSecret(guid) and guid == UnitGUID('player') then
		isTest, PetChatter.testUntil = true, nil
		if DEFAULT_CHAT_FRAME then
			DEFAULT_CHAT_FRAME:AddMessage('|cff33ff99Prokin Imp test:|r your line is treated as an Imp line; its bubble should vanish.')
		end
	end
	if PetChatter.debug then
		PetChatter.DebugLine(event, author, guid, languageID, isImp)
	end
	if not PetChatter.IsEnabled() or not (isImp or isTest) then
		return
	end
	if isImp and type(lineID) == 'number' then
		seenLines[lineID] = true
	end
	local text = type(message) == 'string' and not IsSecret(message) and Trim(message) or false
	if text == '' then
		text = false
	end
	local now = GetTime()
	pendingLines[#pendingLines + 1] = { text, now, now + PetChatter.BUBBLE_WATCH, false }
	LogLine(event, text)
	lastForbidden = nil
	PetChatter.MuteBubbles(now)
	LogForbidden()
	self:Show()
	-- The bubble may already exist, built in the same frame as its line.
	pcall(PetChatter.ScanBubbles, now)
end)

-- Forever moved the filter API to ChatFrameUtil; TBC keeps the old global.
function PetChatter.Install()
	if PetChatter.installed then
		return
	end
	local util = _G.ChatFrameUtil
	local add = (type(util) == 'table' and util.AddMessageEventFilter) or _G.ChatFrame_AddMessageEventFilter
	if type(add) == 'function' then
		for _, event in ipairs(PetChatter.EVENTS) do
			add(event, PetChatter.Filter)
		end
		PetChatter.installed = true
	end
end

PetChatter.Install()
