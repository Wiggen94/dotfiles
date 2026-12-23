# Shared startup hook for Codex, Claude Code and wclaude.
# Check index health inside the detached lock so concurrent starts cannot
# queue duplicate builds. Keep the command path stable across Nix upgrades.
{ config, lib, pkgs, ... }:
let
  worker = pkgs.writeShellApplication {
    name = "codegraph-refresh";
    runtimeInputs = [ pkgs.codegraph pkgs.git pkgs.jq pkgs.coreutils ];
    text = ''
      root=$1
      files=$(git -C "$root" ls-files -z | tr -cd '\0' | wc -c)
      if [ "$files" -gt 20000 ]; then
        echo "Skipping $root ($files tracked files)"
      elif [ ! -e "$root/.codegraph/codegraph.db" ]; then
        codegraph init -y "$root"
      elif codegraph status --json "$root" | jq -e '
        .index.reindexRecommended == true and .rebuildInProgress == false
      ' >/dev/null; then
        codegraph index "$root"
      fi
    '';
  };
  autoInit = pkgs.writeShellApplication {
    name = "codegraph-auto-init";
    runtimeInputs = [ pkgs.git pkgs.jq pkgs.util-linux pkgs.coreutils ];
    text = ''
      cwd=$(jq -r '.cwd // empty' 2>/dev/null || true)
      [ -n "$cwd" ] || cwd=$PWD

      root=$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null) || exit 0
      [ "$root" != "$HOME" ] || exit 0
      state="$HOME/.local/state/codegraph-auto-init"
      mkdir -p "$state"
      key=$(printf '%s' "$root" | sha256sum | cut -c1-16)
      setsid -f flock -n "$state/$key.lock" \
        ${worker}/bin/codegraph-refresh "$root" >>"$state/$key.log" 2>&1 </dev/null
    '';
  };
  hook = ".local/bin/codegraph-auto-init";
  instructions = ''
    Prefer Codegraph MCP for exploring code, tracing callers and understanding dependencies.
    Use direct file reads and text search for exact matches or when the index is unavailable or incomplete.
  '';
in
{
  home.file."${hook}".source = "${autoInit}/bin/codegraph-auto-init";
  home.file.".codex/AGENTS.md".text = instructions;
  home.file.".claude/CLAUDE.md".text = instructions;
  home.file.".claude-work/CLAUDE.md".text = instructions;

  home.activation.codegraphAutoInit =
    lib.hm.dag.entryAfter [ "linkGeneration" ] ''
      run ${pkgs.python3}/bin/python3 - ${lib.escapeShellArg "${config.home.homeDirectory}/${hook}"} <<'PYEOF'
      import json, os, sys

      command = sys.argv[1]
      MARK = "codegraph-auto-init"
      entry = {
          "matcher": "startup",
          "hooks": [{"type": "command", "command": command, "timeout": 15}],
      }

      for relative in (".claude/settings.json", ".claude-work/settings.json", ".codex/hooks.json"):
          path = os.path.expanduser("~/" + relative)
          os.makedirs(os.path.dirname(path), exist_ok=True)
          try:
              with open(path) as f:
                  s = json.load(f)
          except FileNotFoundError:
              s = {}
          except json.JSONDecodeError:
              print(f"nix-config: {path} is not valid JSON — codegraph hook not merged")
              continue

          hooks = s.setdefault("hooks", {})
          groups = []
          for group in hooks.get("SessionStart", []):
              keep = [h for h in group.get("hooks", []) if os.path.basename(h.get("command", "")) != MARK]
              if keep or not group.get("hooks"):
                  groups.append({**group, "hooks": keep})
          groups.append(entry)
          if hooks.get("SessionStart") != groups:
              hooks["SessionStart"] = groups
              with open(path, "w") as f:
                  json.dump(s, f, indent=2)
                  f.write("\n")
              print(f"nix-config: codegraph auto-init hook set in {path}")
      PYEOF
    '';
}
