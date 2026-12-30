# Type with Bluetooth Keyboards

## Overview

The "Type with Bluetooth keyboards" setting lets a Bluetooth keyboard type into KOReader's text
fields, such as the text editor, search and notes, the way a USB keyboard does. With it, a Kobo and
a Bluetooth keyboard make an e-ink typewriter.

## Default Behavior

- **Default**: Enabled
- **Location**: Settings → Network → Bluetooth → Settings → Type with Bluetooth keyboards
- **Needs**: KOReader's External keyboard plugin, enabled (it is by default)

## How It Works

The plugin reads each connected Bluetooth device itself, for its key bindings. On its own, that
does not tell KOReader a keyboard arrived, so no letters reach a text field. Typing in KOReader is
handled by its External keyboard plugin, which only listens for USB keyboards being plugged in and
out.

With this setting on, when a Bluetooth device's input node is opened, the plugin tells External
keyboard about it the same way KOReader does for a USB keyboard. External keyboard checks the
device itself and only takes it if it is a keyboard, so a page-turn remote is left alone. A
"Keyboard connected" pop-up confirms it. When the keyboard disconnects, External keyboard is told
it was unplugged, so it can be taken again on reconnect.

The setting also fills two gaps in KOReader's handling of any external keyboard, USB or Bluetooth:

- Shift types the shifted symbols of a US layout: `! @ # $ % ^ & * ( ) _ + { } | : " < > ? ~`.
  KOReader on its own uses Shift only for capital letters.
- The `-`, `=`, `[`, `]`, `;` and `` ` `` keys type their characters. External keyboard's key map
  leaves them out, and types `:` for the `;` key.

Other keyboard layouts are not handled: keys type what they would on a US keyboard.

## Notes

- Turning the setting on or off applies the next time the keyboard connects.
- A key that has a key binding both runs its action and types its character. Leave a keyboard you
  type on without key bindings, or bind only keys you don't type with, such as F1 to F12.
- If no "Keyboard connected" pop-up appears, check that the External keyboard plugin is enabled
  (Tools → More tools → Plugin management). `crash.log` has a `KeyboardTyping:` line each time a
  device is offered to External keyboard; External keyboard's own lines, starting with
  `ExternalKeyboard`, need KOReader's verbose logging (Tools → More tools → Developer options).

## Related Settings

- **[Key Bindings](./key-bindings.md)**: Binding keys to actions
- **[Device Ready Notifications](./device-ready-notifications.md)**: Notifications when a device
  connects
