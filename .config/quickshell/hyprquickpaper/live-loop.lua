local mp = require("mp")
local options = { start = 0, finish = 0, hold = 0, tail = 5, blend_start = -1, blend_end = -1 }
require("mp.options").read_options(options, "genesis_loop")

local remaining
local loopEnd
local previous
local seeking = false

mp.register_event("end-file", function()
    remaining = nil
    loopEnd = nil
    previous = nil
    seeking = false
end)

local function update(position, eof)
    if seeking or not position then return end

    local duration = mp.get_property_number("duration", 0)
    if duration <= 0 then return end
    local frame = 1 / math.max(1, mp.get_property_number("container-fps", 60))
    local start = math.min(options.start, math.max(0, duration - 2 * frame))
    local finish = options.finish > start and math.min(options.finish, duration) or duration
    local tailLength = math.min((options.tail > 0 and options.tail or 5), (finish - start) / 2)
    local tail = options.blend_start >= 0 and options.blend_start or finish - tailLength

    if remaining and previous then
        if position < previous - frame then
            remaining = remaining - math.max(0, loopEnd - previous) - math.max(0, position - tail)
        else
            remaining = remaining - math.max(0, position - previous)
        end
    end
    previous = position

    local destination
    if remaining and remaining <= 0 then
        remaining = nil
        loopEnd = nil
        mp.set_property("ab-loop-a", "no")
        mp.set_property("ab-loop-b", "no")
        destination = start
    elseif not remaining and options.hold > 0 and position >= tail then
        remaining = options.hold + math.max(0, finish - position)
        loopEnd = options.blend_end >= 0 and options.blend_end
            or math.min(finish, duration - math.max(0.12, 2 * frame))
        mp.set_property_number("ab-loop-a", tail)
        mp.set_property_number("ab-loop-b", loopEnd)
    elseif not remaining and (eof or (finish < duration and position >= finish - 2 * frame)) then
        destination = start
    end

    if destination then
        seeking = true
        previous = nil
        mp.commandv("seek", destination, "absolute+exact")
        if eof then mp.set_property_bool("pause", false) end
    end
end

mp.register_event("playback-restart", function() seeking = false end)
mp.observe_property("time-pos", "number", function(_, position) update(position, false) end)
mp.observe_property("eof-reached", "bool", function(_, reached)
    if reached then update(mp.get_property_number("time-pos", 0), true) end
end)
