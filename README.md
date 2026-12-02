# bluetooth.koplugin

Bluetooth page-turn remotes and keyboards for KOReader on Kobo. Pair, connect and reconnect
them from inside KOReader, and map their buttons to any KOReader action.

KOReader has no Bluetooth support of its own on Kobo: Nickel runs the Bluetooth stack, and
KOReader stops Nickel when it starts. This plugin brings the stack back up from KOReader.

## Devices

- Kobo Libra Colour, Clara BW, Clara Colour (MediaTek, Kobo's `com.kobo.mtk.bluedroid` service)
- Kobo Libra 2, Elipsa 2E (BlueZ)

## Install

Download `bluetooth.koplugin.zip` from the latest release and unzip it into KOReader's
`plugins/` folder (`.adds/koreader/plugins/` on a Kobo), then restart KOReader.

After that, **Check for updates** at the bottom of the Bluetooth menu installs new releases, and
**Changelog** shows what each release changed. Nothing is checked unless you tap it. A setup that
pins the version itself, such as an Ansible playbook, can set `bluetooth_updates_managed = true`
in `settings.reader.lua`; the check then reports new releases without offering to install them.

## Use

Settings → Network → Bluetooth:

1. Turn Bluetooth on. Remotes already paired in Nickel show under **Paired devices**; otherwise
   use **Scan for devices**.
2. Connect the remote, then in **Paired devices** tap it and choose **Configure key bindings**
   (or hold it to go straight there).
3. Pick an action such as Next page, choose **Register button** and press the button on the remote.

A Kobo Remote turns pages without step 2. To give other remotes starting buttons, set
`device_profiles` under `bluetooth_plugin` in `settings.reader.lua`. Key it by the remote's
input name, which the log prints as "Input device … is named …" when it connects:

```lua
["device_profiles"] = {
    ["Stouchi Page Turner"] = {
        ["KEY_103"] = "next_page",
        ["KEY_108"] = "prev_page",
    },
},
```

A profile only applies to a remote with no buttons set yet, so mappings made in the menu stay.

**Enable on startup** and **Auto-resume after sleep** keep the remote working without a trip
to the menu. The details of every setting are in [docs/settings](docs/settings/bluetooth-settings/index.md).

## Origin and license

This is the Bluetooth support from [OGKevin/kobo.koplugin](https://github.com/OGKevin/kobo.koplugin)
by Kevin Hellemun (OGKevin) and its contributors, taken on its own at upstream commit `607691b` (2026-11-18). The
Virtual Library, reading-state sync, DRM handling and KOReader patches were removed, and
`main.lua` was rewritten to set up Bluetooth only. Settings are stored under
`bluetooth_plugin`, so this plugin and kobo.koplugin should not be installed together.

To bring in an upstream fix, diff the upstream Bluetooth files from `607691b` to the new commit
and apply that diff here.

Licensed under the GNU General Public License v3.0, the same as the original. See [LICENSE](LICENSE).
