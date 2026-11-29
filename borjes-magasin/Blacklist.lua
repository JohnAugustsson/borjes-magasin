local _, BM = ...

BM.MAX_BLACKLIST_ENTRIES = 1000
BM.BlacklistRevision = 0
local database, scope, entries, sorted, count
local byPlayer, reportLists
local refreshPending = false

local function invalidate()
    sorted = nil
    BM.BlacklistRevision = BM.BlacklistRevision + 1
end

local function refreshPage()
    local page = BM.Window and BM.Window.pages and BM.Window.pages.blacklist
    if refreshPending or not page or not page:IsVisible() then return end
    refreshPending = true
    C_Timer.After(.1, function()
        refreshPending = false
        if page:IsVisible() then page:Refresh() end
    end)
end

local function plainText(value, max)
    if BM.Secret(value) or type(value) ~= "string" or #value > max or value:find("[%c|]") then return end
    local trimmed = value:match("^%s*(.-)%s*$")
    if trimmed ~= "" then return trimmed end
end

local function character(value)
    local name = plainText(value, 96)
    if not name then return end
    if BM.RegionalNames then
        name = BM.FullCharacterName(name)
    elseif name:find("%s") or name:match("^%-") or name:match("%-$") then
        return
    end
    if name then return name, BM.Canonical(name) end
end

local function entryKey(playerID, authorID)
    return playerID .. "\31" .. authorID
end

function BM.BlacklistGuildCurrent()
    return BM.GuildScope ~= nil and BM.GuildName ~= nil and BM.Read(GetGuildInfo, "player") == BM.GuildName
end

local function validate(raw)
    if BM.Secret(raw) or type(raw) ~= "table" or not BM.Integer(raw.at, 0, BM.Now() + 300) then return end
    local player, playerID = character(raw.player)
    local author, authorID = character(raw.author)
    local note = plainText(raw.note, 240)
    if playerID and authorID and note then
        return { player = player, author = author, note = note, at = raw.at }, entryKey(playerID, authorID)
    end
end

-- Give concurrent versions a total order so every receiver keeps the same
-- note regardless of delivery order. The same order bounds the guild cache.
local function newer(a, b)
    if a.at ~= b.at then return a.at > b.at end
    if a.note ~= b.note then return a.note > b.note end
    if a.player ~= b.player then return a.player > b.player end
    return a.author > b.author
end

local function indexReport(key, row)
    local id = key:match("^([^\31]+)")
    local group = byPlayer[id] or {}
    group[key] = row
    byPlayer[id] = next(group) and group or nil
    reportLists[id] = nil
end

local function merge(key, row)
    local old = entries[key]
    if old and not newer(row, old) then return false end
    if not old and count >= BM.MAX_BLACKLIST_ENTRIES then
        local oldestKey, oldest
        for id, other in pairs(entries) do
            if not oldest or newer(oldest, other) then oldestKey, oldest = id, other end
        end
        if not newer(row, oldest) then return false end
        entries[oldestKey] = nil
        indexReport(oldestKey, nil)
    elseif not old then
        count = count + 1
    end
    entries[key] = row
    indexReport(key, row)
    invalidate()
    return true
end

-- Read once per guild change. Old installations have no blacklist, and
-- SavedVariables are shared by characters which may belong to different guilds.
local function loadGuild()
    if database == BM.DB and scope == BM.GuildScope then return entries end
    database, scope, entries, count = BM.DB, BM.GuildScope, nil, 0
    byPlayer, reportLists = {}, {}
    invalidate()
    if not database or not scope then return end
    if type(database.guildBlacklist) ~= "table" then database.guildBlacklist = {} end
    local saved = database.guildBlacklist[scope]
    entries = {}
    if type(saved) == "table" then
        for _, raw in pairs(saved) do
            local row, key = validate(raw)
            if row then merge(key, row) end
        end
    end
    database.guildBlacklist[scope] = entries
    return entries
end

-- The party scan looks up at most four other characters, independent of guild list size.
function BM.BlacklistReportsFor(id)
    if not loadGuild() or not byPlayer[id] then return end
    if not reportLists[id] then
        local list = {}
        for _, row in pairs(byPlayer[id]) do list[#list + 1] = row end
        table.sort(list, newer)
        reportLists[id] = list
    end
    return reportLists[id]
end

function BM.GetBlacklistEntries()
    if not BM.BlacklistGuildCurrent() or not loadGuild() then return {} end
    if not sorted then
        sorted = {}
        for _, row in pairs(entries) do sorted[#sorted + 1] = row end
        table.sort(sorted, function(a, b)
            local left, right = a.player:lower(), b.player:lower()
            if left ~= right then return left < right end
            return a.author:lower() < b.author:lower()
        end)
    end
    return sorted
end

function BM.AddBlacklistEntry(player, note)
    if not BM.BlacklistGuildCurrent() or not loadGuild() then return nil, "A current guild is required to add a note." end
    local name, playerID = character(player)
    if not playerID then return nil, BM.RegionalNames and "Enter the player's first name and surname."
        or "Enter a valid character name." end
    local text = plainText(note, 240)
    if not text then return nil, "Enter a plain-text reason of up to 240 bytes." end
    local author, authorID = character(BM.SelfName)
    if authorID ~= BM.SelfID then author, authorID = character(BM.SelfID) end
    if not authorID then return nil, "Your character name is unavailable." end
    local key = entryKey(playerID, authorID)
    local old, now = entries[key], BM.Now()
    if old and old.note == text then return true end
    local at = old and math.max(now, old.at + 1) or now
    if at > now + 300 then return nil, "Please try updating this note again in a moment." end
    local row = { player = name, author = author, note = text, at = at }
    if not merge(key, row) then return nil, "This guild's blacklist is full of newer reports." end
    BM.QueueBlacklistEntry(row)
    refreshPage()
    BM.RefreshPartyWarnings()
    return true
end

function BM.ApplyBlacklistEntry(peer, raw)
    if not BM.DB or BM.DB.sharing == false or not BM.Roster[peer]
        or not BM.BlacklistGuildCurrent() or not loadGuild() then return false end
    local row, key = validate(raw)
    if not row then return false end
    local changed = merge(key, row)
    if changed then
        refreshPage()
        BM.RefreshPartyWarnings()
    end
    return true, changed
end
