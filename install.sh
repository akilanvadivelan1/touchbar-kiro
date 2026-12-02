#!/bin/sh
# Builds Touchbar Kiro, installs the Kiro hooks, and (optionally) starts it at login.
#   ./install.sh            build + hooks + launch
#   ./install.sh --login    also start Touchbar Kiro automatically when you log in
#   ./install.sh --uninstall
set -e
cd "$(dirname "$0")"
ROOT="$HOME/.kiro/touchbar"
HOOKS="$HOME/.kiro/hooks"
AGENT="$HOME/Library/LaunchAgents/com.touchbarkiro.app.plist"

if [ "$1" = "--uninstall" ]; then
  rm -f "$HOOKS/touchbar-kiro.json" "$HOOKS/touchbar-kiro-permission.json" "$HOOKS/touchbar-kiro-end.json"
  launchctl unload "$AGENT" 2>/dev/null || true
  rm -f "$AGENT"; pkill -x TouchbarKiro || true
  rm -rf "$ROOT"
  echo "Touchbar Kiro removed."
  exit 0
fi

./build.sh
mkdir -p "$ROOT" "$HOOKS"
cp hooks/kiro-hook.sh "$ROOT/kiro-hook.sh"
chmod +x "$ROOT/kiro-hook.sh"

# One file per group, so an older Kiro that doesn't know a trigger skips only that file.
# Global hooks (~/.kiro/hooks) run in every workspace, in both the Kiro IDE and the Kiro CLI.
hook() { # name trigger state
  printf '    {\n      "name": "Touchbar Kiro: %s",\n      "trigger": "%s",\n      "action": { "type": "command", "command": "\\"$HOME/.kiro/touchbar/kiro-hook.sh\\" %s" },\n      "timeout": 5\n    }' "$1" "$2" "$3"
}
{
  printf '{\n  "version": "v1",\n  "hooks": [\n'
  hook "session start" SessionStart idle; printf ',\n'
  hook "prompt" UserPromptSubmit prompt; printf ',\n'
  hook "before tool" PreToolUse tool; printf ',\n'
  hook "after tool" PostToolUse tooldone; printf ',\n'
  hook "stop" Stop done; printf '\n'
  printf '  ]\n}\n'
} > "$HOOKS/touchbar-kiro.json"
{ printf '{\n  "version": "v1",\n  "hooks": [\n'; hook "needs permission" PermissionRequest waiting; printf '\n  ]\n}\n'; } > "$HOOKS/touchbar-kiro-permission.json"
{ printf '{\n  "version": "v1",\n  "hooks": [\n'; hook "session end" SessionEnd end; printf '\n  ]\n}\n'; } > "$HOOKS/touchbar-kiro-end.json"
for f in "$HOOKS"/touchbar-kiro*.json; do
  python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$f"
done
echo "Hooks installed in $HOOKS"

if [ "$1" = "--login" ]; then
  mkdir -p "$HOME/Library/LaunchAgents"
  cat > "$AGENT" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>com.touchbarkiro.app</string>
  <key>ProgramArguments</key><array><string>$(pwd)/build/Touchbar Kiro.app/Contents/MacOS/TouchbarKiro</string></array>
  <key>RunAtLoad</key><true/>
</dict></plist>
PLIST
  launchctl unload "$AGENT" 2>/dev/null || true
  launchctl load "$AGENT"
  echo "Touchbar Kiro will start at login."
fi

pkill -x TouchbarKiro 2>/dev/null || true
sleep 0.5
open "build/Touchbar Kiro.app"
echo "Touchbar Kiro is running. Look at your Touch Bar."
