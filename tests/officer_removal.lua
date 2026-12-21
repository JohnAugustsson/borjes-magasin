local checks, epochOffset = 0, 0
local function check(ok, text)
    checks = checks + 1
    assert(ok, text)
end

local roles = { ["Sven Ash"] = 2, ["Sven Oak"] = 4, ["Inga Elm"] = 1 }
local function client(name, saved)
    local env = setmetatable({}, {__index = _G})
    env._G, env.BorjesMagasinDB = env, saved or {heartbeatMinutes = 0}
    env.loadfile = function(path) return setfenv(assert(loadfile(path)), env) end
    env.dofile = function(path) return env.loadfile(path)() end
    local m = env.dofile("tests/mock_wow.lua")
    env.dofile("tests/live_mock.lua")(m, {name = name})
    m.epoch, m.roster = m.epoch + epochOffset, {}
    for member, role in pairs(roles) do
        m.roster[#m.roster+1] = {name = member, role = role, guildRankOrder = role, classID = 1, level = 60, presence = 1}
    end
    env.RegionalUniqueNamesEnabled = function() return true end
    env.UnitFullName = function(unit) if unit == "player" then return name:match("^(%S+) (%S+)$") end end
    env.Enum = {ClubRoleIdentifier = {Owner = 1, Leader = 2, Moderator = 3, Member = 4}}
    env.C_GuildInfo.GuildControlGetRankFlags = function(rank) return {[22] = rank <= 2} end
    env.C_GuildInfo.IsGuildOfficer = function() return roles[name] <= 2 end
    local b = env.dofile("tests/load.lua")
    m.Fire("ADDON_LOADED", "borjes-magasin")
    m.Fire("PLAYER_LOGIN")
    return {b = b, m = m, env = env, cursor = 0, sender = name:gsub(" ", "-")}
end

local function advance(peers, seconds)
    for _ = 1, seconds * 2 do
        epochOffset = epochOffset + .5
        for _, peer in ipairs(peers) do peer.m.Advance(.5) end
        for _, source in ipairs(peers) do
            for i = source.cursor + 1, #source.m.sent do
                local p = source.m.sent[i]
                for _, other in ipairs(peers) do
                    if other ~= source then other.m.Fire("CHAT_MSG_ADDON", p[1], p[2], p[3], source.sender) end
                end
            end
            source.cursor = #source.m.sent
        end
    end
end

local officer, member, leader = client("Sven Ash"), client("Sven Oak"), client("Inga Elm")
local peers = {officer, member, leader}
advance(peers, 40)
local player, targetID = "Runa Frost", "runa-frost"
local function reports(c) return c.b.BlacklistReportsFor(targetID) or {} end
check(officer.b.CanRemoveBlacklistEntry() and leader.b.CanRemoveBlacklistEntry(), "Officer and guild master may moderate")
check(not member.b.CanRemoveBlacklistEntry(), "Ordinary member cannot moderate")
check(member.b.AddBlacklistEntry(player, "Member report") and leader.b.AddBlacklistEntry(player, "Leader report"),
    "Independent members report the same player")
check(member.b.AddBlacklistEntry("Runa Ash", "A different player"), "Create a separate same-first-name entry")
advance(peers, 40)
local old = reports(member)[1]
check(#reports(officer) == 2 and #reports(member) == 2, "All clients receive both reports")
check(not member.b.RemoveBlacklistEntry(player), "Local action refuses a nonofficer")
local forged = member.b.Encode({2, player, member.b.Now()})
check(not officer.b.BlacklistWire.Receive("sven-oak", forged)
    and not officer.b.BlacklistWire.Receive("outside-guild", forged), "An unprivileged peer or outsider cannot supply a removal")
check(not officer.b.BlacklistWire.Receive("sven-oak", officer.b.Encode({2, player, member.b.Now(), "Sven Ash"})),
    "An asserted officer name cannot authorize a removal")
check(not officer.b.BlacklistWire.Receive("inga-elm", officer.b.Encode({2, player, member.b.Now()+301})),
    "An invalid future cutoff is rejected")
for _, c in ipairs({officer, member}) do
    c.b.Party[targetID], c.b.PartyUnits = true, {{id=targetID, name=player, guid="Player-1-Runa"}}
    c.b.RefreshPartyWarnings()
    check(c.b.PartyWarningPopup and c.b.PartyWarningPopup:IsVisible(), "Both clients have an active warning before removal")
end
check(officer.b.RemoveBlacklistEntry("Runa-Frost"), "An officer may remove another member's entry by full name")
check(#reports(officer) == 0 and #officer.b.GetBlacklistEntries() == 1, "Officer removes both reasons and preserves other players")
advance(peers, 18)
check(#reports(member) == 0 and #reports(leader) == 0, "Removal reaches both members and guild master across real sync packets")
check(not officer.b.PartyWarningPopup:IsVisible() and not member.b.PartyWarningPopup:IsVisible(),
    "Local and received removal both dismiss the active party warning")
check(member.b.ApplyBlacklistEntry("sven-ash", old) and #reports(member) == 0, "Delayed pre-removal reports do not restore the player")
local cached = client("Sven Oak", member.env.BorjesMagasinDB)
check(#reports(cached) == 0 and cached.b.ApplyBlacklistEntry("inga-elm", old) and #reports(cached) == 0,
    "The member keeps the cutoff across reload")
local returning = client("Sven Oak")
check(returning.b.ApplyBlacklistEntry("inga-elm", old) and #reports(returning) == 1, "Simulate an offline client with a stale copy")
advance({returning, leader}, 65)
check(#reports(returning) == 0, "A different officer supplies a verified cached removal while the original officer is offline")
check(returning.b.BlacklistReportsFor("runa-ash"), "A second player's report also syncs")
local sent = #leader.m.sent
returning.b.RequestSync(true)
advance({returning, leader}, 55)
local replayed = false
for i = sent+1, #leader.m.sent do
    if leader.m.sent[i][2]:match("^1|[BD]|") then replayed = true end
end
check(not replayed, "Matching regular/officer inventories do not replay the blacklist")

-- A newer report is valid even if it arrives before the officer packet.
local cutoff = leader.b.GetBlacklistRemovals()[targetID].at
local later = {player=player, author="Sven Oak", note="Another incident", at=cutoff+1}
for _, c in ipairs({leader, returning}) do
    check(c.b.ApplyBlacklistEntry("sven-oak", later), "A post-removal report is accepted")
    check(c.b.BlacklistWire.Receive("sven-ash", c.b.Encode({2, player, cutoff})), "Duplicate authorized cutoff accepted")
    check(#reports(c) == 1 and reports(c)[1].note == later.note, "A delayed duplicate preserves newer reports")
end
local staleList = leader.b.BlacklistReportsFor(targetID)
check(leader.b.AddBlacklistEntry(player, "A separate note"), "Add a new reason during confirmation")
check(not leader.b.RemoveBlacklistEntry(player, staleList), "Outdated confirmation cannot remove additional notes silently")
local before = leader.b.Now()
check(leader.b.RemoveBlacklistEntry(player) and leader.b.AddBlacklistEntry(player, "Immediate new report"),
    "A member can deliberately report the player again in the second of removal")
check(reports(leader)[1].at > before and #reports(leader) == 1, "Old reasons remain removed when a new one is filed")

-- Never drop a cutoff to make room, as a legacy client could then restore the old reasons.
leader.b.MAX_BLACKLIST_REMOVALS = 1
local ok, why = leader.b.RemoveBlacklistEntry("Runa Ash")
check(not ok and type(why) == "string" and leader.b.BlacklistReportsFor("runa-ash"), "Capacity refusal is explicit and preserves the report")
local otherGuild = returning.m.guild
returning.m.guild = "OtherGuild"
returning.m.Fire("PLAYER_GUILD_UPDATE")
advance({returning}, 3)
check(returning.b.ApplyBlacklistEntry("sven-ash", old) and #reports(returning) == 1,
    "A cutoff from a different guild cannot block that guild's reports")
returning.m.guild = otherGuild
returning.m.Fire("PLAYER_GUILD_UPDATE")
advance({returning}, 3)
check(#reports(returning) == 1 and reports(returning)[1].note == later.note, "Returning restores this guild's exact state")
print(checks .. " officer removal checks passed.")
