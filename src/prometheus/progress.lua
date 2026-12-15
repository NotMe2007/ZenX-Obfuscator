-- This Script is Part of the ZenX Obfuscator (based on Prometheus by Elias Oelschner)
--
-- progress.lua
--
-- "Still running" lines for long runs, so a big script on a heavy preset does
-- not look frozen. The pipeline names the stage it is in (Parsing, each step,
-- Renaming Variables, Code Generation). Slow loops call Progress.tick(), which
-- looks at the clock every few hundred calls and logs a line at most once per
-- Interval seconds. A stage that ends before the first line is due prints
-- nothing, so the logs of small scripts do not change.
--
-- Why not debug.sethook: a count hook needs no call sites, but it makes the
-- whole run about 40% slower on Lua 5.4.

local logger = require("logger");

local clock = os and os.clock;

local Progress = {
	Interval = 3; -- seconds before a stage's first line, and between lines
	Every = 256; -- tick() calls between clock checks
};

local stageName, detailText, startedAt, lastLineAt;
local calls = 0;

-- Start a stage. name is how the log names it, like 'Step "Vmify"'.
function Progress.stage(name)
	stageName, detailText = name, nil;
	calls = 0;
	if clock then
		startedAt = clock();
		lastLineAt = startedAt;
	end
end

-- Say what the current stage is busy with; it shows in the next line.
function Progress.detail(text)
	detailText = text;
end

-- End the stage. Ticks print nothing until the next Progress.stage.
function Progress.finish()
	stageName, detailText = nil, nil;
end

-- Call in slow loops. done and total (optional) add a percentage.
function Progress.tick(done, total)
	if not stageName then
		return;
	end
	calls = calls + 1;
	if calls < Progress.Every then
		return;
	end
	calls = 0;
	if not clock then
		return;
	end
	local now = clock();
	if now - lastLineAt < Progress.Interval then
		return;
	end
	lastLineAt = now;
	local parts = {};
	if detailText then
		parts[#parts + 1] = detailText;
	end
	if done and total and total > 0 then
		parts[#parts + 1] = string.format("%d%%", math.min(99, math.floor(done / total * 100)));
	end
	parts[#parts + 1] = string.format("%ds so far", math.floor(now - startedAt));
	logger:info(string.format("%s still running (%s)", stageName, table.concat(parts, ", ")));
end

return Progress;
