describe("KeyboardTyping", function()
    local KeyboardTyping
    local UIManager

    setup(function()
        require("spec/helper")
    end)

    before_each(function()
        package.loaded["src/lib/bluetooth/keyboard_typing"] = nil
        KeyboardTyping = require("src/lib/bluetooth/keyboard_typing")
        UIManager = require("ui/uimanager")
        UIManager._scheduled_tasks = {}
        UIManager._broadcast_calls = {}
    end)

    -- Runs the scheduled tasks, including those they schedule, in order.
    local function runScheduled()
        local i = 1

        while UIManager._scheduled_tasks[i] do
            UIManager._scheduled_tasks[i].callback()
            i = i + 1
        end
    end

    local function broadcastNames()
        local names = {}

        for _, call in ipairs(UIManager._broadcast_calls) do
            table.insert(names, call.event.name .. " " .. tostring(call.event.args[1]))
        end

        return names
    end

    describe("announce", function()
        it("offers the node to External keyboard after a delay", function()
            KeyboardTyping.announce("/dev/input/event4")

            assert.are.same({}, broadcastNames())
            assert.are.equal(KeyboardTyping.ANNOUNCE_DELAY, UIManager._scheduled_tasks[1].time)

            runScheduled()

            assert.are.same({ "EvdevInputInsert /dev/input/event4" }, broadcastNames())
        end)

        it("does nothing without a path", function()
            KeyboardTyping.announce(nil)

            assert.are.equal(0, #UIManager._scheduled_tasks)
        end)

        it("announces a node only once while it is held", function()
            KeyboardTyping.announce("/dev/input/event4")
            KeyboardTyping.announce("/dev/input/event4")
            runScheduled()

            assert.are.same({ "EvdevInputInsert /dev/input/event4" }, broadcastNames())
        end)
    end)

    describe("release", function()
        it("releases the node at once when it is already gone", function()
            KeyboardTyping.nodeExists = function()
                return false
            end

            KeyboardTyping.release("/dev/input/event4")

            assert.are.same({ "EvdevInputRemove /dev/input/event4" }, broadcastNames())
        end)

        it("waits for the node to be gone", function()
            local checks = 0
            KeyboardTyping.nodeExists = function()
                checks = checks + 1
                return checks < 3
            end

            KeyboardTyping.release("/dev/input/event4")
            assert.are.same({}, broadcastNames())

            runScheduled()

            assert.are.equal(3, checks)
            assert.are.same({ "EvdevInputRemove /dev/input/event4" }, broadcastNames())
        end)

        it("gives up while the node stays, leaving External keyboard its hold", function()
            local checks = 0
            KeyboardTyping.nodeExists = function()
                checks = checks + 1
                return true
            end

            KeyboardTyping.release("/dev/input/event4")
            runScheduled()

            assert.are.equal(KeyboardTyping.RELEASE_POLL_TRIES + 1, checks)
            assert.are.same({}, broadcastNames())
        end)

        it("lets a released node be announced again", function()
            KeyboardTyping.nodeExists = function()
                return false
            end

            KeyboardTyping.announce("/dev/input/event4")
            KeyboardTyping.release("/dev/input/event4")
            KeyboardTyping.announce("/dev/input/event4")
            runScheduled()

            assert.are.same({
                "EvdevInputRemove /dev/input/event4",
                "EvdevInputInsert /dev/input/event4",
                "EvdevInputInsert /dev/input/event4",
            }, broadcastNames())
        end)

        it("does nothing without a path", function()
            KeyboardTyping.release(nil)

            assert.are.equal(0, #UIManager._scheduled_tasks)
            assert.are.same({}, broadcastNames())
        end)
    end)

    describe("installSymbolKeys", function()
        local InputText, Device, field, enabled, init_calls, passed_on

        local function key(name, modifiers)
            return { key = name, modifiers = modifiers or {} }
        end

        before_each(function()
            enabled = true
            init_calls = 0
            passed_on = {}
            Device = {
                input = { event_map = { [42] = "Shift", [39] = ":" } },
                isSDL = function()
                    return false
                end,
            }
            InputText = {
                initInputEvents = function()
                    init_calls = init_calls + 1
                end,
                onKeyPress = function(self, k)
                    table.insert(passed_on, k.key)
                    return "original"
                end,
            }
            field = setmetatable({ focused = true, text = "" }, { __index = InputText })
            field.addChars = function(self, chars)
                self.text = self.text .. chars
            end

            assert.is_true(KeyboardTyping.installSymbolKeys(function()
                return enabled
            end, InputText, Device))
        end)

        it("types the shifted symbol for Shift and a number or punctuation key", function()
            for _, name in ipairs({ "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-", "=" }) do
                assert.is_true(field:onKeyPress(key(name, { Shift = true })))
            end

            assert.are.equal("!@#$%^&*()_+", field.text)
            assert.are.same({}, passed_on)
        end)

        it("leaves unshifted keys and letters to KOReader", function()
            assert.are.equal("original", field:onKeyPress(key("1")))
            assert.are.equal("original", field:onKeyPress(key("A", { Shift = true })))

            assert.are.same({ "1", "A" }, passed_on)
            assert.are.equal("", field.text)
        end)

        it("types ; for the key External keyboard names ':'", function()
            assert.is_true(field:onKeyPress(key(":")))
            assert.is_true(field:onKeyPress(key(":", { Shift = true })))

            assert.are.equal(";:", field.text)
        end)

        it("leaves shortcuts with other modifiers to KOReader", function()
            field:onKeyPress(key("1", { Shift = true, Ctrl = true }))
            field:onKeyPress(key("1", { Shift = true, Alt = true }))

            assert.are.same({ "1", "1" }, passed_on)
            assert.are.equal("", field.text)
        end)

        it("leaves an unfocused field alone", function()
            field.focused = false
            field:onKeyPress(key("1", { Shift = true }))

            assert.are.same({ "1" }, passed_on)
        end)

        it("does nothing while the setting is off", function()
            enabled = false
            field:onKeyPress(key("1", { Shift = true }))
            InputText.initInputEvents()

            assert.are.same({ "1" }, passed_on)
            assert.is_nil(Device.input.event_map[12])
        end)

        it("adds the missing keys once External keyboard's map is in", function()
            InputText.initInputEvents()

            assert.are.equal(1, init_calls)
            assert.are.equal("-", Device.input.event_map[12])
            assert.are.equal("=", Device.input.event_map[13])
            assert.are.equal("[", Device.input.event_map[26])
            assert.are.equal("]", Device.input.event_map[27])
            assert.are.equal(";", Device.input.event_map[39])
            assert.are.equal("`", Device.input.event_map[41])
        end)

        it("leaves the device's own key map alone", function()
            Device.input.event_map = { [90] = "LPgBack" }
            InputText.initInputEvents()

            assert.are.same({ [90] = "LPgBack" }, Device.input.event_map)
        end)

        it("installs only once", function()
            local wrapped = InputText.onKeyPress
            KeyboardTyping.installSymbolKeys(function()
                return true
            end, InputText, Device)

            assert.are.equal(wrapped, InputText.onKeyPress)
        end)
    end)
end)
