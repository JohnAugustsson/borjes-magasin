-- Drive the actual event handler and popup with Forever's first-name/surname API.
local checks = 0
local function check(ok, why) checks = checks + 1; assert(ok, why) end
local selfName, reporter = "Inga Elm", "Sven Ash"
local first, second, outsider = "Runa Moss", "Runa Oak", "Finn Vale"

local function client(saved, initialParty)
    local env = setmetatable({}, {__index = _G})
    env._G, env.BorjesMagasinDB = env, saved or {heartbeatMinutes = 0}
    env.loadfile = function(path) return setfenv(assert(loadfile(path)), env) end
    env.dofile = function(path) return env.loadfile(path)() end
    local m = env.dofile("tests/mock_wow.lua")
    env.dofile("tests/live_mock.lua")(m, {name = selfName})
    m.party, m.hiddenNames, m.raid = initialParty or {}, {}, nil
    m.roster = {
        {name = selfName, classID = 1, presence = 1},
        {name = reporter, classID = 8, presence = 1},
    }
    local function realName(unit)
        if unit == "player" then return selfName end
        local index = tonumber(tostring(unit):match("^raid(%d+)$"))
        if index then return m.raid and m.raid[index] and m.raid[index][1] end
        return m.party[unit]
    end
    env.RegionalUniqueNamesEnabled = function() return true end
    env.UnitExists = function(unit) return realName(unit) ~= nil end
    env.UnitGUID = function(unit)
        local name = realName(unit)
        return name and "Player-1-" .. name:gsub(" ", "")
    end
    env.GetUnitName = function(unit) if not m.hiddenNames[unit] then return realName(unit) end end
    env.UnitFullName = function(unit)
        local name = env.GetUnitName(unit)
        if name then return name:match("^(%S+) (%S+)$") end
    end
    env.UnitName = env.UnitFullName
    env.UnitIsUnit = function(a, b) return realName(a) ~= nil and realName(a) == realName(b) end
    env.IsInRaid = function() return m.raid ~= nil end
    env.GetRaidRosterInfo = function(i)
        local unit = m.raid and m.raid[i]
        if unit then return unit[1], 0, unit[2] end
    end
    env.GetNumSubgroupMembers = function()
        local count = 0
        if m.raid then
            local myGroup
            for _, row in ipairs(m.raid) do if row[1] == selfName then myGroup = row[2] end end
            for _, row in ipairs(m.raid) do if row[2] == myGroup and row[1] ~= selfName then count = count + 1 end end
        else
            for _ in pairs(m.party) do count = count + 1 end
        end
        return count
    end
    env.GetNumGroupMembers = function()
        local count = env.GetNumSubgroupMembers()
        return m.raid and #m.raid or (count > 0 and count + 1 or 0)
    end
    env.IsInGroup = function() return env.GetNumGroupMembers() > 0 end
    local b = env.dofile("tests/load.lua")
    m.Fire("ADDON_LOADED", "borjes-magasin"); m.Fire("PLAYER_LOGIN"); m.Advance(2)
    return b, m, env
end

local bm, mock, env = client()
local function changeParty(names)
    mock.party = names
    mock.Fire("GROUP_ROSTER_UPDATE"); mock.Advance(1)
end
local function popup()
    local frame = bm.PartyWarningPopup
    return frame and frame:IsVisible() and frame or nil
