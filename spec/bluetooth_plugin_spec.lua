---
-- Unit tests for the plugin entry point (main.lua).

require("spec.helper")

describe("BluetoothPlugin", function()
    local BluetoothPlugin
    local UIManager
    local Device

    setup(function()
        Device = require("device")
        UIManager = require("ui/uimanager")
        BluetoothPlugin = require("main")
    end)

    local function newPlugin()
        local instance = BluetoothPlugin:new()
        instance.ui = { menu = { registerToMainMenu = function() end } }
        instance:init()
        return instance
    end

    before_each(function()
        UIManager:_reset()
        Device._isMTK = true
        Device.isKobo = function()
            return true
        end
        resetAllMocks()
        _G.G_reader_settings = {
            _settings = {},
            readSetting = function(self, key)
                return self._settings[key]
            end,
            saveSetting = function(self, key, value)
                self._settings[key] = value
            end,
            flush = function() end,
        }
    end)

    it("fills in every default when nothing is saved", function()
        local instance = newPlugin()
        for key, value in pairs(BluetoothPlugin.default_settings) do
            assert.are.same(value, instance.settings[key])
        end
    end)

    it("keeps a saved value over the default", function()
        G_reader_settings._settings.bluetooth_plugin = { enable_bluetooth_on_startup = true }
        local instance = newPlugin()
        assert.is_true(instance.settings.enable_bluetooth_on_startup)
        assert.is_false(instance.settings.enable_bluetooth_auto_resume)
    end)

    it("saves under its own key, not the kobo plugin's", function()
        local instance = newPlugin()
        instance.settings.swap_page_turn_when_inverted = true
        instance:saveSettings()
        assert.is_true(G_reader_settings._settings.bluetooth_plugin.swap_page_turn_when_inverted)
        assert.is_nil(G_reader_settings._settings.kobo_plugin)
    end)

    it("puts the Bluetooth widget in its tree so key events reach it", function()
        local instance = newPlugin()
        local found = false
        for _, child in ipairs(instance) do
            if child == instance.kobo_bluetooth then
                found = true
            end
        end
        assert.is_true(found)
    end)

    it("shares one Bluetooth instance across re-inits", function()
        local first = newPlugin()
        local second = newPlugin()
        assert.are.equal(first.kobo_bluetooth, second.kobo_bluetooth)
    end)

    it("adds the Bluetooth menu", function()
        local instance = newPlugin()
        local menu_items = {}
        instance:addToMainMenu(menu_items)
        assert.is_not_nil(next(menu_items))
    end)
end)
