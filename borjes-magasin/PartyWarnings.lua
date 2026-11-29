local _, BM = ...
local scope, members, pending = nil, {}, {}

function BM.DismissPartyWarning(id)
    if pending[1] and pending[1].id == id then
        members[id].dismissed = true
        table.remove(pending, 1)
        BM.SetPartyWarnings(pending)
    end
end

function BM.RefreshPartyWarnings()
    local guild = BM.BlacklistGuildCurrent() and BM.GuildScope or nil
    if guild ~= scope then
        scope, members, pending = guild, {}, {}
        BM.SetPartyWarnings(pending)
    end
    if not guild or not BM.Party or not BM.SelfID then return end
    if #BM.PartyUnits == 0 and not next(members) then return end

    for _, member in ipairs(BM.PartyUnits) do
        if member.id ~= BM.SelfID then
            local visit = members[member.id] or {}
            visit.guid = member.guid or visit.guid
            members[member.id] = visit
        end
    end
    for id, visit in pairs(members) do
        if not BM.Party[id] then
            local uncertain = BM.PartyNamesPending and (BM.PartyUnknownSlot or not visit.guid
                or BM.PartyUnresolvedGUIDs[visit.guid])
            if not uncertain then members[id] = nil end
        end
    end
    local nextWarnings, queued = {}, {}
    local function add(id)
        if not members[id] or members[id].dismissed or queued[id] then return end
        local reports = BM.BlacklistReportsFor(id)
        if not reports then return end
        queued[id] = true
        nextWarnings[#nextWarnings + 1] = { id = id, player = reports[1].player, reports = reports }
    end
    -- Keep the visible player first if party slots move or another report arrives.
    for _, warning in ipairs(pending) do
        add(warning.id)
    end
    for _, member in ipairs(BM.PartyUnits) do add(member.id) end
    if BM.PartyNamesPending then
        -- A fresh note can arrive while a previously identified member's name is loading.
        for id, visit in pairs(members) do
            if visit.guid and BM.PartyUnresolvedGUIDs[visit.guid] then add(id) end
        end
    end
    if #pending == #nextWarnings then
        local same = true
        for i, warning in ipairs(pending) do
            if warning.id ~= nextWarnings[i].id or warning.reports ~= nextWarnings[i].reports then same = false; break end
        end
        if same then return end
    end
    pending = nextWarnings
    BM.SetPartyWarnings(pending)
end
