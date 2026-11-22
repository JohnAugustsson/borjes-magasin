-- Run each bootstrap case in a fresh Lua process.
local scenario = assert(arg[1])
local Mock = dofile("tests/mock_wow.lua")
dofile("tests/live_mock.lua")(Mock)
BorjesMagasinDB = { introduced = true, partyOnly = true, windowAnchor = {x=.05, y=-.1} }
if scenario == "preloaded" or scenario == "combat" then Mock.LoadGuildUI() end
if scenario == "combat" then Mock.combat = true end
local BM = dofile("tests/load.lua")
Mock.Fire("ADDON_LOADED", "borjes-magasin")
Mock.Fire("PLAYER_LOGIN")
assert(BM.State.partyOnly, "Saved party filter must survive reload")
assert(not BM.Window, "Create the ledger only when opened")
if scenario == "late" then
    BM.Open()
    Mock.LoadGuildUI()
elseif scenario == "failed" then
    Mock.loadFails = true
end
BM.Open()
assert(BM.Window:IsVisible() and BM.Window:GetParent() == UIParent, "Open independently of guild UI loading and combat")
local _, relative, _, x, y = BM.Window:GetPoint()
assert(relative == UIParent and math.abs(x - 96) < .01 and math.abs(y + 108) < .01, "Restore a dragged position after reload")
assert(not CommunitiesFrame or not CommunitiesFrame:IsShown(), "Never open the native guild window")
assert(#BM.FilterMembers("", "name", "week", true, BM.State.partyOnly) == 2)
print("Bootstrap passed: " .. scenario)
