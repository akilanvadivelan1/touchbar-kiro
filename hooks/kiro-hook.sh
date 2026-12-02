#!/bin/sh
# Touchbar Kiro hook: records what each Kiro session is doing (IDE and CLI).
# Usage (from Kiro hooks): kiro-hook.sh idle|prompt|tool|tooldone|waiting|done|end
#   idle      SessionStart
#   prompt    UserPromptSubmit
#   tool      PreToolUse
#   tooldone  PostToolUse
#   waiting   PermissionRequest
#   done      Stop
#   end       SessionEnd
# Writes ~/.kiro/touchbar/sessions/<session_id> as: state since workStart updated toolCalls tool
# Must stay silent on stdout: output from SessionStart and UserPromptSubmit hooks is added to
# the agent's context, and any output from PermissionRequest must be a decision (we never give one).
# It runs before every tool call, so it keeps to a few cheap steps.

arg="$1"
root="$HOME/.kiro/touchbar"
dir="$root/sessions"
meta="$root/meta"
mkdir -p "$dir" "$meta" 2>/dev/null

input=$(cat)
field() {
  v=$(printf '%s' "$input" | plutil -extract "$1" raw -o - - 2>/dev/null) || v=""
  case "$v" in *"Could not extract"*) v="" ;; esac
  printf '%s' "$v"
}

sid=$(field session_id | tr -cd 'A-Za-z0-9_-')
[ -z "$sid" ] && sid=default
f="$dir/$sid"

if [ "$arg" = "end" ]; then
  rm -f "$f" "$meta/$sid"
  exit 0
fi

tool=""
case "$arg" in tool|tooldone|waiting) tool=$(field tool_name | tr -cd 'A-Za-z0-9_.@/-') ;; esac

# Remember where this session runs (lines: cwd, host app bundle id, ancestor pids, project, branch).
# The app host is worked out once per session. Project and branch are read on session start and
# on each prompt, because this runs inside Kiro or the terminal, which already have access to the
# folder; the app reading it could bring up a macOS permission prompt.
m="$meta/$sid"
if [ ! -f "$m" ] || [ "$arg" = "idle" ] || [ "$arg" = "prompt" ]; then
  cwd=$(field cwd)
  app=""; chain=""
  if [ -f "$m" ]; then
    app=$(sed -n 2p "$m"); chain=$(sed -n 3p "$m")
  fi
  if [ -z "$chain" ]; then
    app=$(printf '%s' "${__CFBundleIdentifier:-}" | tr -cd 'A-Za-z0-9._-')
    p=$PPID; i=0
    while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null && [ $i -lt 15 ]; do
      chain="$chain $p"
      p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
      i=$((i + 1))
    done
    chain=${chain# }
  fi
  project=${cwd##*/}; branch=""
  if [ -n "$cwd" ]; then
    { read -r top; read -r common; read -r ref; } <<GIT
$(unset GIT_DIR GIT_WORK_TREE; git -C "$cwd" rev-parse --show-toplevel --git-common-dir --symbolic-full-name HEAD 2>/dev/null)
GIT
    case "$top" in /*) project=${top##*/} ;; esac
    case "$common" in /*/.git) common=${common%/.git}; project=${common##*/} ;; esac   # worktree: name the main repository
    case "$ref" in refs/heads/*) branch=${ref#refs/heads/} ;; esac                     # otherwise not on a branch
  fi
  printf '%s\n%s\n%s\n%s\n%s\n' "$cwd" "$app" "$chain" "$project" "$branch" > "$m.tmp" && mv -f "$m.tmp" "$m"
fi

now=$(date +%s)
pstate=""; psince=$now; pwork=$now; ptools=0
if [ -f "$f" ]; then
  read -r pstate psince pwork _updated ptools _rest < "$f"
fi
case "$ptools" in ''|*[!0-9]*) ptools=0 ;; esac

state=$arg
since=$now; work=$now; tools=$ptools
active=""
if [ "$pstate" = "working" ] || [ "$pstate" = "waiting" ]; then active=1; fi

case "$arg" in
  prompt|tool|tooldone)
    state=working
    if [ -n "$active" ]; then work=$pwork; else tools=0; fi          # a new turn starts the clock and the count over
    [ "$pstate" = "working" ] && since=$psince
    [ "$arg" = "tool" ] && tools=$((tools + 1))
    ;;
  waiting|done)
    if [ -n "$active" ]; then work=$pwork; fi
    [ "$pstate" = "$state" ] && since=$psince
    ;;
  idle)
    work=$now; tools=0
    ;;
esac

printf '%s %s %s %s %s %s\n' "$state" "$since" "$work" "$now" "$tools" "$tool" > "$f.tmp" && mv -f "$f.tmp" "$f"
exit 0
