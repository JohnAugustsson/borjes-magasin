local _, BM = ...

function BM.Open()
    local frame = BM.CreateWindow()
    BM.MarkDirty()
    frame:Show()
    BM.Refresh()
end

function BM.Close()
    if BM.Window then BM.Window:Hide() end
end

function BM.Toggle()
    if BM.Window and BM.Window:IsShown() then BM.Close() else BM.Open() end
end
