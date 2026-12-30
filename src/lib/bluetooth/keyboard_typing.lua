---
--- Typing with a Bluetooth keyboard in KOReader's text fields.
---
--- The plugin reads each Bluetooth input device in a reader of its own, which serves the key
--- bindings but never tells KOReader that a keyboard arrived, so no letters reach a text field.
--- KOReader's External keyboard plugin is what turns typing on, and it only listens for the events
--- KOReader raises when a USB device is plugged in or out (EvdevInputInsert, EvdevInputRemove).
--- This module raises the same events for a Bluetooth device. External keyboard checks the node
--- itself and ignores anything that is not a keyboard, so a page-turn remote is left alone.
---
--- KOReader's text fields also use Shift only for capital letters, and External keyboard's key map
--- leaves out - = [ ] ` and names the ; key ":". installSymbolKeys fills those gaps for the US
--- layout, for any keyboard External keyboard has adopted.

local Event = require("ui/event")
local UIManager = require("ui/uimanager")
local lfs = require("libs/libkoreader-lfs")
local logger = require("src/lib/bluetooth/log")

local KeyboardTyping = {
    -- Seconds between the plugin opening a node and announcing it, so the node is settled.
    ANNOUNCE_DELAY = 1,
    -- How often and how many times to look for the node to be gone after the plugin closes it.
    RELEASE_POLL_INTERVAL = 1,
    RELEASE_POLL_TRIES = 10,
    -- Nodes announced to External keyboard and not yet released. External keyboard keeps its hold
    -- across KOReader's switches between the file manager and the reader, while this plugin closes
    -- and reopens its readers on each switch: announcing again would only repeat its pop-up.
    announced = {},
    symbol_keys_installed = false,
}

-- Linux key codes External keyboard's map leaves out (or, for 39, names ":").
KeyboardTyping.EXTRA_KEYS = {
    [12] = "-", -- KEY_MINUS
    [13] = "=", -- KEY_EQUAL
    [26] = "[", -- KEY_LEFTBRACE
    [27] = "]", -- KEY_RIGHTBRACE
    [39] = ";", -- KEY_SEMICOLON
    [41] = "`", -- KEY_GRAVE
}

-- What Shift turns each key into, on a US layout.
KeyboardTyping.SHIFTED = {
    ["1"] = "!", ["2"] = "@", ["3"] = "#", ["4"] = "$", ["5"] = "%",
    ["6"] = "^", ["7"] = "&", ["8"] = "*", ["9"] = "(", ["0"] = ")",
    ["-"] = "_", ["="] = "+", ["["] = "{", ["]"] = "}", ["\\"] = "|",
    [";"] = ":", [":"] = ":", ["'"] = '"', [","] = "<", ["."] = ">",
    ["/"] = "?", ["`"] = "~",
}

--- Whether an input node is still there.
--- @param path string
--- @return boolean
function KeyboardTyping.nodeExists(path)
    return lfs.attributes(path, "mode") ~= nil
end

--- Tells External keyboard about a node the plugin has just opened, as KOReader does for a USB
--- device that was plugged in.
--- @param path string|nil Path to /dev/input/eventN
function KeyboardTyping.announce(path)
    if not path or KeyboardTyping.announced[path] then
        return
    end

    KeyboardTyping.announced[path] = true

    UIManager:scheduleIn(KeyboardTyping.ANNOUNCE_DELAY, function()
        logger.info("KeyboardTyping: offering", path, "to External keyboard")
        UIManager:broadcastEvent(Event:new("EvdevInputInsert", path))
    end)
end

--- After the plugin closes a node, waits for the node to be gone and then tells External keyboard,
--- as KOReader does for a USB device that was unplugged, so it lets go and a reconnect works.
--- External keyboard ignores a node it never adopted. If the node is still there after the last
--- try, the device is still connected and External keyboard keeps reading it.
--- @param path string|nil Path to /dev/input/eventN
--- @param tries number|nil Tries made so far
function KeyboardTyping.release(path, tries)
    if not path then
        return
    end

    tries = tries or 0

    if not KeyboardTyping.nodeExists(path) then
        KeyboardTyping.announced[path] = nil
        logger.info("KeyboardTyping:", path, "is gone, releasing it")
        UIManager:broadcastEvent(Event:new("EvdevInputRemove", path))

        return
    end

    if tries < KeyboardTyping.RELEASE_POLL_TRIES then
        UIManager:scheduleIn(KeyboardTyping.RELEASE_POLL_INTERVAL, function()
            KeyboardTyping.release(path, tries + 1)
        end)
    end
end

--- Teaches KOReader's text fields the US-layout shifted symbols and the keys External keyboard's
--- map leaves out. Safe to call more than once.
--- @param is_enabled function Returns whether to act; checked on every key press
--- @param InputText table|nil KOReader's InputText (looked up when nil)
--- @param Device table|nil KOReader's Device (looked up when nil)
--- @return boolean installed
function KeyboardTyping.installSymbolKeys(is_enabled, InputText, Device)
    if KeyboardTyping.symbol_keys_installed then
        return true
    end

    if not InputText then
        local ok, module = pcall(require, "ui/widget/inputtext")

        if not ok then
            logger.warn("KeyboardTyping: InputText not available, shifted symbols not installed:", module)

            return false
        end

        InputText = module
    end

    Device = Device or require("device")

    -- External keyboard calls InputText.initInputEvents() right after it merges its key map, and
    -- again after it restores the original map, so that is where the extra keys go in.
    local orig_init = InputText.initInputEvents
    InputText.initInputEvents = function(...)
        orig_init(...)

        local map = Device.input and Device.input.event_map

        -- Only while External keyboard's map is in (it names code 42, Left Shift, "Shift").
        if is_enabled() and map and map[42] == "Shift" then
            for code, name in pairs(KeyboardTyping.EXTRA_KEYS) do
                map[code] = name
            end
        end
    end

    local orig_keypress = InputText.onKeyPress
    InputText.onKeyPress = function(self, key)
        if self.focused and is_enabled() and not (Device.isSDL and Device:isSDL()) then
            local mods = key.modifiers or {}
            local other_mod = mods.Ctrl or mods.Alt or mods.Sym or mods.Meta or mods.ScreenKB

            if not other_mod then
                if mods.Shift and KeyboardTyping.SHIFTED[key.key] then
                    self:addChars(KeyboardTyping.SHIFTED[key.key])

                    return true
                elseif not mods.Shift and key.key == ":" then
                    -- External keyboard's name for the ; key, while its map is not patched yet.
                    self:addChars(";")

                    return true
                end
            end
        end

        return orig_keypress(self, key)
    end

    KeyboardTyping.symbol_keys_installed = true
    logger.info("KeyboardTyping: shifted symbols installed")

    return true
end

return KeyboardTyping
