-- Build the same MENU_UNIT_FRIEND description as the Forever chat player-link handler.
local checks = 0
local function check(ok, why)
    checks = checks + 1
    assert(ok, why)
end

local function client(saved, regional, lateMenu)
    local env = setmetatable({}, { __index = _G })
    env._G, env.BorjesMagasinDB = env, saved or {heartbeatMinutes = 0}
    env.loadfile = function(path) return setfenv(assert(loadfile(path)), env) end
    env.dofile = function(path) return env.loadfile(path)() end
    local mock = env.dofile("tests/mock_wow.lua")
    env.dofile("tests/live_mock.lua")(mock, {name = regional and "Sven Ash" or "Alice"})
    env.RegionalUniqueNamesEnabled = function() return regional end
    if regional then
        env.UnitFullName = function(unit) if unit == "player" then return "Sven", "Ash" end end
    end
    local modifiers = {}
    local menu = {ModifyMenu = function(tag, fn)
        modifiers[tag] = modifiers[tag] or {}
        table.insert(modifiers[tag], fn)
    end}
    if not lateMenu then env.Menu = menu end
    local bm = env.dofile("tests/load.lua")
    mock.Fire("ADDON_LOADED", "borjes-magasin")
    if lateMenu then env.Menu = menu; mock.Fire("ADDON_LOADED", "Blizzard_Menu") end
    mock.Fire("PLAYER_LOGIN")
    mock.Fire("PLAYER_ENTERING_WORLD")
    mock.Fire("ADDON_LOADED", "Blizzard_FriendsFrame")
    local function actions(tag, context)
        local buttons = {}
        local root = {
            QueueDivider = function() end,
            CreateDivider = function() end,
            CreateButton = function(_, text, callback)
                buttons[#buttons + 1] = {text = text, click = callback}
                return {}
            end,
        }
        for _, fn in ipairs(modifiers[tag] or {}) do fn(context.ownerFrame, root, context) end
        return buttons
    end
    return bm, mock, env, actions
end

local function chat(name, surname)
    local frame = {}
    return {name = name, surname = surname, which = "FRIEND", chatFrame = frame, ownerFrame = frame}
end
local function action(actions, context)
    local buttons = actions("MENU_UNIT_FRIEND", context)
    assert(#buttons == 1 and buttons[1].text == "Add to Börjes blacklist",
        "Expected a single blacklist action on the player link")
    return buttons[1].click
end
local bm, mock, env, actions = client(nil, true, true)
local player = chat("Rúna-Sidlöv")
player.chatTarget = "Rúna-Sidlöv"
local openPlayer = action(actions, player)
check(not bm.Window and #bm.GetBlacklistEntries() == 0, "Opening a context menu performs no edit")
player.chatTarget, player.name = "Finn Birch", "Finn"
openPlayer()
local form = bm.Window.pages.blacklist
check(bm.Window:IsVisible() and form:IsVisible() and form.nameInput:GetText() == "Rúna Sidlöv"
    and form.noteInput.focused, "The selected name is captured even if chat recycles a link context with no line ID")
player.chatTarget, player.name = "Rúna-Sidlöv", "Rúna-Sidlöv"
mock.Click(form.submit)
check(#bm.GetBlacklistEntries() == 0 and form.notice:GetText() ~= "", "An empty reason leaves the ledger untouched")
form.noteInput:SetText("Kept the deposit.")
bm.Close()
check(#bm.GetBlacklistEntries() == 0, "Closing the prefilled form cancels the unsaved report")
openPlayer()
check(form.noteInput:GetText() == "Kept the deposit.", "Reopening the same target preserves its pending reason")

local sibling = chat("Rúna", "Gran")
action(actions, sibling)()
check(form.nameInput:GetText() == "Rúna Gran" and form.noteInput:GetText() == "",
    "A split name with the same first name gets its own empty draft")
form.noteInput:SetText("Never delivered the agreed item.")
mock.Click(form.submit)
local rows = bm.GetBlacklistEntries()
check(#rows == 1 and rows[1].player == "Rúna Gran" and rows[1].author == "Sven Ash"
    and rows[1].note == "Never delivered the agreed item.", "Saving uses the selected player and ordinary guild-author attribution")
check(form.nameInput:GetText() == "Rúna Sidlöv" and form.noteInput:GetText() == "Kept the deposit.",
    "Saving another player's note restores the parked draft without mixing their reasons")
mock.Click(form.submit)
check(#bm.GetBlacklistEntries() == 2, "Two same-first-name players retain independent notes")
action(actions, sibling)()
check(form.noteInput:GetText() == "Never delivered the agreed item.", "A saved note can be edited from a fresh chat click")
local reloaded = client(env.BorjesMagasinDB, true)
check(#reloaded.GetBlacklistEntries() == 2, "Chat-originated reports survive reloading SavedVariables")

-- A friend-list or Who result shares this tag but supplies no chat frame.
check(#actions("MENU_UNIT_FRIEND", {name="Rúna Gran", chatTarget="Rúna Gran", ownerFrame={}}) == 0,
    "A non-chat Friend menu receives no chat action")
for _, tag in ipairs({"MENU_UNIT_BN_FRIEND", "MENU_UNIT_DISCORD_USER", "MENU_UNIT_PLAYER", "MENU_ITEM"}) do
    check(#actions(tag, player) == 0, "Unrelated menu stays untouched: " .. tag)
end
for _, invalid in ipairs({"Rúna", "|Hplayer:Rúna-Gran|h[Rúna Gran]|h", "Rúna\0 Gran"}) do
    check(#actions("MENU_UNIT_FRIEND", chat(invalid)) == 0, "Incomplete and formatted names are excluded")
end
check(#actions("MENU_UNIT_FRIEND", chat({secret=true})) == 0, "Restricted chat names cannot become player notes")
local original = chat("Rúna")
original.chatTarget = "Rúna Sidlöv"
original.chatFrame, original.ownerFrame = nil, nil
original.communityClubID, original.communityStreamID = 32, 7
action(actions, original)()
check(form.nameInput:GetText() == "Rúna Sidlöv", "A frameless guild chat message preserves the original two-word chatTarget")
original.communityStreamID = nil
check(#actions("MENU_UNIT_FRIEND", original) == 0, "A club invitation without a chat stream receives no action")
original.communityClubID = nil
original.lineID, original.chatType = "824", "GUILD"
action(actions, original)()
check(form.nameInput:GetText() == "Rúna Sidlöv", "A chat addon's frameless message carries both the line and chat type")
local stale = action(actions, player)
bm.Close()
mock.guild = "AnotherGuild"
mock.Fire("PLAYER_GUILD_UPDATE")
stale()
check(not bm.Window:IsVisible() and #bm.GetBlacklistEntries() == 0, "A menu left open across a guild change cannot start a report in the new guild")
mock.guild = nil; mock.Fire("PLAYER_GUILD_UPDATE")
check(#actions("MENU_UNIT_FRIEND", player) == 0, "Unguilded characters are not offered a guild action")

local legacy, _, _, legacyActions = client(nil, false)
local otherRealm = chat("Alice", "OtherRealm"); otherRealm.chatTarget = "Alice-OtherRealm"
action(legacyActions, otherRealm)()
check(legacy.Window.pages.blacklist.nameInput:GetText() == "Alice-OtherRealm",
    "Conventional clients preserve the realm separator")
print(checks .. " chat blacklist checks passed.")
