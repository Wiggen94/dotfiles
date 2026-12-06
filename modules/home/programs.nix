# git, ssh, thunderbird, yazi, starship, btop, lazygit, vscode
{
  config,
  pkgs,
  lib,
  hostName,
  ...
}:
let
  # Static Catppuccin Mocha palette (the 12-theme system is gone — omarchy
  # owns theming; yazi/lazygit keep their fixed catppuccin colors).
  colors = {
    base = "#1e1e2e";
    mantle = "#181825";
    crust = "#11111b";
    surface0 = "#313244";
    surface1 = "#45475a";
    surface2 = "#585b70";
    overlay0 = "#6c7086";
    overlay1 = "#7f849c";
    overlay2 = "#9399b2";
    text = "#cdd6f4";
    subtext0 = "#a6adc8";
    subtext1 = "#bac2de";
    lavender = "#b4befe";
    blue = "#89b4fa";
    sapphire = "#74c7ec";
    sky = "#89dceb";
    teal = "#94e2d5";
    green = "#a6e3a1";
    yellow = "#f9e2af";
    peach = "#fab387";
    maroon = "#eba0ac";
    red = "#f38ba8";
    mauve = "#cba6f7";
    pink = "#f5c2e7";
    flamingo = "#f2cdcd";
    rosewater = "#f5e0dc";
    fonts = {
      monospace = "JetBrainsMono Nerd Font";
      sansSerif = "Inter";
      serif = "Noto Serif";
    };
  };
