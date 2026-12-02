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

    describe("debug logging", function()
        local Log

        setup(function()
            Log = require("src/lib/bluetooth/log")
        end)

        after_each(function()
            Log.setDebug(false)
        end)

        it("is off by default and follows the saved setting at start-up", function()
            newPlugin()
            assert.is_false(Log.debug)

            G_reader_settings._settings.bluetooth_plugin = { debug_logging = true }
            newPlugin()
            assert.is_true(Log.debug)
        end)

        it("is switched from the Bluetooth settings menu and saved", function()
            local instance = newPlugin()
            local menu_items = {}
            instance:addToMainMenu(menu_items)

            local toggle
            for _, item in ipairs(menu_items.bluetooth.sub_item_table) do
                for _, sub in ipairs(item.sub_item_table or {}) do
                    if sub.text == "Enable debugging" then
                        toggle = sub
                    end
                end
            end

            assert.is_not_nil(toggle)
            assert.is_false(toggle.checked_func())

            toggle.callback()
            assert.is_true(toggle.checked_func())
            assert.is_true(Log.debug)
            assert.is_true(G_reader_settings._settings.bluetooth_plugin.debug_logging)

            toggle.callback()
            assert.is_false(Log.debug)
        end)
    end)

    describe("updates and changelog", function()
        local lfs

        setup(function()
            lfs = require("libs/libkoreader-lfs")
        end)

        before_each(function()
            G_reader_settings.isTrue = function(self, key)
                return self._settings[key] == true
            end
            lfs.symlinkattributes = function()
                return "directory"
            end
        end)

        it("ends the Bluetooth menu with Check for updates and Changelog, after a separator", function()
            local instance = newPlugin()
            local menu_items = {}
            instance:addToMainMenu(menu_items)

            local items = menu_items.bluetooth.sub_item_table
            assert.are.equal("Settings", items[#items - 2].text)
            assert.is_true(items[#items - 2].separator)
            assert.are.equal("Check for updates", items[#items - 1].text)
            assert.are.equal("Changelog", items[#items].text)
        end)

        it("taps both items on a plugin set up like KOReader's loader does", function()
            -- The loader copies _meta.lua's fields onto the plugin, so `version` is a string, not a method.
            local instance = newPlugin()
            instance.path = "."
            instance.version = "0.2.1"
            local checked, shown
            instance.checkForUpdates = function(_, current)
                checked = current
            end
            instance.showChangelog = function()
                shown = true
            end
            local menu_items = {}
            instance:addToMainMenu(menu_items)
            local items = menu_items.bluetooth.sub_item_table

            items[#items - 1].callback()
            items[#items].callback()

            assert.is_truthy(checked:match("^%d+%.%d+%.%d+$"))
            assert.is_true(shown)
        end)

        it("reads its version from _meta.lua", function()
            local instance = newPlugin()
            instance.path = "."
            assert.is_truthy(instance:currentVersion():match("^%d+%.%d+%.%d+$"))

            instance.path = "./no-such-plugin"
            assert.are.equal("?", instance:currentVersion())
        end)

        it("installs updates unless the setup manages the version or the copy is a link", function()
            local instance = newPlugin()
            instance.path = "/plugins/bluetooth.koplugin"
            assert.is_nil(instance:updateBlockedReason())

            G_reader_settings._settings.bluetooth_updates_managed = true
            assert.is_truthy(instance:updateBlockedReason():find("manages", 1, true))

            G_reader_settings._settings.bluetooth_updates_managed = nil
            lfs.symlinkattributes = function()
                return "link"
            end
            assert.is_truthy(instance:updateBlockedReason():find("source checkout", 1, true))
        end)
    end)
end)
