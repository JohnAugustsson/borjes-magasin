local mock = dofile("tests/mock_wow.lua")
dofile("tests/live_mock.lua")(mock)
local BM = dofile("tests/load.lua")
mock.Fire("ADDON_LOADED", "borjes-magasin")
mock.Fire("PLAYER_LOGIN")

-- Role lookup and wire authentication have their own integration tests.
local officer = false
BM.IsBlacklistOfficer = function(id) return officer and id == BM.SelfID end
assert(BM.AddBlacklistEntry("Kelm-Forever", "First report"))
assert(BM.ApplyBlacklistEntry(BM.SelfID, { player = "Kelm-Forever", author = "Bob-Forever",
    note = "Another report", at = BM.Now() }))
assert(BM.AddBlacklistEntry("Tall-Forever", "Separate player"))
BM.Open()
mock.Click(BM.Window.tabs.blacklist)
local page = BM.Window.pages.blacklist
local row = page.reportRows[1]
assert(row.player:GetText() == "Kelm-Forever" and not row.remove:IsVisible())
mock.Click(row.remove)
assert(not page.removal:IsVisible() and #BM.GetBlacklistEntries() == 3)

officer = true
page:Refresh()
assert(row.remove:IsVisible(), "A promotion should reveal removal in an already-open list")
page.noteInput:SetText("Unfinished note")
page.search:SetText("First report")
mock.Click(row.remove)
assert(page.removal:IsVisible() and page.removal.player:GetText() == "Kelm-Forever")
assert(page.removal.message:GetText():find("2 guild notes", 1, true), "Confirmation counts notes hidden by search")
mock.Click(page.removal.cancel)
assert(not page.removal:IsVisible() and page.noteInput:GetText() == "Unfinished note")
assert(#BM.GetBlacklistEntries() == 3, "Cancel leaves all reports intact")

mock.Click(row.remove)
officer = false
page:Refresh()
assert(not page.removal:IsVisible() and not row.remove:IsVisible(), "Demotion closes confirmation")
mock.Click(page.removal.confirm)
assert(#BM.GetBlacklistEntries() == 3)

officer = true
page:Refresh()
mock.Click(row.remove)
assert(BM.ApplyBlacklistEntry(BM.SelfID, { player = "Kelm-Forever", author = "Bob-Forever",
    note = "Updated after confirmation opened", at = BM.Now() + 1 }))
mock.Click(page.removal.confirm)
assert(#BM.GetBlacklistEntries() == 3, "The officer must review again after a report changed")
mock.Click(row.remove)
-- Searching recycles the clicked row for a different player while confirmation is open.
page.search:SetText("Tall")
assert(row.player:GetText() == "Tall-Forever")
mock.Click(page.removal.confirm)
local remaining = BM.GetBlacklistEntries()
assert(#remaining == 1 and remaining[1].player == "Tall-Forever")
assert(not page.removal:IsVisible() and page.notice:GetText():find("Kelm-Forever", 1, true))
print("Officer blacklist UI passed.")
