---
--- Unit tests for the plugin's logger with its debug switch.

require("spec.helper")

describe("Log", function()
    local Log
    local logger
    local calls
    local saved

    setup(function()
        Log = require("src/lib/bluetooth/log")
        logger = require("logger")
    end)

    before_each(function()
        calls = {}
        saved = {}
        for _, level in ipairs({ "dbg", "info", "warn", "err" }) do
            saved[level] = logger[level]
            logger[level] = function(...)
                table.insert(calls, { level = level, args = { ... } })
            end
        end
        Log.setDebug(false)
    end)

    after_each(function()
        for level, fn in pairs(saved) do
            logger[level] = fn
        end
        Log.setDebug(false)
    end)

    it("keeps debug lines at KOReader's debug level while the switch is off", function()
        Log.dbg("WmtPower:", "wrote", 1)

        assert.are.equal(1, #calls)
        assert.are.equal("dbg", calls[1].level)
        assert.are.same({ "WmtPower:", "wrote", 1 }, calls[1].args)
    end)

    it("writes debug lines at INFO with a tag while the switch is on", function()
        Log.setDebug(true)
        Log.dbg("WmtPower:", "wrote", 1)

        assert.are.equal(1, #calls)
        assert.are.equal("info", calls[1].level)
        assert.are.same({ Log.TAG, "WmtPower:", "wrote", 1 }, calls[1].args)
    end)

    it("passes info, warn and err straight through either way", function()
        for _, on in ipairs({ false, true }) do
            calls = {}
            Log.setDebug(on)
            Log.info("a")
            Log.warn("b")
            Log.err("c")

            assert.are.same({ "info", "warn", "err" }, { calls[1].level, calls[2].level, calls[3].level })
            assert.are.same({ "a" }, calls[1].args)
        end
    end)

    it("is only switched on by true", function()
        Log.setDebug("yes")
        assert.is_false(Log.debug)
        Log.setDebug(nil)
        assert.is_false(Log.debug)
        Log.setDebug(true)
        assert.is_true(Log.debug)
    end)
end)
