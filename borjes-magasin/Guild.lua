local _, BM = ...

function BM.Open()
    local frame = BM.CreateWindow()
    BM.MarkDirty()
    frame:Show()
    BM.Refresh()
end

function BM.OpenBlacklistForPlayer(player)
    if not BM.State or not BM.BlacklistGuildCurrent() then return false end
    local name, id = BM.BlacklistPlayerName(player)
    if not id then return false end
    BM.State.tab = "blacklist"
    BM.Open()
    BM.Window.pages.blacklist:PrepareNote(name, id)
    return true
end

function BM.Close()
    if BM.Window then BM.Window:Hide() end
end

function BM.Toggle()
    if BM.Window and BM.Window:IsShown() then BM.Close() else BM.Open() end
end