in
{
  # Git configuration
  programs.git = {
    enable = true;
    settings = {
      user = {
        name = "Gjermund Wiggen";
        email = "gjermund.wiggen@sikt.no";
        signingkey = "ssh-rsa AAAAB3NzaC1yc2EAAAADAQABAAABAQDCFErYzeQDyksloDzmjx72vft5FYqiBW87Z7/nY70JSWIAfKz6970jCG1ObCKQ0kPMukY0pKrHJZVHAGOwRYTUtnF+7OAB26On5QNdphoJg1BVtRnNAfyQiV9DhsTzVQsGO/3+DI7EbhaaVNsY4kJEJjXmwu+KKxFAW8DObwpi/sKh5lyXQgNFupR8jork5g6XLAD77U3ZqrQXJfJtkVP0yOd9bUbbprLb0nAzwDLyLhXtSgbAexAN0nloqjU4S8CetiMQB3JWmA/8Uam7mxbOGV+u4yYPgjorlC1u6JOipO/os01MzHfcqrDMztk5kFCJy8mCNUTfu4kQVbVUrlyN";
      };
      gpg = {
        format = "ssh";
        ssh.program = "/run/current-system/sw/bin/op-ssh-sign";
      };
      commit.gpgsign = true;
      # Gitea (git.gjermund.xyz) HTTPS auth. The personal access token comes
      # from the sops secret /run/secrets/gitea_token (modules/secrets.nix) at
      # clone time, so no credential is stored in this repo or in
      # ~/.git-credentials. Scoped to the host: GitHub keeps its gh helper and
      # SSH, and the work hosts keep theirs.
      #
      # This is what lets Paperclip's workspace provider clone private repos
      # from the instance: it runs `git clone` as this user, so it inherits
      # this config. `oauth2` is the username Gitea expects for a token used
      # as an HTTPS password.
      credential."https://git.gjermund.xyz".helper = "!f() { test \"$1\" = get && { echo username=oauth2; echo \"password=$(cat /run/secrets/gitea_token)\"; }; }; f";

      # Keep the two settings that a leftover hand-written ~/.gitconfig used to
      # provide, so deleting that file loses nothing. More importantly it must
      # be gone: HM writes this file (~/.config/git/config) and git reads it
      # FIRST, but ~/.gitconfig is read LAST and wins. That stale file carried
      #
      #     [credential]
      #         helper =
      #         helper = /usr/bin/git-credential-manager
      #
      # and an empty `helper` value RESETS the accumulated helper list. So it
      # wiped the Gitea helper above, then added a GCM binary that does not
      # exist on this system, and git fell through to an interactive
      # "Username for https://git.gjermund.xyz:" / "Password:" prompt on every
      # push — including Paperclip's agent runs, which have no TTY and so just
      # hung or failed. Reproduced 2026-12-06 with `GIT_TRACE=1 git credential
      # fill`: only the GCM helper ran. Deleting ~/.gitconfig makes the helpers
      # below the only ones in play.
      init.defaultBranch = "main";
      credential."https://dev.azure.com".useHttpPath = true;
    };
    # GitHub repos never carry the full name or the work email: any repo with
    # a github.com remote commits as the username and GitHub's no-reply
    # address (13270464 is the account's numeric id). Everything else
    # (GitLab, work) keeps the identity above. Includes are read where they
    # appear, so this only works while nothing later (e.g. a [user] block in
    # ~/.gitconfig, which git reads after this file) overrides it.
    includes =
      map
        (url: {
          condition = "hasconfig:remote.*.url:${url}";
          contents.user = {
            name = "Wiggen94";
            email = "13270464+Wiggen94@users.noreply.github.com";
          };
        })
        [
          "git@github.com:*/**"
          "ssh://git@github.com/**"
          "https://github.com/**"
        ];
  };

  # SSH client configuration
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    settings = {
      # k3s.lan (the trading-firm host) authenticates with the on-disk
      # ~/.ssh/id_ed25519. Pin IdentityAgent none so ssh never touches the
      # 1Password agent for this host — that path pops a desktop approval
      # prompt (and fails outright from headless/agent contexts). entryBefore
      # keeps this ahead of the catch-all "Host *" block.
      "k3s k3s.lan" = lib.hm.dag.entryBefore [ "*" ] {
        HostName = "k3s.lan";
        User = "gjermund";
        IdentityAgent = "none";
        IdentitiesOnly = "yes";
        IdentityFile = "~/.ssh/id_ed25519";
      };
      "*.uninett.no" = {
        ForwardAgent = "yes";
      };
      "*" = {
        User = "gjewig";
        SetEnv = {
          TERM = "xterm-256color";
        };
        # No IdentityAgent override: falls back to SSH_AUTH_SOCK, which is
        # the native ssh-agent (users.nix programs.ssh.startAgent), loaded
        # from the 1Password vault by ssh-key-unlock at session start.
      };
    };
  };

  # OpenSSH refuses store symlinks as config when the store is owned by
  # nobody (this box's /nix/store is nobody:nogroup — "Bad owner or
  # permissions"). HM's symlinked .ssh/config broke all ssh/git after the
  # omarchy migration, so re-materialize it as a real user-owned file after
  # every link generation.
  home.activation.installSshConfig = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    run mkdir -p "$HOME/.ssh"
    run chmod 700 "$HOME/.ssh"
    run install -m 600 ${config.home.file.".ssh/config".source} "$HOME/.ssh/config"
  '';

  programs.thunderbird = {
    enable = true;
    profiles.default = {
      isDefault = true;
    };
  };

  # YAZI - Modern Terminal File Manager
  # ═══════════════════════════════════════════════════════════════════════════
  programs.yazi = {
    enable = true;
    enableZshIntegration = true;
    # Adopt the new default wrapper name ("y" instead of the legacy "yy")
    shellWrapperName = "y";
    settings = {
      manager = {
        show_hidden = false;
        sort_by = "natural";
        sort_dir_first = true;
        linemode = "size";
        show_symlink = true;
      };
      preview = {
        tab_size = 2;
        max_width = 600;
        max_height = 900;
        image_filter = "triangle";
        image_quality = 75;
        sixel_fraction = 15;
        ueberzug_scale = 1;
        ueberzug_offset = [
          0
          0
          0
          0
        ];
      };
      opener = {
        edit = [
          {
            run = ''nvim "$@"'';
            block = true;
            for = "unix";
          }
        ];
        open = [
          {
            run = ''xdg-open "$@"'';
            desc = "Open";
            for = "linux";
          }
        ];
        reveal = [
          {
            run = ''xdg-open "$(dirname "$0")"'';
            desc = "Reveal";
            for = "linux";
          }
        ];
      };
    };
    # Catppuccin Mocha theme for Yazi
    theme = {
      manager = {
        cwd = {
          fg = "${colors.teal}";
        };
        hovered = {
          bg = "${colors.surface0}";
        };
        preview_hovered = {
          underline = true;
        };
        find_keyword = {
          fg = "${colors.yellow}";
          italic = true;
        };
        find_position = {
          fg = "${colors.pink}";
          bg = "reset";
          italic = true;
        };
        marker_selected = {
          fg = "${colors.green}";
          bg = "${colors.green}";
        };
        marker_copied = {
          fg = "${colors.yellow}";
          bg = "${colors.yellow}";
        };
        marker_cut = {
          fg = "${colors.red}";
          bg = "${colors.red}";
        };
        tab_active = {
          fg = "${colors.base}";
          bg = "${colors.mauve}";
        };
        tab_inactive = {
          fg = "${colors.text}";
          bg = "${colors.surface1}";
        };
        tab_width = 1;
        border_symbol = "│";
        border_style = {
          fg = "${colors.surface1}";
        };
      };
      status = {
        separator_open = "";
        separator_close = "";
        separator_style = {
          fg = "${colors.surface1}";
          bg = "${colors.surface1}";
        };
        mode_normal = {
          fg = "${colors.base}";
          bg = "${colors.blue}";
          bold = true;
        };
        mode_select = {
          fg = "${colors.base}";
          bg = "${colors.green}";
          bold = true;
        };
        mode_unset = {
          fg = "${colors.base}";
          bg = "${colors.flamingo}";
          bold = true;
        };
        progress_label = {
          fg = "${colors.text}";
          bold = true;
        };
        progress_normal = {
          fg = "${colors.blue}";
          bg = "${colors.surface1}";
        };
        progress_error = {
          fg = "${colors.red}";
          bg = "${colors.surface1}";
        };
        permissions_t = {
          fg = "${colors.blue}";
        };
        permissions_r = {
          fg = "${colors.yellow}";
        };
        permissions_w = {
          fg = "${colors.red}";
        };
        permissions_x = {
          fg = "${colors.green}";
        };
        permissions_s = {
          fg = "${colors.overlay1}";
        };
      };
      input = {
        border = {
          fg = "${colors.mauve}";
        };
        title = { };
        value = { };
        selected = {
          reversed = true;
        };
      };
      select = {
        border = {
          fg = "${colors.mauve}";
        };
        active = {
          fg = "${colors.pink}";
        };
        inactive = { };
      };
      tasks = {
        border = {
          fg = "${colors.mauve}";
        };
        title = { };
        hovered = {
          underline = true;
        };
      };
      which = {
        mask = {
          bg = "${colors.surface0}";
        };
        cand = {
          fg = "${colors.teal}";
        };
        rest = {
          fg = "${colors.overlay1}";
        };
        desc = {
          fg = "${colors.pink}";
        };
        separator = " ➜ ";
        separator_style = {
          fg = "${colors.surface2}";
        };
      };
      help = {
        on = {
          fg = "${colors.pink}";
        };
        exec = {
          fg = "${colors.teal}";
        };
        desc = {
          fg = "${colors.overlay1}";
        };
        hovered = {
          bg = "${colors.surface0}";
          bold = true;
        };
        footer = {
          fg = "${colors.surface1}";
          bg = "${colors.text}";
        };
      };
      filetype = {
        rules = [
          {
            mime = "image/*";
            fg = "${colors.teal}";
          }
          {
            mime = "video/*";
            fg = "${colors.yellow}";
          }
          {
            mime = "audio/*";
            fg = "${colors.yellow}";
          }
          {
            mime = "application/zip";
            fg = "${colors.pink}";
          }
          {
            mime = "application/gzip";
            fg = "${colors.pink}";
          }
          {
            mime = "application/x-tar";
            fg = "${colors.pink}";
          }
          {
            mime = "application/x-7z-compressed";
            fg = "${colors.pink}";
          }
          {
            mime = "application/x-rar";
            fg = "${colors.pink}";
          }
          {
            mime = "application/pdf";
            fg = "${colors.red}";
          }
          {
            name = "*";
            fg = "${colors.text}";
          }
          {
            name = "*/";
            fg = "${colors.blue}";
          }
        ];
      };
    };
  };

  # ═══════════════════════════════════════════════════════════════════════════
  # STARSHIP - Modern Cross-Shell Prompt
  # ═══════════════════════════════════════════════════════════════════════════
  # omarchy 4 (quattro) no longer themes starship per-theme; its HM module
  # (modules/home-manager/starship.nix) ships a full prompt as one
  # `lib.mkDefault` attrset. We don't set `programs.starship.settings`, so we
  # inherit that prompt verbatim (~/.config/starship.toml). Define settings
  # here to take it over.
  programs.starship = {
    enable = true;
    enableZshIntegration = true;
  };

  # (btop config + theme are owned by omarchy's HM module — see
  # modules/omarchy-hm.nix)

  # lazygit configuration - Catppuccin Mocha theme
  xdg.configFile."lazygit/config.yml".text = ''
    # Catppuccin Mocha theme for lazygit
    # https://github.com/catppuccin/lazygit
    gui:
      nerdFontsVersion: "3"
      theme:
        activeBorderColor:
          - "${colors.blue}"
          - bold
        inactiveBorderColor:
          - "${colors.subtext0}"
        optionsTextColor:
          - "${colors.blue}"
        selectedLineBgColor:
          - "${colors.surface0}"
        cherryPickedCommitBgColor:
          - "${colors.surface1}"
        cherryPickedCommitFgColor:
          - "${colors.blue}"
        unstagedChangesColor:
          - "${colors.red}"
        defaultFgColor:
          - "${colors.text}"
        searchingActiveBorderColor:
          - "${colors.yellow}"
      authorColors:
        "*": "${colors.lavender}"
  '';

  # VSCode configuration with Catppuccin theme
  programs.vscode = {
    enable = true;
    profiles.default = {
      extensions = with pkgs.vscode-extensions; [
        catppuccin.catppuccin-vsc
        catppuccin.catppuccin-vsc-icons
      ];
      userSettings = {
        # Theme
        "workbench.colorTheme" = "Catppuccin Mocha";
        "workbench.iconTheme" = "catppuccin-mocha";

        # Font
        "editor.fontFamily" = "'${colors.fonts.monospace}', 'monospace', monospace";
        "editor.fontSize" = 14;
        "editor.fontLigatures" = true;
        "terminal.integrated.fontFamily" = "'${colors.fonts.monospace}'";
        "terminal.integrated.fontSize" = 14;

        # Editor appearance
        "editor.cursorBlinking" = "smooth";
        "editor.cursorSmoothCaretAnimation" = "on";
        "editor.smoothScrolling" = true;
        "workbench.list.smoothScrolling" = true;
        "terminal.integrated.smoothScrolling" = true;

        # Window
        "window.titleBarStyle" = "custom";
        "window.menuBarVisibility" = "toggle";

        # Catppuccin accent color (mauve)
        "catppuccin.accentColor" = "mauve";
      };
    };
  };
}
