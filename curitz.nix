{ pkgs }:

let
  python = pkgs.python312;
  pythonPackages = python.pkgs;

  # zinolib is not in nixpkgs, package it from PyPI
  zinolib = pythonPackages.buildPythonPackage rec {
    pname = "zinolib";
    version = "1.3.4";
    format = "pyproject";

    src = pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/d0/be/d8efee4e06bf41001b86968acfb9d45587dc73d774eb5dad0d37af412d2a/zinolib-1.3.4.tar.gz";
      sha256 = "0gzrdyi4n0z0l187qqs0g2xfql4q54zbcmx2wwfsrny39x7c83mj";
    };

    build-system = [
      pythonPackages.setuptools
      pythonPackages.setuptools-scm
    ];

    dependencies = [
      pythonPackages.pydantic
    ];

    # Tests require network access
    doCheck = false;

    meta = {
      description = "Python library for interfacing with Zino";
      homepage = "https://pypi.org/project/zinolib/";
      license = pkgs.lib.licenses.asl20;
    };
  };

  # Normal curitz, unchanged apart from the terminal-background colour fix.
  curitz = pythonPackages.buildPythonApplication rec {
    pname = "curitz";
    version = "1.0.0";
    format = "pyproject";

    src = pkgs.fetchurl {
      url = "https://files.pythonhosted.org/packages/7d/9b/b7d507fc7d3b717e20915e11080e37c06a25ccb9209912258b8710c87521/curitz-1.0.0.tar.gz";
      sha256 = "0hyqcrdmmk4k75hj1190pzlj7crmzs16h89pi98yd9vz3rn5fmgv";
    };

    build-system = [
      pythonPackages.setuptools
      pythonPackages.setuptools-scm
    ];

    dependencies = [
      zinolib
      pythonPackages.dnspython
    ];

    buildInputs = [ pkgs.ncurses ];

    # Tests require network access
    doCheck = false;

    # Wrap with proper ncurses/terminfo paths
    makeWrapperArgs = [
      "--prefix"
      "TERMINFO_DIRS"
      ":"
      "${pkgs.ncurses}/share/terminfo"
    ];

    # Patch to use terminal's default background color instead of black
    postPatch = ''
      substituteInPlace src/curitz/cli.py \
        --replace-fail "curses.start_color()" "curses.start_color(); curses.use_default_colors()" \
        --replace-fail "curses.COLOR_RED, curses.COLOR_BLACK)" "curses.COLOR_RED, -1)" \
        --replace-fail "curses.COLOR_YELLOW, curses.COLOR_BLACK)" "curses.COLOR_YELLOW, -1)" \
        --replace-fail "curses.COLOR_CYAN, curses.COLOR_BLACK)" "curses.COLOR_CYAN, -1)" \
        --replace-fail "curses.COLOR_GREEN, curses.COLOR_BLACK)" "curses.COLOR_GREEN, -1)"
    '';

    meta = {
      description = "Python ncurses terminal client to Zino";
      homepage = "https://pypi.org/project/curitz/";
      license = pkgs.lib.licenses.asl20;
      mainProgram = "curitz";
    };
  };

  # curitz-ai: the same curitz plus Sikt AI correlation: an 'AI' column grouping related cases, AI status in the
  # header, 'a' = explanation, 'g' = toggle grouping. Read-only (never writes to Zino); talks to
  # https://llm.uninett.no/snapshot with the token in ~/.curitz/correlate.key (no token = off; CURITZ_AI=0 = off).
  # Source of truth + tests: stamnett ai-tools repo, sources/alarm-correlate/curitz_patch/ (copy the files).
  curitz-ai = curitz.overridePythonAttrs (old: {
    pname = "curitz-ai";
    # nixpkgs 0a961f2b runs pythonMetadataCheckHook on buildPythonApplication
    # too (previously modules only), and it checks that importlib.metadata can
    # find a distribution named after `pname`. curitz-ai's wheel metadata is
    # still named "curitz" (upstream pyproject.toml), so the check only
    # misfires for the renamed copy.
    dontCheckPythonMetadata = true;
    patches = [ ./pkgs/curitz-ai/cli-ai-1.0.0.patch ];
    postPatch = ''
      cp ${./pkgs/curitz-ai/correlate.py} src/curitz/correlate.py
    '' + old.postPatch;
    # Renamed before the fixup phase wraps it, so the two packages do not collide in PATH.
    postInstall = (old.postInstall or "") + ''
      mv $out/bin/curitz $out/bin/curitz-ai
    '';
    meta = old.meta // { mainProgram = "curitz-ai"; };
  });

in
# Both commands: `curitz` (normal) and `curitz-ai`.
pkgs.symlinkJoin {
  name = "curitz-1.0.0";
  paths = [ curitz curitz-ai ];
  passthru = { inherit curitz curitz-ai; };
  meta = curitz.meta;
}
