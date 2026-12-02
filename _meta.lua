local _ = require("gettext")

return {
    name = "bluetooth",
    fullname = _("Bluetooth"),
    description = _([[Pair and connect Bluetooth page-turn remotes and keyboards on Kobo, and map their buttons to KOReader actions.]]),
    version = "0.5.0", -- x-release-please-version
    supported_platforms = { "kobo" },
}
