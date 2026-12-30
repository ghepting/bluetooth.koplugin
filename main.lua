---
--- Bluetooth remotes and keyboards for KOReader on Kobo.
--- Owns the settings and hands them to KoboBluetooth, which does the work.

local _ = require("gettext")
local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local DataStorage = require("datastorage")
local Device = require("device")
local InfoMessage = require("ui/widget/infomessage")
local T = require("ffi/util").template
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")
local Changelog = require("src/changelog")
local Installer = require("src/installer")
local KoboBluetooth = require("src/kobo_bluetooth")
local Log = require("src/lib/bluetooth/log")
local Updater = require("src/updater")
local Version = require("src/version")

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
    type_with_keyboards = true,
    debug_logging = false,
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
    -- Before KoboBluetooth starts, so its start-up is logged too.
    Log.setDebug(self.settings.debug_logging)
end

function BluetoothPlugin:saveSettings()
    G_reader_settings:saveSetting(SETTINGS_KEY, self.settings)
    G_reader_settings:flush()
end

function BluetoothPlugin:addToMainMenu(menu_items)
    self.kobo_bluetooth:addToMainMenu(menu_items)

    local bluetooth = menu_items.bluetooth
    if not (bluetooth and bluetooth.sub_item_table) then
        return
    end
    local items = bluetooth.sub_item_table
    items[#items].separator = true
    table.insert(items, {
        text = _("Check for updates"),
        callback = function()
            self:checkForUpdates(self:currentVersion())
        end,
    })
    table.insert(items, {
        text = _("Changelog"),
        callback = function()
            self:showChangelog()
        end,
    })
end

-- The version in this copy's _meta.lua, or "?". Not called version: KOReader's plugin loader sets that field to
-- the _meta.lua version string, which would hide a method of the same name.
function BluetoothPlugin:currentVersion()
    local file = io.open(self.path .. "/_meta.lua", "rb")
    local text = file and file:read("*a")
    if file then
        file:close()
    end
    return Version.fromMeta(text) or "?"
end

-- Updates and changelog follow ShelfSpace's main.lua; the modules they use are synced from it.

function BluetoothPlugin:showDialog(make)
    if self.popup and UIManager:isWidgetShown(self.popup) then
        return
    end
    self.popup = make()
    UIManager:show(self.popup)
end

function BluetoothPlugin:notify(text)
    self:showDialog(function()
        return InfoMessage:new({ text = text })
    end)
end

function BluetoothPlugin:showQR(title, url)
    UIManager:show(require("ui/widget/qrmessage"):new({ title = title, text = url }))
end

-- The release notes of every release. They are kept on the device after the first fetch, so reading them
-- needs no network; a fetch happens only when there is nothing kept yet, or when "Refresh" is tapped.
function BluetoothPlugin:changelogFile()
    return DataStorage:getDataDir() .. "/cache/bluetooth/changelog.json"
end

function BluetoothPlugin:keptChangelog()
    local file = io.open(self:changelogFile(), "rb")
    if not file then
        return nil
    end
    local text = file:read("*a")
    file:close()
    local ok, releases = pcall(require("json").decode, text)
    local entries = ok and Changelog.entries(releases) or {}
    return #entries > 0 and entries or nil
end

-- Fetches the releases, keeps them, and calls done(entries) or done(nil, why not).
function BluetoothPlugin:fetchChangelog(done)
    require("ui/network/manager"):runWhenOnline(function()
        local busy = InfoMessage:new({ text = _("Fetching the changelog…") })
        UIManager:show(busy)
        UIManager:forceRePaint()
        local body, err = Updater.get(Updater.RELEASES)
        UIManager:close(busy)
        local ok, releases = false, nil
        if body then
            ok, releases = pcall(require("json").decode, body)
        end
        local entries = ok and Changelog.entries(releases) or {}
        if #entries == 0 then
            done(nil, err or _("GitHub's answer had no releases in it"))
            return
        end
        lfs.mkdir(DataStorage:getDataDir() .. "/cache")
        lfs.mkdir(DataStorage:getDataDir() .. "/cache/bluetooth")
        local file = io.open(self:changelogFile(), "wb")
        if file then
            file:write(body)
            file:close()
        end
        done(entries)
    end)
end

-- One release per page, newest first, in KOReader's own text viewer.
function BluetoothPlugin:showChangelog(index)
    local entries = self:keptChangelog()
    if not entries then
        self:fetchChangelog(function(fetched, err)
            if fetched then
                self:showChangelog(1)
            else
                self:notify(T(_("Could not fetch the changelog\n\n%1"), err))
            end
        end)
        return
    end
    index = math.max(1, math.min(index or 1, #entries))
    local viewer
    local function go(to)
        return function()
            UIManager:close(viewer)
            self:showChangelog(to)
        end
    end
    local function enabled(on, callback)
        return { enabled = on, callback = on and callback or function() end }
    end
    local older, newer = enabled(index < #entries, go(index + 1)), enabled(index > 1, go(index - 1))
    older.text, newer.text = "\xE2\x80\xB9 " .. _("Older"), _("Newer") .. " \xE2\x80\xBA"
    viewer = require("ui/widget/textviewer"):new({
        title = T(_("Changelog (%1 of %2)"), index, #entries),
        text = Changelog.render(entries[index]),
        buttons_table = {
            { older, newer },
            {
                {
                    text = _("Refresh"),
                    callback = function()
                        UIManager:close(viewer)
                        self:fetchChangelog(function(fetched, err)
                            if fetched then
                                self:showChangelog(1)
                            else
                                self:showChangelog(index)
                                self:notify(T(_("Could not refresh\n\n%1"), err))
                            end
                        end)
                    end,
                },
                {
                    text = _("Close"),
                    callback = function()
                        UIManager:close(viewer)
                    end,
                },
            },
        },
    })
    UIManager:show(viewer)
end

-- Asks GitHub for the latest release, when online, and says what it found. Runs only when asked.
function BluetoothPlugin:checkForUpdates(current)
    require("ui/network/manager"):runWhenOnline(function()
        local busy = InfoMessage:new({ text = _("Checking for updates…") })
        UIManager:show(busy)
        UIManager:forceRePaint()
        local result = Updater.check(current)
        UIManager:close(busy)
        self:showUpdateResult(current, result)
    end)
end

-- Why an update cannot be installed here, or nil when it can. A setup that pins the version (an Ansible
-- playbook, say) sets bluetooth_updates_managed, since it would undo the update; a link to a source
-- checkout is updated with git.
function BluetoothPlugin:updateBlockedReason()
    if G_reader_settings:isTrue("bluetooth_updates_managed") then
        return _("This device's setup manages the Bluetooth plugin's version, so updates are not installed from here.")
    end
    if lfs.symlinkattributes(self.path, "mode") == "link" then
        return _("This copy of the Bluetooth plugin is a link to a source checkout, so it is updated with git, not from here.")
    end
end

function BluetoothPlugin:showUpdateResult(current, result)
    local blocked = self:updateBlockedReason()
    self:showDialog(function()
        local dialog
        local function act(fn)
            return function()
                UIManager:close(dialog)
                fn()
            end
        end
        local rows = {}
        local text = Updater.message(result, current)
        if result.state == "available" then
            if blocked then
                text = text .. "\n\n" .. blocked
            elseif result.asset then
                table.insert(rows, {
                    {
                        text = _("Update now"),
                        callback = act(function()
                            self:confirmInstall(current, result)
                        end),
                    },
                })
            end
            if result.page then
                table.insert(rows, {
                    {
                        text = _("Release page (QR)"),
                        callback = function()
                            self:showQR(_("Bluetooth plugin release"), result.page)
                        end,
                    },
                })
            end
            table.insert(rows, { { text = _("Close"), callback = act(function() end) } })
            -- A viewer scrolls long release notes and keeps its buttons on screen, which a dialog's title does not.
            dialog = require("ui/widget/textviewer"):new({
                title = _("Update available"),
                text = text,
                buttons_table = rows,
            })
            return dialog
        end
        table.insert(rows, { { text = _("Close"), callback = act(function() end) } })
        dialog = ButtonDialog:new({ title = text, title_align = "center", buttons = rows })
        return dialog
    end)
end

function BluetoothPlugin:confirmInstall(current, result)
    local blocked = self:updateBlockedReason()
    if blocked then
        self:notify(blocked)
        return
    end
    self:showDialog(function()
        return ConfirmBox:new({
            text = T(
                _("Update the Bluetooth plugin from %1 to %2?\n\nThis downloads %3, checks it against GitHub's checksum, installs it and offers to restart KOReader. If anything goes wrong nothing is changed, and the current version is kept as bluetooth.koplugin.old."),
                current,
                result.latest,
                util.getFriendlySize(result.asset.size or 0)
            ),
            ok_text = _("Update"),
            ok_callback = function()
                self:installUpdate(result)
            end,
        })
    end)
end

-- Downloads, checks and installs the release in `result` (see Updater.interpret) over this plugin.
function BluetoothPlugin:installUpdate(result)
    -- The confirm box is still up while its callback runs, and showDialog shows nothing over a popup.
    if self.popup then
        UIManager:close(self.popup)
    end
    local busy = InfoMessage:new({ text = _("Updating the Bluetooth plugin…") })
    UIManager:show(busy)
    UIManager:forceRePaint()
    local cache = DataStorage:getDataDir() .. "/cache"
    lfs.mkdir(cache)
    lfs.mkdir(cache .. "/bluetooth")
    local ok, err = Installer.install(result.asset, result.latest, self.path, cache .. "/bluetooth/update.zip")
    UIManager:close(busy)
    if not ok then
        self:notify(T(_("The update was not installed, and nothing was changed.\n\n%1"), tostring(err)))
        return
    end
    local can_restart = Device:canRestart()
    self:showDialog(function()
        return ConfirmBox:new({
            text = can_restart
                    and T(_("Bluetooth plugin %1 is installed.\n\nRestart KOReader to start using it."), result.latest)
                or T(_("Bluetooth plugin %1 is installed.\n\nQuit KOReader and open it again to start using it."), result.latest),
            ok_text = can_restart and _("Restart now") or _("Quit now"),
            cancel_text = _("Later"),
            ok_callback = function()
                if can_restart then
                    UIManager:restartKOReader()
                else
                    UIManager:quit()
                end
            end,
        })
    end)
end

function BluetoothPlugin:onDispatcherRegisterActions()
    if not self.kobo_bluetooth then
        return
    end
    self.kobo_bluetooth:registerPairedDevicesWithDispatcher()
    self.kobo_bluetooth:registerBluetoothActionsWithDispatcher()
end

return BluetoothPlugin
