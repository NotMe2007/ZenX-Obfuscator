-- ZenX: the JunkCode step adds code paths but never changes what a script does.
local Prometheus = require('src.prometheus')
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Error

local function obfuscate(source, steps, seed, version)
    return Prometheus.Pipeline:fromConfig({
        LuaVersion = version or 'Lua51', Seed = seed, PrettyPrint = true,
        Steps = steps,
    }):apply(source)
end

local program = [[
    local log = {}
    local function add(x) log[#log + 1] = tostring(x) end
    local function early(n)
        if n > 3 then return "big" elseif n == 3 then return "three" else add(n) end
        do local inner = n * 2; add(inner) end
        return "small"
    end
    for i = 1, 5 do add(early(i)) end
    local i = 0
    while true do i = i + 1; if i > 4 then break end end
    repeat i = i - 1 until i < 2
    local obj = {value = 3}
    function obj:double() return self.value * 2 end
    add(obj:double())
    add((function(...) return select("#", ...) end)(1, nil, 3))
    return table.concat(log, ","), i
]]
local expected = {assert(loadstring(program))()}

local junkOnly = {{Name = 'JunkCode', Settings = {Density = 1, MaxPerBlock = 6}}}
for _, seed in ipairs({1, 4, 17, 99}) do
    for _, steps in ipairs({
        junkOnly,
        {{Name = 'JunkCode', Settings = {Density = 1, MaxPerBlock = 3}}, {Name = 'Vmify'}},
        {{Name = 'JunkCode', Settings = {Density = 1, MaxPerBlock = 3}}, {Name = 'Cff'}},
    }) do
        local generated = obfuscate(program, steps, seed)
        local got = {assert(loadstring(generated))()}
        for i = 1, #expected do
            assert(got[i] == expected[i], 'seed ' .. seed .. ': result ' .. i .. ' changed: ' .. tostring(got[i]))
        end
    end
end

-- Junk is really added.
local plain = obfuscate(program, {}, 3)
local junked = obfuscate(program, junkOnly, 3)
assert(#junked > #plain * 2, 'JunkCode should add code')

-- Functions near the 200 local limit are left alone.
local names = {}
for i = 1, 195 do names[i] = 'v' .. i end
local crowded = 'local function f() local ' .. table.concat(names, ', ') .. ' = 1 return v1 end return f()'
assert(assert(loadstring(obfuscate(crowded, junkOnly, 1)))() == 1)

-- Luau syntax still works with junk (types, continue, compound assignment).
local luau = [[
    local total: number = 0
    for i = 1, 6 do
        if i % 2 == 0 then continue end
        total += i
    end
    return total
]]
-- (through Vmify, since plain Lua 5.1 can't run continue)
local generated = obfuscate(luau, {junkOnly[1], {Name = 'Vmify'}}, 2, 'LuaU')
assert(assert(loadstring(generated))() == 9, 'Luau script changed')
print('JunkCode checks passed')
