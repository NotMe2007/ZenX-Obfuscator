local loadstring = loadstring or load -- Lua 5.2+ only has load
-- ZenX: polish found by a stress test.
-- 1. An empty or comment-only source has no size ratio (it printed inf%).
-- 2. Long stages log "still running" lines; short ones log nothing extra.
-- 3. The fast paths for quoted strings (tokenizer) and escaping (unparser)
--    give exactly what the old char-by-char code gave.
local Prometheus = require('src.prometheus')
local Progress = require('prometheus.progress') -- the instance the pipeline uses
local Tokenizer = require('prometheus.tokenizer')
local util = require('prometheus.util')
local Presets = require('src.presets')

local lines = {}
local function record(...) lines[#lines + 1] = table.concat({...}, ' ') end
Prometheus.Logger.logLevel = Prometheus.Logger.LogLevel.Info
Prometheus.Logger.logCallback = record
Prometheus.Logger.warnCallback = record

local function run(preset, source, luaVersion)
    lines = {}
    local config = Presets[preset]
    return Prometheus.Pipeline:fromConfig({
        LuaVersion = luaVersion or 'Lua51', Seed = 5, Steps = config.Steps,
    }):apply(source)
end
local function logged(pattern)
    for _, line in ipairs(lines) do
        if line:find(pattern) then return line end
    end
    return nil
end

-- 1. No code: a byte count and a warning instead of a ratio
local noCode = {
    empty = '',
    comments = '-- just a comment\n--[[ block\ncomment ]]\n',
    whitespace = '  \n\t\n',
    bom = '\239\187\191',
}
local function checkNoCode(preset, name)
    local out = run(preset, noCode[name])
    local where = preset .. '/' .. name
    assert(not logged('inf%%') and not logged('nan%%'), where .. ': ratio printed: ' .. table.concat(lines, ' | '))
    assert(not logged('Source Code size'), where .. ': ratio line for a source without code')
    assert(logged('^Generated Code size is %d+ bytes %(the source has no code%)$'), where .. ': no byte count')
    assert(logged('no runnable code'), where .. ': no warning')
    assert(loadstring(out), where .. ': output does not load')()
end
for _, preset in ipairs({'Minify', 'Roblox', 'Weak', 'Medium', 'Strong'}) do
    checkNoCode(preset, 'empty')
    checkNoCode(preset, 'comments')
end
for _, preset in ipairs({'Minify', 'Roblox'}) do -- quick presets only
    checkNoCode(preset, 'whitespace')
    checkNoCode(preset, 'bom')
end
-- Luau type declarations produce no code either
run('Roblox', 'type Point = {x: number, y: number}\n', 'LuaU')
assert(logged('no runnable code') and logged('bytes %(the source has no code%)'), 'types-only source')

-- Real code keeps the ratio and gets no warning
run('Medium', 'local x = 1\nreturn x + 1')
assert(logged('^Generated Code size is [%d.]+%% of the Source Code size$'), 'ratio missing')
assert(not logged('no runnable code'), 'warning on real code')
-- `local x =` and the next line form one valid statement (newlines are
-- whitespace in Lua and Luau), so this parses as `local x = tostring(x)`,
-- where the x on the right is the global (nil), like real Lua does
local out = run('Minify', 'local x =\n tostring(x)\nreturn x')
assert(loadstring(out)() == 'nil', 'local x = <newline> tostring(x) must parse as one statement')

-- 2. Progress lines
local source = 'local t = {}\nfor i = 1, 50 do t[i] = "v" .. i end\n'
    .. 'local function sum(a) local s = 0 for _, v in ipairs(a) do s = s + #v end return s end\n'
    .. 'return sum(t)'
local defaults = {Interval = Progress.Interval, Every = Progress.Every}
-- A small script finishes every stage before the first line is due
run('Strong', source)
assert(not logged('still running'), 'progress line on a small script: ' .. tostring(logged('still running')))
-- Due at every tick: each stage reports, Vmify says what it is doing
Progress.Interval, Progress.Every = 0, 1
local strong = run('Strong', source)
Progress.Interval, Progress.Every = defaults.Interval, defaults.Every
assert(logged('^Parsing still running %(%d+s so far%)$'), 'no parsing progress')
assert(logged('^Step "Vmify" still running %(packing VM data, %d+%%, %d+s so far%)$'), 'no Vmify percentage')
assert(logged('^Step "Vmify" still running %(loading the VM, %d+s so far%)$'), 'no Vmify phase')
assert(logged('^Code Generation still running'), 'no code generation progress')
assert(loadstring(strong)() == loadstring(source)(), 'progress broke the output')
Progress.Interval, Progress.Every = 0, 1
local medium = run('Medium', source)
Progress.Interval, Progress.Every = defaults.Interval, defaults.Every
assert(loadstring(medium)() == loadstring(source)(), 'progress broke the Medium output')
-- After a run, ticks print nothing (no stage left open)
lines = {}
Progress.Interval, Progress.Every = 0, 1
Progress.tick(1, 2)
Progress.Interval, Progress.Every = defaults.Interval, defaults.Every
assert(#lines == 0, 'tick outside a run printed: ' .. tostring(lines[1]))

-- 3a. Quoted strings: the fast path gives the same tokens and errors
local function strings(code, version)
    local tokenizer = Tokenizer:new({LuaVersion = version or 'Lua51'})
    tokenizer:append(code)
    local found = {}
    for _, token in ipairs(tokenizer:scanAll()) do
        if token.kind == 'String' then found[#found + 1] = token.value end
    end
    return found
end
local cases = {
    {[[x = "ab\"c\n d" .. '"q\65' .. "" .. 'it''s']], {'ab"c\n d', '"qA', '', 'it', 's'}},
    {[[x = "tab\tend\\"]], {'tab\tend\\'}},
    {'x = "a\rb"', {'a\rb'}},
    {"x = 'a\0b'", {'a\0b'}},
    {'x = "\\z\n     joined"', {'joined'}},
    {[[x = "\u{48}i"]], {'Hi'}, 'LuaU'},
}
for i, case in ipairs(cases) do
    local got = strings(case[1], case[3])
    assert(#got == #case[2], 'string case ' .. i .. ': token count')
    for j, want in ipairs(case[2]) do
        assert(got[j] == want, 'string case ' .. i .. ': token ' .. j)
    end
end
Prometheus.Logger.errorCallback = function(message) error(message) end -- quiet, still throws
for code, message in pairs({
    ['x = "abc'] = 'Lexing Error at Position 1:9, Unexpected end of Input',
    ["x = 'ab\ncd'"] = 'Lexing Error at Position 1:8, Unterminated String',
    ['x = "abc\\'] = 'Lexing Error at Position 1:10, Unexpected end of Input',
}) do
    local ok, err = pcall(strings, code)
    assert(not ok and tostring(err):find(message, 1, true), 'wrong error for ' .. code .. ': ' .. tostring(err))
end
local big = string.rep('abcdefghij', 100000)
assert(strings("x = '" .. big .. "'")[1] == big, '1 MB string changed')

-- 3b. Escaping: the same text as the old per-character version, for every byte
local function oldEscape(str)
    return (str:gsub('.', function(char)
        local byte = string.byte(char)
        if byte >= 32 and byte <= 126 and char ~= '\\' and char ~= '"' and char ~= "'" then return char end
        if char == '\\' then return '\\\\' end
        if char == '\n' then return '\\n' end
        if char == '\r' then return '\\r' end
        if char == '"' then return '\\"' end
        if char == "'" then return "\\'" end
        return string.format('\\%03d', byte)
    end))
end
local every = {}
for byte = 0, 255 do every[#every + 1] = string.char(byte) end
every = table.concat(every)
assert((util.escape(every)) == oldEscape(every), 'escape changed')
assert(loadstring('return "' .. util.escape(every) .. '"')() == every, 'escaped text does not read back')

print('empty source, progress and string fast path checks passed')
