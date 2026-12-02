---
--- KOReader's logger, with the plugin's own debug switch ("Enable debugging" in
--- the Bluetooth settings). The plugin's modules require this one in place of
--- "logger". info, warn and err pass straight through. dbg lines are written
--- at INFO, tagged "[BT debug]", while the switch is on, so they reach
--- crash.log without KOReader's global debug mode (which logs every module).
--- With the switch off they stay at KOReader's own debug level.
---
--- The switch lives in this module's table, so a subprocess forked by
--- runInSubProcess (where the radio is powered) inherits it.

local logger = require("logger")

local Log = {
    TAG = "[BT debug]",
    debug = false,
}

--- Turns the plugin's debug logging on or off.
--- @param on boolean
function Log.setDebug(on)
    Log.debug = on == true
end

function Log.dbg(...)
    if Log.debug then
        return logger.info(Log.TAG, ...)
    end

    return logger.dbg(...)
end

function Log.info(...)
    return logger.info(...)
end

function Log.warn(...)
    return logger.warn(...)
end

function Log.err(...)
    return logger.err(...)
end

return Log
