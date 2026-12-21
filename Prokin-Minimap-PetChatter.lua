-- Hides the warlock Imp's "says" lines from chat, and their speech bubbles, for every player's Imp.
--
-- The Imp grumbles in chat whenever it is sent to attack, and everyone nearby sees it as an NPC
-- "says" line under whatever name the pet was given. A line is hidden when its speaker's GUID is
-- an Imp (creature 416, a pet or a summoned NPC), which works in every client language. When the
-- game withholds the GUID, the line is matched against the Imp's English text instead, and in
-- chat lockdown, when the text is hidden too, a Demonic line is hidden. Its speech bubble is hidden
-- too, outside instances (see below).
--
-- Turn it off with "Hide Imp chat lines" in Options or /pkm imp off.

local PetChatter = _G.ProkinMinimapPetChatter or {}
_G.ProkinMinimapPetChatter = PetChatter

PetChatter.IMP_CREATURE_ID = 416
PetChatter.DEMONIC_LANGUAGE_ID = 8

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
function PetChatter.IsImpGUID(guid)
	if type(guid) ~= 'string' or IsSecret(guid) then
		return false
	end
	local unitType, creatureID = guid:match('^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-')
	return (unitType == 'Pet' or unitType == 'Creature') and tonumber(creatureID) == PetChatter.IMP_CREATURE_ID
end

function PetChatter.IsImpLine(message, guid, languageID)
	if PetChatter.IsImpGUID(guid) then
		return true
	end
	-- In chat lockdown Forever hides the speaker and the text, but never the language. The Imp's
	-- other lines are untranslated Demonic, so a Demonic line from a hidden speaker goes too.
	if IsSecret(guid) and languageID == PetChatter.DEMONIC_LANGUAGE_ID then
		return true
	end
	if type(message) ~= 'string' or IsSecret(message) then
		return false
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
function PetChatter.Filter(_, _, message, _, _, _, _, _, _, _, _, languageID, lineID, guid)
	local hide = PetChatter.IsEnabled() and PetChatter.IsImpLine(message, guid, languageID)
	if hide and type(lineID) == 'number' then
		hiddenLines[lineID] = true
	end
	return hide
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
bubbleWatcher:RegisterEvent('CHAT_MSG_MONSTER_SAY')
bubbleWatcher:SetScript('OnEvent', function(self, _, message, _, _, _, _, _, _, _, _, languageID, lineID, guid)
	if not PetChatter.IsEnabled() or not PetChatter.IsImpLine(message, guid, languageID) then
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
		add('CHAT_MSG_MONSTER_SAY', PetChatter.Filter)
		PetChatter.installed = true
	end
end

PetChatter.Install()
