-- Each client has its own globals and SavedVariables. Deliver only ordinary guild addon messages.
local checks, worldTime = 0, 0
local function check(ok, why)
    checks = checks + 1
    assert(ok, why)
end

local function client(name, saved)
    local env = setmetatable({}, { __index = _G })
    env._G, env.BorjesMagasinDB = env, saved or { heartbeatMinutes = 0 }
    env.loadfile = function(path) return setfenv(assert(loadfile(path)), env) end
    env.dofile = function(path) return env.loadfile(path)() end
    local m = env.dofile("tests/mock_wow.lua")
    env.dofile("tests/live_mock.lua")(m, { name = name })
    m.epoch = m.epoch + worldTime
    m.roster = {}
    for _, member in ipairs({ "Sven Ash", "Sven Oak", "Inga Elm" }) do
        m.roster[#m.roster + 1] = { name = member, classID = 1, level = 40, role = 4, presence = 1 }
    end
    env.RegionalUniqueNamesEnabled = function() return true end
    env.UnitFullName = function(unit) if unit == "player" then return name:match("^(%S+) (%S+)$") end end
    env.CanGuildPromote, env.CanGuildInvite = function() return false end, function() return false end
    local send = env.C_ChatInfo.SendAddonMessage
    env.C_ChatInfo.SendAddonMessage = function(...)
        local result = send(...)
        if result == 0 then m.sent[#m.sent][4] = name:gsub(" ", "-") end
        return result
    end
    local b = env.dofile("tests/load.lua")
    m.Fire("ADDON_LOADED", "borjes-magasin")
    m.Fire("PLAYER_LOGIN")
    return { b = b, m = m, env = env, cursor = 0 }
end

local function advance(clients, seconds, drop)
    for _ = 1, seconds * 2 do
        for _, c in ipairs(clients) do c.m.Advance(.5) end
        worldTime = worldTime + .5
        for _, sender in ipairs(clients) do
            for i = sender.cursor + 1, #sender.m.sent do
                local packet = sender.m.sent[i]
                for _, receiver in ipairs(clients) do
                    if sender ~= receiver and sender.m.guild == receiver.m.guild
                        and not (drop and drop(sender, receiver, packet)) then
                        receiver.m.Fire("CHAT_MSG_ADDON", unpack(packet, 1, 4))
                    end
                end
            end
            sender.cursor = #sender.m.sent
        end
    end
end

local function lookup(c, player, author)
    for _, entry in ipairs(c.b.GetBlacklistEntries()) do
        if c.b.Canonical(entry.player) == c.b.Canonical(player)
            and c.b.Canonical(entry.author) == c.b.Canonical(author) then return entry end
    end
end

local a, b = client("Sven Ash"), client("Sven Oak")
advance({a, b}, 30)
check(#a.b.GetBlacklistEntries() == 0, "An existing guild starts with an empty blacklist")
for _, bad in ipairs({
    {"", "test"}, {"   ", "test"}, {"Runa", "test"}, {"Runa Moss", "   "},
    {"Runa Moss", string.rep("å", 121)}, {"Runa Moss", "|Hitem:1|h[link]|h"}, {"Runa Moss", "control\0code"},
}) do
    local ok, err = a.b.AddBlacklistEntry(bad[1], bad[2])
    check(not ok and type(err) == "string", "Invalid 'name and reason' submission returns a user-facing error")
end
check(#a.b.GetBlacklistEntries() == 0, "Rejected writes do not produce rows")

-- Exercise the form in the main addon window, including an out-of-roster target.
a.b.Open()
a.m.Click(a.b.Window.tabs.blacklist)
local page = a.b.Window.pages.blacklist
check(page:IsVisible() and page.empty:IsVisible(), "Blacklist is accessible from the ledger")
check(not a.b.Window.partyFilter:IsVisible(), "The party filter does not exclude blacklist reports")
local firstNote = "Traded for six bars; received only two. Agreed price: 20g."
page.nameInput:SetText("Runa"); page.noteInput:SetText("Unresolved trade"); a.m.Click(page.submit)
check(page.nameInput:GetText() == "Runa" and page.noteInput:GetText() == "Unresolved trade" and page.notice:GetText() ~= "",
    "Validation explains the error and preserves the draft")
page.nameInput:SetText("Runa Moss"); page.noteInput:SetText((firstNote:gsub(" Agreed", "\nAgreed"))); a.m.Click(page.submit)
local first = lookup(a, "Runa Moss", "Sven Ash")
check(first and first.note == firstNote, "An ordinary guildmember can report a player outside the roster")
check(page.nameInput:GetText() == "" and page.noteInput:GetText() == "", "A successful form clears both fields")
local row = page.reportRows[1]
check(row and row:IsVisible() and row.player:GetText() == "Runa Moss" and row.author:GetText():find("Sven Ash", 1, true)
    and row.note:GetText():find(firstNote, 1, true), "Report displays the full target, author, and reason")
page.search:SetText("not-present")
check(not row:IsVisible(), "Search hides unmatched reports")
page.search:SetText("")
check(row:IsVisible(), "Clearing the filter restores the report")

-- A second author concurrently reports the same player. Neither writer should overwrite the other.
local secondNote = "Different run; rolled need after agreeing to pass."
check(b.b.AddBlacklistEntry("Runa Moss", secondNote), "A second rank-and-file player can contribute")
check(a.b.AddBlacklistEntry("Runa Elm", "Left with the group materials."), "A different surname is a separate player")
advance({a, b}, 35)
for _, c in ipairs({a, b}) do
    check(#c.b.GetBlacklistEntries() == 3, "Concurrent reports converge across the guild channel")
    check(lookup(c, "Runa Moss", "Sven Ash").note == firstNote
        and lookup(c, "Runa Moss", "Sven Oak").note == secondNote
        and lookup(c, "Runa Elm", "Sven Ash"), "Both reporter and target surnames remain distinct")
end

local longNote = string.rep("ö", 120)  -- Exactly 240 bytes, crossing a wire chunk boundary.
check(a.b.AddBlacklistEntry("Runa-Moss", longNote), "A report can update its own target using the hyphen spelling")
local chunks = {}
advance({a, b}, 35, function(sender, receiver, packet)
    if sender == a and receiver == b and packet[2]:match("^1|B|") then
        chunks[#chunks + 1] = packet
        return true
    end
end)
check(#chunks >= 2, "The longest note crosses a network packet boundary")
for _, p in ipairs(chunks) do
    check(p[3] == "GUILD" and #p[1] + #p[2] <= 254, "Guild packets fit the client limit")
    b.m.Fire("CHAT_MSG_ADDON", p[1], p[2], "PARTY", p[4])
    b.m.Fire("CHAT_MSG_ADDON", p[1], p[2], "GUILD", "Unrelated Player")
end
check(lookup(b, "Runa Moss", "Sven Ash").note == firstNote, "Wrong channel and outsiders cannot inject blacklist data")
for i = #chunks, 2, -1 do b.m.Fire("CHAT_MSG_ADDON", unpack(chunks[i], 1, 4)) end
check(lookup(b, "Runa Moss", "Sven Ash").note == firstNote, "A partial transfer keeps the last complete reason")
b.m.Fire("CHAT_MSG_ADDON", unpack(chunks[1], 1, 4))
for _, p in ipairs(chunks) do b.m.Fire("CHAT_MSG_ADDON", unpack(p, 1, 4)) end
check(#b.b.GetBlacklistEntries() == 3 and lookup(b, "Runa Moss", "Sven Ash").note == longNote
    and lookup(b, "Runa Moss", "Sven Oak").note == secondNote, "Out-of-order delivery and replay preserve both notes")

local repaired = "The deposit was returned; the agreed materials were still missing."
check(a.b.AddBlacklistEntry("Runa Elm", repaired), "Create an edit which a peer misses")
advance({a, b}, 25, function(sender, receiver, packet)
    return sender == a and receiver == b and packet[2]:match("^1|B|")
end)
check(lookup(b, "Runa Elm", "Sven Ash").note ~= repaired, "A missed update preserves the previous note")
b.b.RequestSync(true); advance({a, b}, 55)
check(lookup(b, "Runa Elm", "Sven Ash").note == repaired, "Manual sync repairs a dropped report without the author resubmitting it")

-- Reload Bob's cache. Alice is offline when a third member logs in for the first time.
local cached = client("Sven Oak", b.env.BorjesMagasinDB)
check(lookup(cached, "Runa Moss", "Sven Ash").note == longNote, "Remote entries survive reload")
local newcomer = client("Inga Elm")
advance({cached, newcomer}, 65)
check(#newcomer.b.GetBlacklistEntries() == 3 and lookup(newcomer, "Runa Moss", "Sven Ash").note == longNote,
    "A returning peer supplies an offline author's history to a new client")

cached.b.ToggleSharing()
local previous = #cached.m.sent
check(cached.b.AddBlacklistEntry("Runa Ash", "Kept the deposit."), "Paused sharing still accepts a local report")
advance({cached, newcomer}, 20)
check(#cached.m.sent == previous and not lookup(newcomer, "Runa Ash", "Sven Oak"), "Pausing suppresses outgoing reports")
cached.b.ToggleSharing()
advance({cached, newcomer}, 60)
check(lookup(newcomer, "Runa Ash", "Sven Oak"), "Resuming sharing sends the locally held report")

local function changeGuild(c, name)
    c.m.guild = name
    c.m.Fire("PLAYER_GUILD_UPDATE")
    advance({c}, 3)
end
changeGuild(newcomer, nil)
check(#newcomer.b.GetBlacklistEntries() == 0 and not newcomer.b.AddBlacklistEntry("Runa Elm", "test"),
    "Leaving the guild hides the previous list and prevents writes")
changeGuild(newcomer, "OtherGuild")
check(#newcomer.b.GetBlacklistEntries() == 0, "A new guild starts with its own independent list")
check(newcomer.b.AddBlacklistEntry("Runa Moss", "A report in the second guild"), "The new guild accepts local reports")
changeGuild(newcomer, "TestGuild")
check(#newcomer.b.GetBlacklistEntries() == 4 and not lookup(newcomer, "Runa Moss", "Inga Elm"),
    "Returning to the original guild restores its entries without leaking the second guild's data")
-- Two saved copies can contain competing updates with identical server timestamps.
-- A peer must choose the same winner whichever order those updates arrive.
local left, right = client("Sven Ash"), client("Inga Elm")
local function report(note, at)
    return {player="Runa Snow", author="Sven Oak", note=note, at=at}
end
local at = left.b.Now()
check(not left.b.ApplyBlacklistEntry("outside-guild", report("Unknown source", at)), "Only current guild peers can supply reports")
local east, west = report("Met at the east gate.", at), report("Met at the west gate.", at)
for _, pair in ipairs({{left, east, west}, {right, west, east}}) do
    local c = pair[1]
    for i = 2, 3 do check(c.b.ApplyBlacklistEntry("sven-oak", pair[i]), "Valid concurrent report accepted") end
    check(#c.b.GetBlacklistEntries() == 1, "Same-author conflicting updates yield one report")
end
local winner = lookup(left, "Runa Snow", "Sven Oak").note
check(lookup(right, "Runa Snow", "Sven Oak").note == winner, "Equal-time conflict converges in either order")
check(left.b.ApplyBlacklistEntry("sven-oak", report("Older report", at-1)), "A stale valid report is acknowledged")
check(not left.b.ApplyBlacklistEntry("sven-oak", report("Future report", at + 301)), "A future timestamp cannot lock out later reports")
check(lookup(left, "Runa Snow", "Sven Oak").note == winner, "Stale or invalid data cannot replace the chosen note")
-- Simulate the actual GUILD channel switching immediately after a local edit, before the next send tick.
changeGuild(right, "NextGuild")
advance({left, right}, 35)
check(left.b.AddBlacklistEntry("Runa Frost", "Report for the previous guild only"), "Queue an old-guild report")
left.m.guild = "NextGuild"
left.m.Fire("PLAYER_GUILD_UPDATE")
advance({left, right}, 30)
check(not lookup(right, "Runa Frost", "Sven Ash") and not lookup(left, "Runa Frost", "Sven Ash"),
    "A queued old-guild report never crosses into the new guild")
local author = client("Sven Ash")
check(author.b.AddBlacklistEntry("Runa Snow", "Z") and author.b.AddBlacklistEntry("Runa Snow", "A"),
    "Immediate revisions from the same author are accepted")
local latest = lookup(author, "Runa Snow", "Sven Ash")
check(latest.note == "A" and latest.at > author.b.Now(), "The second edit wins even within a single server second")

local smallA, smallB = client("Sven Ash"), client("Sven Oak")
local candidates = {}
for i, surname in ipairs({"Ash","Birch","Cedar","Elm","Fir","Oak","Pine"}) do
    candidates[i] = {player="Runa "..surname, author="Inga Elm", note="Same reason", at=smallA.b.Now()+math.floor(i/3)}
end
local lists = {}
for n, c in ipairs({smallA, smallB}) do
    c.b.MAX_BLACKLIST_ENTRIES = 3
    for i = 1, #candidates do
        local nextEntry = candidates[n == 1 and i or #candidates-i+1]
        check(c.b.ApplyBlacklistEntry("inga-elm", nextEntry), "A bounded cache accepts a valid incoming report")
    end
    local names = {}
    for i, row in ipairs(c.b.GetBlacklistEntries()) do names[i] = row.player end
    lists[n] = table.concat(names, ",")
    check(#names == 3 and lookup(c, "Runa Pine", "Inga Elm") and not lookup(c, "Runa Ash", "Inga Elm"),
        "A full list keeps recent reports and evicts old ones")
end
check(lists[1] == lists[2], "Independent peers converge at the size limit even on timestamp ties")
print(checks .. " blacklist checks passed.")
