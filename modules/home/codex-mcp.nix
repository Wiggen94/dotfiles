# Declarative project instructions and MCP servers for the Codex CLI (~/.codex/config.toml).
#
# Codex itself is installed via npm (~/.npm-global, see
# modules/system/packages.nix), not Nix.
#
# Same reasoning as claude-mcp.nix: config.toml is Codex's own file — it
# writes projects, hooks.state, notices and feature flags into it — so a
# home.file would clobber that. The activation merges the project instruction settings and
# `[mcp_servers.<name>]` tables declared in `codexMcpServers`, with tomlkit so
# comments and formatting survive.
#
# Removal is real: the names written last generation are recorded in
# ~/.local/state/nix-config/codex-mcp.json, and a name dropped from
# `codexMcpServers` is deleted on the next activation. Servers added by hand
# (or via `codex mcp add`) are never touched.
{ config, lib, pkgs, ... }:
let
  cfg = config.codexMcpServers;

  python = pkgs.python3.withPackages (ps: [ ps.tomlkit ]);

  serversJson = builtins.toJSON (
    lib.mapAttrs (
      _: s:
      { inherit (s) command args; }
      // lib.optionalAttrs (s.env != { }) { inherit (s) env; }
    ) cfg
  );

  merge = pkgs.writeText "codex-mcp-merge.py" ''
    import json, os, sys, tempfile
    import tomlkit

    config_path, state_path = map(os.path.abspath, sys.argv[1:3])
    servers = json.loads(sys.argv[3])

    try:
        with open(state_path) as f:
            previous = set(json.load(f))
    except (FileNotFoundError, ValueError):
        previous = set()

    try:
        with open(config_path) as f:
            doc = tomlkit.parse(f.read())
    except FileNotFoundError:
        doc = tomlkit.document()

    # Codex uses the fallback only when no AGENTS file wins in that directory.
    doc["project_doc_fallback_filenames"] = ["CLAUDE.md"]
    doc["project_doc_max_bytes"] = 128 * 1024

    tables = doc.get("mcp_servers")
    if tables is None:
        tables = tomlkit.table(is_super_table=True)
        doc["mcp_servers"] = tables

    for name in previous - servers.keys():
        tables.pop(name, None)
    for name, spec in servers.items():
        tables[name] = spec

    os.makedirs(os.path.dirname(config_path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(config_path))
    with os.fdopen(fd, "w") as f:
        f.write(tomlkit.dumps(doc))
    os.replace(tmp, config_path)

    os.makedirs(os.path.dirname(state_path), exist_ok=True)
    with open(state_path, "w") as f:
        json.dump(sorted(servers), f)
  '';
in
{
  options.codexMcpServers = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          command = lib.mkOption {
            type = lib.types.str;
            description = "Executable to launch (stdio). Use an absolute store path.";
          };
          args = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
          };
          env = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = { };
          };
        };
      }
    );
    default = { };
    description = "MCP servers merged into ~/.codex/config.toml at activation.";
  };

  config = {
    # HA-MCP (ha_mcp_tools integration, in-process in Home Assistant), 77
    # tools: entities, automations, dashboards, areas, logs. The wrapper
    # (modules/system/nix.nix) reads the connect URL and the token from sops,
    # so no credential lands in config.toml. One entry only: ha-mcp's docs warn
    # that two entries for the same server in one client cause hangs.
    codexMcpServers.ha-mcp = {
      command = "${pkgs.ha-mcp-auth}/bin/ha-mcp-auth";
    };

    home.activation.codexMcpServers = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run ${python}/bin/python3 ${merge} \
        "$HOME/.codex/config.toml" \
        "$HOME/.local/state/nix-config/codex-mcp.json" \
        ${lib.escapeShellArg serversJson}
    '';
  };
}
