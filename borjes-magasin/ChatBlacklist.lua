local _, BM = ...
local installed = false

local function known(value)
    if not BM.Secret(value) then return value end
end

local function clickedPlayer(context)
    if BM.Secret(context) or type(context) ~= "table" then return end
    -- Friends and /who use the same menu tag. Guild/community chat can supply
    -- a stream instead of a frame, and some chat windows supply only line metadata.
    if not (known(context.chatFrame) or (known(context.communityClubID) and known(context.communityStreamID))
        or (known(context.lineID) and known(context.chatType))) then return end
    local target, name, surname = context.chatTarget, context.name, context.surname
    if BM.Secret(target) or BM.Secret(name) or BM.Secret(surname) then return end
    if target ~= nil and target ~= name then surname = nil end
    name = target or name -- the original character link, before the unit menu adjusts its display name
    if type(name) ~= "string" then return end
    if BM.RegionalNames then
        name = BM.FullCharacterName(name, surname)
    elseif type(surname) == "string" and surname ~= "" and not name:find("-", 1, true) then
        name = name .. "-" .. surname
    end
    return BM.BlacklistPlayerName(name)
end

function BM.InstallChatBlacklistMenu()
    if installed or not Menu or type(Menu.ModifyMenu) ~= "function" then return end
    Menu.ModifyMenu("MENU_UNIT_FRIEND", function(_, root, context)
        if not BM.BlacklistGuildCurrent() then return end
        local player = clickedPlayer(context)
        if not player then return end
        local scope = BM.GuildScope
        root:CreateButton("Add to Börjes blacklist", function()
            if scope == BM.GuildScope and BM.BlacklistGuildCurrent() then
                BM.OpenBlacklistForPlayer(player)
            end
        end)
    end)
    installed = true
end