end
local function player() return popup() and popup().player:GetText() end
local function dismiss() mock.Click(assert(popup()).dismiss) end
local packets = 0
local function receive(target, reason)
    packets = packets + 1
    local payload = assert(bm.Encode({1, target, reporter, reason, bm.Now()}))
    assert(#payload <= 180)
    mock.Fire("CHAT_MSG_ADDON", bm.PREFIX, "1|B|735-"..packets.."|1|1|"..payload, "GUILD", "Sven-Ash")
    mock.Advance(1)
end

local firstNote, otherNote = "Kept the deposit.", "Did not deliver the agreed materials."
assert(bm.AddBlacklistEntry(first, firstNote))
receive(first, otherNote)
assert(bm.AddBlacklistEntry(selfName, "Self entry"))
changeParty({party1=second})
check(not popup(), "Neither your own entry nor a different player sharing a first name triggers a warning")
mock.combat = true
changeParty({party1=second, party2=first})
check(player() == first and (not bm.Window or not bm.Window:IsVisible()), "A blacklisted outsider joining in combat opens a standalone popup")
local notes = {}
for i=1,2 do
    local frame = popup()
    notes[frame.note:GetText()] = frame.author:GetText()
    if i == 1 then check(frame.nextReport:IsVisible(), "A second report is accessible"); mock.Click(frame.nextReport) end
end
check(notes[firstNote] and notes[firstNote]:find(selfName,1,true) and notes[otherNote] and notes[otherNote]:find(reporter,1,true),
    "Both reports and their own authors are readable")
dismiss()
for _=1,3 do mock.Fire("GROUP_ROSTER_UPDATE") end
mock.Fire("GUILD_ROSTER_UPDATE"); mock.Fire("PLAYER_ENTERING_WORLD"); mock.Advance(2)
check(not popup(), "Repeated roster events and zoning do not redisplay a dismissed warning")
changeParty({party1=first, party2=second})
check(not popup(), "Party slot reordering does not create a new join")
mock.hiddenNames.party1 = true
mock.Fire("GROUP_ROSTER_UPDATE"); mock.Advance(1)
mock.hiddenNames.party1 = nil
mock.Fire("UNIT_NAME_UPDATE", "party1"); mock.Advance(1)
check(not popup(), "A temporarily unresolved member with the same GUID does not alert twice")
mock.hiddenNames.party2 = true
mock.Fire("GROUP_ROSTER_UPDATE"); mock.Advance(1)
mock.hiddenNames.party1, mock.hiddenNames.party2 = true, nil
changeParty({party1=second})
changeParty({party1=second, party2=first})
check(player() == first, "A different member's unresolved name and distinct GUID do not suppress a genuine rejoin")
dismiss()
mock.hiddenNames.party1 = nil
mock.Fire("UNIT_NAME_UPDATE", "party1"); mock.Advance(1)
changeParty({party1=second})
changeParty({party1=second, party2=first})
check(player() == first, "An actual departure and rejoin warns again")
changeParty({party1=second})
check(not popup(), "A warning closes when the reported member leaves")

-- The first report for a player may arrive through the guild channel while they are already grouped.
receive(second, "Left before handing over the item.")
check(player() == second, "A newly synced note warns about a player already in the party")
dismiss()
receive(second, "An updated account of the same trade.")
check(not popup(), "A changed note does not reopen the same encounter")
mock.combat = false
changeParty({})
mock.hiddenNames.party1 = true
changeParty({party1=first})
check(not popup(), "An unresolved name does not match an unrelated report")
mock.hiddenNames.party1 = nil
mock.Fire("UNIT_NAME_UPDATE", "party1"); mock.Advance(1)
check(player() == first, "A resolved surname is matched without another roster event")
dismiss()
changeParty({})
changeParty({party1=first, party2=second})
local one = player()
check(one == first or one == second, "A simultaneous join presents one of the two warnings")
dismiss()
check(player() == (one == first and second or first), "Dismissing the first simultaneous warning reveals the other")
dismiss()
check(not popup(), "Two joins yield exactly two warnings")
changeParty({})
changeParty({party1=first, party2=second})
local current = player()
changeParty({party1=current})
check(player() == current, "A queued member leaving preserves the currently displayed warning")
dismiss()
check(not popup(), "Leaving the party removes a member from the pending warning queue")

-- Reuse the saved guild reports. Logging in with an existing party checks it once.
bm, mock, env = client(env.BorjesMagasinDB, {party1=first})
check(player() == first, "Login checks existing group members against the saved guild blacklist")
mock.guild = "AnotherGuild"; mock.Fire("PLAYER_GUILD_UPDATE"); mock.Advance(2)
check(not popup() and #bm.GetBlacklistEntries() == 0, "A guild change hides any old-guild warning and clears its queue")
mock.guild = nil; mock.Fire("PLAYER_GUILD_UPDATE"); mock.Advance(2)
changeParty({party1=second})
check(not popup(), "Unguilded players do not see warnings from a former guild")
mock.guild = "TestGuild"; mock.Fire("PLAYER_GUILD_UPDATE"); mock.Advance(2)
if popup() then dismiss() end
changeParty({})
bm.ToggleSharing()
mock.raid = {{outsider,1},{first,1},{selfName,2},{second,2}}
mock.Fire("GROUP_ROSTER_UPDATE"); mock.Advance(1)
check(player() == second, "Only the local player's raid subgroup triggers warnings, using cached notes with sharing paused")
dismiss()
check(not popup(), "A different subgroup and the local player have no queued warning")
mock.raid[2][2] = 2
mock.Fire("GROUP_ROSTER_UPDATE"); mock.Advance(1)
check(player() == first, "Moving a blacklisted player into the local raid subgroup counts as a join")

bm, mock, env = client(nil, {party1=outsider})
mock.hiddenNames.party1 = true
mock.Fire("GROUP_ROSTER_UPDATE")
receive(outsider, "Kept the crafting materials.")
check(player() == outsider, "A late note finds a still-present known GUID while its surname is unavailable")
print(checks .. " party warning checks passed.")
