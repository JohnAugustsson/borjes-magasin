local BM = {}
for line in io.lines("borjes-magasin/borjes-magasin.toc") do
    local file = line:match("^([%w_]+%.lua)%s*$")
    if file then
        assert(loadfile("borjes-magasin/" .. file))("borjes-magasin", BM)
    end
end
return BM
