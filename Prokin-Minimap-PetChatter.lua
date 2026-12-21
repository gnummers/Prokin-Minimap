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

-- Speech bubbles. A bubble appears a frame or so after its chat line, holding the same text, so
-- for a moment after an Imp line any bubble showing that text is made invisible. WoW reuses
-- bubbles for other speakers, so a hidden one is made visible again as soon as its text changes
-- or it closes. Bubbles inside instances are forbidden to addons and still show.
PetChatter.BUBBLE_WATCH = 1      -- seconds to look for the bubble after its chat line
local pendingBubbles = {}        -- text -> time to stop looking for it
local hiddenBubbles = {}         -- frame made invisible -> { fontString, text, bubble }

-- Returns the frame to hide and the font string with the bubble's text.
local function GetBubbleParts(bubble)
	local holder = bubble:GetChildren()
	if holder and holder.String then
		return holder, holder.String
	end
	for _, region in ipairs({ bubble:GetRegions() }) do
		if region.GetObjectType and region:GetObjectType() == 'FontString' then
			return bubble, region
		end
	end
end

function PetChatter.ScanBubbles(now)
	for text, stopAt in pairs(pendingBubbles) do
		if now > stopAt then
			pendingBubbles[text] = nil
		end
	end
	for frame, info in pairs(hiddenBubbles) do
		local text = info[1]:GetText()
		if not info[3]:IsShown() or IsSecret(text) or text ~= info[2] then
			frame:SetAlpha(1)
			hiddenBubbles[frame] = nil
		end
	end
	if next(pendingBubbles) and C_ChatBubbles and C_ChatBubbles.GetAllChatBubbles then
		for _, bubble in pairs(C_ChatBubbles.GetAllChatBubbles()) do
			local frame, fontString = GetBubbleParts(bubble)
			local text = fontString and fontString:GetText()
			if frame and bubble:IsShown() and not hiddenBubbles[frame] and type(text) == 'string' and not IsSecret(text) and pendingBubbles[text] then
				frame:SetAlpha(0)
				hiddenBubbles[frame] = { fontString, text, bubble }
			end
		end
	end
	return next(pendingBubbles) ~= nil or next(hiddenBubbles) ~= nil
end

local bubbleWatcher = CreateFrame('Frame')
bubbleWatcher:Hide()
bubbleWatcher:SetScript('OnUpdate', function(self)
	local ok, busy = pcall(PetChatter.ScanBubbles, GetTime())
	if not ok or not busy then
		self:Hide()
	end
end)

-- Watches the event itself, so bubbles go even when no chat window shows NPC speech.
for _, event in ipairs(PetChatter.EVENTS) do
	bubbleWatcher:RegisterEvent(event)
end
bubbleWatcher:SetScript('OnEvent', function(self, event, message, author, _, _, _, _, _, _, _, languageID, lineID, guid)
	local isImp = PetChatter.IsImpLine(message, guid, languageID, author)
	if PetChatter.debug then
		PetChatter.DebugLine(event, author, guid, languageID, isImp)
	end
	if not PetChatter.IsEnabled() or not isImp then
		return
	end
	if type(lineID) == 'number' then
		seenLines[lineID] = true
	end
	if type(message) == 'string' and not IsSecret(message) then
		pendingBubbles[message] = GetTime() + PetChatter.BUBBLE_WATCH
		self:Show()
	end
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
