# sops-nix secrets — decrypted at activation with the age key in ~/.ssh/age-key.txt
#
# Edit secrets with:  sops secrets/secrets.yaml   (from repo root)
#
# Recipients (one age key per host) are listed in ../.sops.yaml. After adding
# a new host's key there, re-wrap the data key:
#   sops updatekeys secrets/secrets.yaml
#
# Imported on every host via flake.nix (alongside inputs.sops-nix.nixosModules.sops).
{ lib, hostName, ... }:

{
  sops = {
    defaultSopsFile = ../secrets/secrets.yaml;
    age.keyFile = "/home/gjermund/.ssh/age-key.txt";

    secrets =
      {
        # 9Router API key — bearer token for the routed default `claude` on
        # every host. modules/home/claude-settings.nix merges it into
        # ~/.claude/settings.json from /run/secrets/9router_api_key at
        # activation. Remote /v1 access to the k3s 9Router instance requires
        # it (only same-host calls skip the check).
        "9router_api_key" = {
          owner = "gjermund";
          group = "users";
          mode = "0400";
        };
        # Taskwarrior sync client id + encryption secret, as a taskrc fragment
        # included by modules/home/taskwarrior.nix. Same on every host.
        taskwarrior_sync = {
          owner = "gjermund";
          group = "users";
          mode = "0400";
        };
        # Gitea personal access token for git.gjermund.xyz, read by the
        # gitea-mcp-auth wrapper (modules/system/nix.nix) so the Gitea MCP
        # server never carries it in .claude.json. Mint it in Gitea:
        # Settings → Applications → Generate New Token (scopes: read/write on
        # repository, issue, and user as needed).
        gitea_token = {
          owner = "gjermund";
          group = "users";
          mode = "0400";
        };
        # Home Assistant long-lived access token for ha.gjermund.xyz, read by
        # the homeassistant-mcp-auth wrapper (modules/system/nix.nix) for the
        # Codex MCP server. Mint it in HA: Profile → Security → Long-lived
        # access tokens. Lives in its own file (encrypted to the public age
        # recipient only, so adding it needed no private key).
        homeassistant_token = {
          sopsFile = ../secrets/homeassistant.yaml;
          owner = "gjermund";
          group = "users";
          mode = "0400";
        };
        # Connect URL of the HA-MCP server (ha_mcp_tools integration, running
        # in-process in HA). The webhook id in it is itself a secret. Copy it
        # from HA: Devices & services → HA-MCP Server → Configure.
        ha_mcp_url = {
          sopsFile = ../secrets/homeassistant.yaml;
          owner = "gjermund";
          group = "users";
          mode = "0400";
        };
      }
      # curitz Zino config at ~/.ritz.tcl — desktop only (needs EduVPN to
      # reach hugin; curitz isn't installed on the laptops).
      // lib.optionalAttrs (hostName == "desktop") {
        ritz_tcl = {
          path = "/home/gjermund/.ritz.tcl";
          owner = "gjermund";
          group = "users";
          mode = "0600";
        };
      };
  };
}
