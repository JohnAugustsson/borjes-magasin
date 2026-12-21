local mock = dofile("tests/mock_wow.lua")
dofile("tests/live_mock.lua")(mock)
local BM = dofile("tests/load.lua")
local bob, clara = "bob-forever", "clara-forever"
local ownOfficer, ownRank = false, 4
local flags = { [2] = { [4] = true }, [5] = { [22] = true } }
C_GuildInfo.IsGuildOfficer = function() return ownOfficer end
C_GuildInfo.GuildControlGetRankFlags = function(order) return flags[order] end
GetGuildInfo = function() return mock.guild, "Custom rank name", ownRank end
mock.roster[2].guildRankOrder, mock.roster[3].guildRankOrder = 5, 2
mock.Fire("ADDON_LOADED", "borjes-magasin")
mock.Fire("PLAYER_LOGIN")

assert(BM.IsBlacklistOfficer(bob), "A custom rank with WoW's officer flag qualifies")
assert(not BM.IsBlacklistOfficer(clara), "Officer chat access or seniority alone doesn't grant removals")
assert(not BM.IsBlacklistOfficer("absent-forever"))
assert(not BM.CanRemoveBlacklistEntry())
ownOfficer = true
assert(BM.CanRemoveBlacklistEntry())
ownOfficer, ownRank = false, 0
assert(BM.CanRemoveBlacklistEntry(), "The guild master can always remove")
ownRank = 4
mock.roster[2].guildRankOrder = 2
assert(not BM.IsBlacklistOfficer(bob), "A demotion takes effect before the next roster event")
mock.roster[2].guildRankOrder = 1
assert(BM.IsBlacklistOfficer(bob), "Club rank orders start at 1 for the guild master")
mock.roster[2].guildRankOrder = 5
flags[5][22] = false
assert(not BM.IsBlacklistOfficer(bob), "Revoking only the flag is sufficient")
flags[5][22] = true
mock.roster[2], mock.roster[3] = mock.roster[3], mock.roster[2]
assert(not BM.IsBlacklistOfficer(bob), "A recycled club member handle must still match the sender")
mock.roster[2], mock.roster[3] = mock.roster[3], mock.roster[2]
mock.roster[2].guildRankOrder = { secret = true }
assert(not BM.IsBlacklistOfficer(bob))
mock.roster[2].guildRankOrder, mock.roster[2].guid = nil, "Player-Bob"
C_GuildInfo.GetGuildRankOrder = function(guid) if guid == "Player-Bob" then return 5 end end
assert(BM.IsBlacklistOfficer(bob), "Use the guild rank for the roster GUID if necessary")

C_Club.GetClubMembers = function() return {} end
GetNumGuildMembers = function() return #mock.roster end
local legacyRank = 4
GetGuildRosterInfo = function(i)
    return mock.roster[i].name, "Custom rank", legacyRank, 42, "Warrior", "", "", "", true, nil, "WARRIOR"
end
BM.UpdateRoster()
assert(BM.IsBlacklistOfficer(bob), "Legacy guild roster ranks start at zero")
legacyRank = 1
assert(not BM.IsBlacklistOfficer(bob))
legacyRank = 0
assert(BM.IsBlacklistOfficer(bob))
mock.guild = "DifferentGuild"
assert(not BM.IsBlacklistOfficer(bob) and not BM.CanRemoveBlacklistEntry())
print("Guild officer permission checks passed.")
