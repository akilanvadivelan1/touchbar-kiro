# Touchbar Kiro

A little Kiro ghost on your MacBook Touch Bar that shows what Kiro is doing. Works with the Kiro IDE and the Kiro CLI.

Based on [Touchbar Claude](https://github.com/nokzon/touchbar-claude) by Janelle Tan (MIT License). The Claude mascot is replaced with Kiro's ghost, and the hooks, details and installer are rebuilt for Kiro.

## What it shows

| State | Ghost | Text |
|---|---|---|
| Ready | Floats, blinks, looks around and glides across the bar | "Ready" |
| Building | Pushes blocks onto a growing wall, with twinkling stars | A spinner word, the current tool and the time |
| Needs you | Looks up at a purple question mark | "Kiro is asking for permission" |
| Done | Hops with confetti, then plants a waving flag | "Finished in 1m 20s" |

## Tap and hold

- **Tap** the ghost to jump back to the app running your Kiro session (Kiro IDE, Terminal, iTerm and so on).
- **Hold** the ghost to see session details: the app it runs in, time spent on this turn, tool calls, last tool, and project with git branch.

Kiro's hooks do not report the model, context size or plan usage, so those are not shown.

## Requirements

- A MacBook with a Touch Bar and Xcode command line tools (`xcode-select --install`).
- Kiro IDE 1.0.182 or newer, or Kiro CLI V3. Global hooks (`~/.kiro/hooks`) need one of these.
- "Needs you" needs the PermissionRequest hook: Kiro IDE 1.4.236 or newer, or Kiro CLI 3.4.0 or newer. Older versions work, but never show that state.

## Install

```bash
cd path/to/touchbar-kiro
./install.sh
```

To start it on every login, run `./install.sh --login` instead.

The installer builds the app, copies the hook script to `~/.kiro/touchbar/`, and writes three small files to `~/.kiro/hooks/`. They apply to every workspace, so your project files are not touched. Then restart any open Kiro CLI session so it picks up the hooks.

| Hook file | Triggers |
|---|---|
| `touchbar-kiro.json` | SessionStart, UserPromptSubmit, PreToolUse, PostToolUse, Stop |
| `touchbar-kiro-permission.json` | PermissionRequest |
| `touchbar-kiro-end.json` | SessionEnd (CLI V3 only) |

They are separate so a Kiro version that does not know one trigger still loads the others. The hooks print nothing and never answer a permission prompt, so Kiro behaves exactly as before.

## Everyday use

- **Start it:** `open "build/Touchbar Kiro.app"`
- **After changing the code:** `./build.sh`, quit from the menu bar icon, open it again
- **Preview an animation:** menu bar icon, then Preview animation
- **Stop it:** menu bar icon, then Quit Touchbar Kiro

## Updating

```bash
git pull
./install.sh
```

## Uninstall

```bash
./install.sh --uninstall
```

## License

MIT. See [LICENSE](LICENSE). The original copyright notice is kept, as the license requires.
