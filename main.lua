---
--- Bluetooth remotes and keyboards for KOReader on Kobo.
--- Owns the settings and hands them to KoboBluetooth, which does the work.

local WidgetContainer = require("ui/widget/container/widgetcontainer")
local KoboBluetooth = require("src/kobo_bluetooth")

local SETTINGS_KEY = "bluetooth_plugin"

local default_settings = {
    paired_devices = {},
    enable_bluetooth_auto_resume = false,
    enable_bluetooth_on_startup = false,
    enable_auto_detection_polling = false,
    disable_auto_detection_after_connect = true,
    enable_auto_connect_polling = false,
    disable_auto_connect_after_connect = true,
    dismiss_widgets_on_button = true,
    swap_page_turn_when_inverted = false,
    show_device_ready_notifications = true,
}

local BluetoothPlugin = WidgetContainer:extend({
    name = "bluetooth_plugin",
    is_doc_only = false,
    default_settings = default_settings,
})

-- KOReader calls init again on every switch between the file manager and the reader.
-- One instance owns the Bluetooth stack for the whole session.
local kobo_bluetooth_instance = nil

function BluetoothPlugin:init()
    self:loadSettings()

    if not kobo_bluetooth_instance then
        kobo_bluetooth_instance = KoboBluetooth:create()
    end
    self.kobo_bluetooth = kobo_bluetooth_instance

    -- A child widget, so it receives key, suspend and resume events.
    table.insert(self, self.kobo_bluetooth)
    self.kobo_bluetooth:initWithPlugin(self)

    self.ui.menu:registerToMainMenu(self)
    self:onDispatcherRegisterActions()
end

function BluetoothPlugin:loadSettings()
    self.settings = G_reader_settings:readSetting(SETTINGS_KEY) or {}
    for key, default_value in pairs(self.default_settings) do
        if self.settings[key] == nil then
            self.settings[key] = default_value
        end
    end
end

function BluetoothPlugin:saveSettings()
    G_reader_settings:saveSetting(SETTINGS_KEY, self.settings)
    G_reader_settings:flush()
end

function BluetoothPlugin:addToMainMenu(menu_items)
    self.kobo_bluetooth:addToMainMenu(menu_items)
end

function BluetoothPlugin:onDispatcherRegisterActions()
    if not self.kobo_bluetooth then
        return
    end
    self.kobo_bluetooth:registerPairedDevicesWithDispatcher()
    self.kobo_bluetooth:registerBluetoothActionsWithDispatcher()
end

return BluetoothPlugin
