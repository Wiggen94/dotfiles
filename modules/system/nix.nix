# Nix settings, binary caches, overlays, nix-ld, comma, nh
{
  config,
  pkgs,
  lib,
  inputs,
  hostName,
  ...
}:
{
  nixpkgs.config.allowUnfree = true;

  # Enable flakes and binary caches
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    warn-dirty = false;
    # i5-14600K: 14 cores/20 threads — 5 jobs × 4 cores saturates all 20 threads.
    # Drop max-jobs to 4 if the desktop stutters or zram fills during big rebuilds.
    # (Not binary caches: `substituters`/`trusted-public-keys` are set further
    # down — keep them in one place so the lists stay diffable.)
    max-jobs = 5;
    cores = 4;
    # Binary caches for faster builds.
    # cache.nixos.org is not listed here: nixpkgs already adds it (both the
    # cache and its trusted key) from nixos/modules/config/nix.nix, so
    # restating it here only produced a duplicate key entry.
    substituters = [
      "https://nix-community.cachix.org"
      "https://hyprland.cachix.org"
      # numtide's niks3 cache. Not a Cachix cache, so it needs its own trusted
      # key below rather than a *.cachix.org one. Worth it because it is one of
      # the few public caches carrying unfree packages: measured against this
      # host's closure it serves 32 of the 657 paths absent from
      # cache.nixos.org — 2.85 GiB, including vscode (961 MiB) and slack
      # (338 MiB), which no other public cache has.
      "https://cache.numtide.com"
      "https://wiggen.cachix.org"
      # claude-desktop + its trimmed qemu-cowork/libpipewire (inputs.claude-desktop).
      # Only hits while that input does not follow our nixpkgs.
      "https://danielbodart.cachix.org"
    ];
    trusted-public-keys = [
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "hyprland.cachix.org-1:a7pgxzMz7+chwVL3/pzj6jIBMioiJM7ypFP8PwtkuGc="
      "niks3.numtide.com-1:DTx8wZduET09hRmMtKdQDxNNthLQETkc/yaX7M4qK0g="
      "wiggen.cachix.org-1:swMeQ3URE6+t+anpCoDKsSPCVQfVPJOqVcwS0jDcaQY="
      "danielbodart.cachix.org-1:751qv4GxLFJCThWMEw1WL6kUqY0DpF6oqPqsLKnnEwU="
    ];
  };

  # Custom overlays
  nixpkgs.overlays = [
    # Claude Code from dedicated overlay (updates independently of nixpkgs)
    inputs.claude-code-overlay.overlays.default

    # EDMarketConnector overlay to add SQLAlchemy for Pioneer/ExploData/BioScan plugins
    (final: prev: {
      edmarketconnector = prev.edmarketconnector.overrideAttrs (
        oldAttrs:
        let
          pythonEnv = prev.python3.buildEnv.override {
            extraLibs = with prev.python3.pkgs; [
              tkinter
              requests
              pillow
              watchdog
              semantic-version
              psutil
              tomli-w
              sqlalchemy # For Pioneer/ExploData/BioScan plugins
            ];
          };
        in
        {
          installPhase = ''
            runHook preInstall
            mkdir -p $out/bin $out/share/applications $out/share/icons/hicolor/512x512/apps
            makeWrapper ${pythonEnv}/bin/python $out/bin/edmarketconnector \
              --add-flags "$src/EDMarketConnector.py"
            ln -s $src/io.edcd.EDMarketConnector.png $out/share/icons/hicolor/512x512/apps/
            ln -s $src/io.edcd.EDMarketConnector.desktop $out/share/applications/
            runHook postInstall
          '';
        }
      );
    })

    # mattermost-desktop 6.3.x bundles the @koromix/koffi FFI module, whose
    # prebuilt .node dlopen()s libstdc++.so.6 at startup. The nixpkgs wrapper
    # doesn't put a C++ stdlib on the loader path, so the app dies immediately
    # with "libstdc++.so.6: cannot open shared object file". Re-wrap the binary
    # with LD_LIBRARY_PATH pointing at gcc-lib (symlinkJoin, so no rebuild from
    # source).
    (final: prev: {
      mattermost-desktop = prev.symlinkJoin {
        name = "mattermost-desktop-${prev.mattermost-desktop.version}";
        paths = [ prev.mattermost-desktop ];
        nativeBuildInputs = [ prev.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/mattermost-desktop \
            --prefix LD_LIBRARY_PATH : ${prev.lib.makeLibraryPath [ prev.stdenv.cc.cc.lib ]}

          # The bundled .desktop file hardcodes Exec= to the unwrapped store
          # path, so launching from the app menu bypasses the wrapper above and
          # dies on libstdc++. Replace the symlink with a copy pointing at the
          # wrapped binary.
          for f in $out/share/applications/*.desktop; do
            rm "$f"
            substitute ${prev.mattermost-desktop}/share/applications/$(basename "$f") "$f" \
              --replace-fail ${prev.mattermost-desktop}/bin/mattermost-desktop $out/bin/mattermost-desktop
          done
        '';
        inherit (prev.mattermost-desktop) meta;
      };
    })

    # winbox4 ships upstream's prebuilt binary with Qt6 linked statically, so
    # the only platform plugin compiled in is xcb — under Wayland it dies with
    # "no Qt platform plugin could be initialized". Adding pkgs.qt6.qtwayland
    # can't help (a static Qt won't load a foreign plugin build), so pin it to
    # XWayland. The .desktop file's Exec is the bare name "WinBox", so app-menu
    # launches resolve through PATH to this wrapper too.
    (final: prev: {
      winbox4 = prev.symlinkJoin {
        name = "winbox4-${prev.winbox4.version}";
        paths = [ prev.winbox4 ];
        nativeBuildInputs = [ prev.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/WinBox --set QT_QPA_PLATFORM xcb
        '';
        inherit (prev.winbox4) meta;
      };
    })

    # 9Router web-search MCP server (pkgs/9router-search-mcp). Overlaid (not just
    # added to environment.systemPackages) so `pkgs.nine-router-search-mcp`
    # resolves in the Home Manager side too, where the declarative MCP server
    # config (modules/home/claude-mcp.nix) needs its absolute store path.
    # Replaces the built-in WebSearch tool, which cannot work here (see the
    # script's docstring / modules/home/claude-settings.nix).
    (final: prev: {
      nine-router-search-mcp = final.callPackage ../../pkgs/9router-search-mcp { };
    })

    # Chrome DevTools MCP server (pkgs/chrome-devtools-mcp). Overlaid for the
    # same reason as 9router-search-mcp above: modules/home/claude-mcp.nix
    # points at it by absolute store path. Gives the agent console, network,
    # performance traces and real screenshots over CDP — the web-development
    # tooling, as opposed to a crawler's page extraction.
    (final: prev: {
      chrome-devtools-mcp = final.callPackage ../../pkgs/chrome-devtools-mcp { };
    })

    # teams-for-linux caps the call popout (its Document PiP "Call Monitor")
    # at 800x600 via maxWidth/maxHeight. Hyprland's no_max_size rule
    # (modules/home/_common.nix) lets it tile, but Electron still clamps its
    # own content, leaving the tile mostly empty. Lift the cap in app.asar.
    # The replacements are byte-for-byte the same length, so the asar header's
    # file offsets stay valid; the grep fails the build if upstream moves them.
    (final: prev: {
      teams-for-linux = prev.teams-for-linux.overrideAttrs (old: {
        postFixup = (old.postFixup or "") + ''
          asar=$out/share/teams-for-linux/app.asar
          grep -aq 'const PIP_MAX_WIDTH = 800;' "$asar"
          grep -aq 'const PIP_MAX_HEIGHT = 600;' "$asar"
          sed -i \
            -e 's/const PIP_MAX_WIDTH = 800;/const PIP_MAX_WIDTH = 1e5;/' \
            -e 's/const PIP_MAX_HEIGHT = 600;/const PIP_MAX_HEIGHT = 1e5;/' \
            "$asar"
        '';

        # Upstream's doInstallCheck runs versionCheckHook, which executes the
        # app to read its version. Electron's SUID sandbox helper is mode 555
        # in the store (it cannot be setuid there), so it needs user
        # namespaces — and GitHub's build sandbox denies them, aborting with
        # "SUID sandbox helper binary was found, but is not configured
        # correctly". The same drv builds fine locally, and nixpkgs' own build
        # substitutes from cache.nixos.org, so this is the runner's kernel
        # policy, not the derivation.
        #
        # versionCheckKeepEnvironment whitelists this one variable into the
        # check's `--ignore-environment` subprocess, so the sandbox is relaxed
        # only for `--version` (which prints and exits). makeWrapper copies no
        # env into the wrapper, so the installed app keeps its sandbox.
        env.ELECTRON_DISABLE_SANDBOX = "1";
        versionCheckKeepEnvironment = "ELECTRON_DISABLE_SANDBOX";
      });
    })

    # discord 1.0.171 ships Discord's new host updater, which only loads the
    # Nix-provided modules when build_info.json sets disableUpdater +
    # localModulesRoot. Without them it dies at launch with "Cannot find module
    # 'discord_desktop_core'" (exit 0, no window). Fixed upstream in
    # NixOS/nixpkgs#596428 (merged 2026-12-02); drop this overlay once
    # nixos-unstable carries it — i.e. once build_info.json in the unwrapped
    # package already contains localModulesRoot.
    (final: prev: {
      discord = prev.discord.override {
        unwrappedDiscord = prev.discord.unwrappedDiscord.overrideAttrs (old: {
          nativeBuildInputs = (old.nativeBuildInputs or [ ]) ++ [ final.jq ];
          postInstall = (old.postInstall or "") + ''
            for app in $out/opt/*/; do
              jq --arg root "''${app}modules" \
                '. + { disableUpdater: true, localModulesRoot: $root }' \
                "$app/resources/build_info.json" > build_info.json
              install -m444 build_info.json "$app/resources/build_info.json"
            done
          '';
        });
      };
    })

    # Paperclip MCP server (pkgs/paperclip-mcp). Overlaid for the same reason
    # as 9router-search-mcp above: modules/home/claude-mcp.nix points at it by
    # absolute store path.
    #
    # The official npm package needs PAPERCLIP_API_URL + PAPERCLIP_API_KEY in
    # its environment. The key is a board API token minted by
    # `paperclipai token board create`; it lives in
    # ~/.local/state/paperclip/api-token rather than in .claude.json, so a
    # hand-edited config file never carries the credential. The wrapper only
    # exports it when the file exists; if it is missing, pass through anyway
    # and let the server print its own "Missing PAPERCLIP_API_KEY" error,
    # which is clearer than a wrapper error.
    (final: prev: {
      paperclip-mcp = prev.writeShellScriptBin "paperclip-mcp" ''
        #!/usr/bin/env bash
        set -euo pipefail

        export PAPERCLIP_API_URL="''${PAPERCLIP_API_URL:-http://127.0.0.1:3100}"
        tokenFile="''${PAPERCLIP_API_TOKEN_FILE:-$HOME/.local/state/paperclip/api-token}"
        if [ -z "''${PAPERCLIP_API_KEY:-}" ] && [ -s "$tokenFile" ]; then
          export PAPERCLIP_API_KEY="$(tr -d '\n' < "$tokenFile")"
        fi

        exec ${final.paperclip-mcp-unwrapped}/bin/paperclip-mcp "$@"
      '';
    })

    # The unwrapped package build (pkgs/paperclip-mcp), kept under its own name
    # so the wrapper above can exec it without recursing on itself.
    (final: prev: {
      paperclip-mcp-unwrapped = final.callPackage ../../pkgs/paperclip-mcp { };
    })

    # HA-MCP (homeassistant-ai/ha-mcp), running in-process in Home Assistant
    # via the ha_mcp_tools integration, bridged to stdio by mcp-proxy so any
    # stdio-only client can use it. The connect URL is
    # https://ha.gjermund.xyz/api/webhook/<id>. The webhook id is a secret,
    # so the URL comes from the sops secret /run/secrets/ha_mcp_url. The
    # integration runs in `ha_auth` mode, so the request also needs an HA
    # bearer token, read from /run/secrets/homeassistant_token. The token goes
    # in API_ACCESS_TOKEN, which mcp-proxy turns into `Authorization: Bearer`,
    # so it stays off the command line. The URL can't: mcp-proxy only takes it
    # as an argument. That is acceptable, because the webhook id alone is
    # useless without the token. A missing secret fails loudly here, which is
    # clearer than an empty URL.
    (final: prev: {
      ha-mcp-auth = prev.writeShellScriptBin "ha-mcp-auth" ''
        set -euo pipefail

        tokenFile="''${HOMEASSISTANT_TOKEN_FILE:-/run/secrets/homeassistant_token}"
        urlFile="''${HA_MCP_URL_FILE:-/run/secrets/ha_mcp_url}"
        if [ -z "''${API_ACCESS_TOKEN:-}" ] && [ -s "$tokenFile" ]; then
          export API_ACCESS_TOKEN="$(tr -d '\n' < "$tokenFile")"
        fi
        url="''${HA_MCP_URL:-$(tr -d '\n' < "$urlFile")}"

        exec ${prev.mcp-proxy}/bin/mcp-proxy --transport streamablehttp "$url" "$@"
      '';
    })

    # Gitea MCP server for the self-hosted instance (git.gjermund.xyz),
    # wrapped so the personal access token comes from the sops secret
    # /run/secrets/gitea_token (modules/secrets.nix) instead of sitting in
    # .claude.json. Same wrapper pattern as github-mcp-server-auth below.
    #
    # gitea-mcp-server reads GITEA_ACCESS_TOKEN or GITEA_ACCESS_TOKEN_FILE. We
    # use the file form: the sops secret already is a file, so nothing has to
    # be read into the environment of a long-lived process. If the secret is
    # missing, run unauthenticated — the server then only sees public repos,
    # which is clearer than a wrapper error.
    (final: prev: {
      gitea-mcp-auth = prev.writeShellScriptBin "gitea-mcp-auth" ''
        #!/usr/bin/env bash
        set -euo pipefail

        tokenFile="''${GITEA_TOKEN_FILE:-/run/secrets/gitea_token}"
        if [ -z "''${GITEA_ACCESS_TOKEN:-}" ] && [ -s "$tokenFile" ]; then
          export GITEA_ACCESS_TOKEN_FILE="$tokenFile"
        fi

        exec ${prev.gitea-mcp-server}/bin/gitea-mcp "$@"
      '';
    })

    # GitHub MCP server wrapped so the auth token is injected as the env var it
    # requires, instead of sitting in plaintext in .claude.json. Overlaid for the
    # same reason as the servers above: the Home Manager side
    # (modules/home/claude-mcp.nix) references the wrapper by store path.
    #
    # The server has no --token flag and does not read gh's config, so a wrapper
    # is the only way to keep the token out of a file the user edits. The token
    # comes from `gh auth token`, i.e. gh's own credential store (`gh auth
    # login`), so there is no separate secret to manage or duplicate — if you
    # are logged into gh, the MCP server is authenticated.
    #
    # If gh has no token, pass through to the server anyway: it fails with its
    # own "authentication required" message, which is clearer than a wrapper
    # error and keeps a hand-supplied GITHUB_PERSONAL_ACCESS_TOKEN working.
    (final: prev: {
      github-mcp-server-auth = prev.writeShellScriptBin "github-mcp-server-auth" ''
        #!/usr/bin/env bash
        set -euo pipefail

        if [ -z "''${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ]; then
          token="$(${prev.gh}/bin/gh auth token 2>/dev/null || true)"
          [ -n "$token" ] && export GITHUB_PERSONAL_ACCESS_TOKEN="$token"
        fi

        exec ${prev.github-mcp-server}/bin/github-mcp-server "$@"
      '';
    })

    # python jsonpath-ng >= 1.15.0 has a wall-clock timing test that fails on
    # slow shared runners (CI 2026-12-30: "4x the text took 8.1x as long",
    # assertion ratio < 8). It pulled curitz -> zinolib -> pydantic ->
    # jsonschema -> jsonpath-ng into the closure, and the 3.12 build was not
    # in any binary cache. Skip the flaky timing test for python3.12 only,
    # which is the interpreter curitz uses (curitz.nix). Scoped to 3.12 on
    # purpose: the 3.14 build was already in cache.nixos.org, and touching it
    # would change its hash and cascade a rebuild through lief -> nodejs ->
    # typescript-language-server -> nixvim.
    (final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pythonFinal: pythonPrev: {
          jsonpath-ng =
            if pythonFinal.isPy312 && prev.lib.versionAtLeast pythonPrev.jsonpath-ng.version "1.15.0" then
              pythonPrev.jsonpath-ng.overridePythonAttrs (old: {
                disabledTests = (old.disabledTests or [ ]) ++ [
                  "test_definition_failure_time_is_linear_to_length"
                ];
              })
            else
              pythonPrev.jsonpath-ng;
        })
      ];
    })

    # taskwarrior3 fails to build with cargo 1.100 (nixpkgs 0a961f2b,
    # 2026-12-29): `cargo install` resolves against the vendored
    # cxxbridge-cmd's own Cargo.lock, which pins deps the vendor dir doesn't
    # have. Upstream fix is NixOS/nixpkgs#608888 (merged to master
    # 2026-12-30), not yet in nixos-unstable. Carry it here until it is;
    # guarded so it is a no-op on cargo < 1.100 (the old lock, 1.99.1) and
    # once upstream's postPatch already removes the lockfile.
    (final: prev: {
      taskwarrior3 =
        if
          prev.lib.versionAtLeast prev.cargo.version "1.100"
          && !(prev.lib.hasInfix "cxxbridge-cmd" (prev.taskwarrior3.postPatch or ""))
        then
          prev.taskwarrior3.overrideAttrs (old: {
            postPatch = (old.postPatch or "") + ''
              rm -f "$cargoDepsCopy"/source-registry-0/cxxbridge-cmd-*/Cargo.lock
            '';
          })
        else
          prev.taskwarrior3;
    })

    # fastmcp 3.4.7's test_storage_data_structure snapshot lacks the
    # `issuer: None` field that mcp 1.30.0 adds (nixpkgs 0a961f2b bumped
    # python3.14-mcp 1.29.0 -> 1.30.0 while fastmcp stayed 3.4.7). Upstream
    # fix is the fastmcp 3.4.7 -> 3.4.18 bump (NixOS/nixpkgs#609134, merged
    # to master 2026-12-30), whose disabledTests includes
    # "test_storage_data_structure"; not yet in nixos-unstable. Disable the
    # test here until unstable catches up. Guarded so it is a no-op once
    # upstream already disables it (or fastmcp moves past 3.4.7).
    (final: prev: {
      pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
        (pythonFinal: pythonPrev: {
          fastmcp =
            if
              pythonFinal.isPy314
              && pythonPrev.fastmcp.version == "3.4.7"
              && prev.lib.versionAtLeast (pythonPrev.mcp_1.version or "0") "1.30.0"
              && !(prev.lib.elem "test_storage_data_structure" (pythonPrev.fastmcp.disabledTests or [ ]))
            then
              pythonPrev.fastmcp.overridePythonAttrs (old: {
                disabledTests = (old.disabledTests or [ ]) ++ [
                  "test_storage_data_structure"
                ];
              })
            else
              pythonPrev.fastmcp;
        })
      ];
    })
  ];

  # Periodic nix store optimization (hardlinks identical files)
  nix.optimise.automatic = true;

  # NH - Nix Helper with automatic cleanup
  programs.nh = {
    enable = true;
    clean = {
      enable = true;
      dates = "weekly";
      extraArgs = "--keep 3 --keep-since 3d";
    };
  };

  # Comma - run any program without installing it (e.g., ", cowsay hello")
  programs.nix-index-database.comma.enable = true;
  programs.command-not-found.enable = false; # Replaced by nix-index

  # AppImage support - allows running AppImages directly
  programs.appimage = {
    enable = true;
    binfmt = true;
  };

  # nix-ld - allows running unpatched dynamic binaries (needed for BOINC, etc.)
  programs.nix-ld.enable = true;
  programs.nix-ld.libraries = with pkgs; [
    # Standard libraries for most binaries
    stdenv.cc.cc.lib
    zlib
    glib
    # CUDA support for BOINC GPU tasks
    cudaPackages.cuda_cudart
    cudaPackages.libcublas
    cudaPackages.libcufft
    # Electron app support (EDHM-UI, etc.)
    nss
    nspr
    alsa-lib
    cups
    libdrm
    mesa
    libgbm
    libxkbcommon
    # Phantom (Waydroid keymapper) dlopen()s Wayland, Xcursor and the EGL
    # dispatcher at runtime. nix-ld's ld.so honours NIX_LD_LIBRARY_PATH for
    # DT_NEEDED, but dlopen() searches only LD_LIBRARY_PATH/ld.so.cache, and
    # NixOS has no ld.so.cache. Missing wayland => "NoWaylandLib" and no
    # cursor overlay; missing glvnd => EGL finds no config, so the overlay's
    # winit window fails with NoGlutinConfigs. X11 comes from libx11 below.
    wayland
    libxcursor
    libglvnd
    gtk3
    pango
    cairo
    gdk-pixbuf
    at-spi2-atk
    at-spi2-core
    dbus
    expat
    libxcb
    libx11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libxshmfence
  ];
}
