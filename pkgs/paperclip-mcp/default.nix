# MCP server for Paperclip (github.com/paperclipai/paperclip), the official
# `@paperclipai/mcp-server` package published on npm.
#
# Unlike the built-in `/mcp/paperclip` endpoint — which needs an HTTPS public
# URL and therefore is NOT mounted on a `local_trusted` loopback instance (the
# route 404s there) — this stdio server talks to the local Paperclip REST API
# with a board API key. That is the only assistant-MCP path that works against
# a plain local install.
#
# Built from the npm TARBALL (which already ships compiled `dist/`) plus a
# lockfile of its runtime dependencies, so `npm ci` is pinned and offline. The
# lockfile next to this file is regenerated with
#   npm install --package-lock-only
# against the package.json in this directory; refresh `npmDepsHash` with
#   nix run nixpkgs#prefetch-npm-deps -- package-lock.json
#
# The key itself is NOT baked in: modules/system/nix.nix wraps this binary so
# it reads `~/.local/state/paperclip/api-token` and exports
# PAPERCLIP_API_KEY, keeping the credential out of .claude.json.
{
  lib,
  buildNpmPackage,
  fetchurl,
  runCommand,
  nodejs,
  makeWrapper,
}:

buildNpmPackage (finalAttrs: {
  pname = "paperclip-mcp";
  version = "2026.1202.0";

  # fetchNpmDeps reads its lockfile out of `src`, and the published tarball has
  # none, so the source here is the tarball with our lockfile dropped next to
  # it. (A `postUnpack` copy runs too late — npmDeps is computed from `src` at
  # eval time.)
  src = runCommand "paperclip-mcp-${finalAttrs.version}-src" { } ''
    mkdir -p $out
    tar xzf ${finalAttrs.tarball} --strip-components=1 -C $out
    cp ${./package-lock.json} $out/package-lock.json
  '';

  tarball = fetchurl {
    url = "https://registry.npmjs.org/@paperclipai/mcp-server/-/mcp-server-${finalAttrs.version}.tgz";
    hash = "sha256-a8XyxWYRf5uORgNum4i/lLF5WCZDUHNJtuLiSEGFrzc=";
  };

  # The tarball already ships compiled dist/ JS; npmBuild would only run tsc,
  # which is a devDependency and not installed.
  dontNpmBuild = true;
  npmDepsHash = "sha256-x0KqBdhABGc6qtKO5lnEDU5X+4z0KAizJ+uLyjaY5Rc=";

  nativeBuildInputs = [ makeWrapper ];

  installPhase = ''
    runHook preInstall

    mkdir -p $out/share/paperclip-mcp
    cp -r dist node_modules package.json $out/share/paperclip-mcp/

    mkdir -p $out/bin
    # Absolute node: Claude Code spawns MCP servers itself, so the binary must
    # not depend on the login shell's PATH.
    makeWrapper ${lib.getExe nodejs} $out/bin/paperclip-mcp \
      --add-flags "$out/share/paperclip-mcp/dist/stdio.js"

    runHook postInstall
  '';

  meta = {
    description = "Model Context Protocol server for Paperclip (official npm package)";
    homepage = "https://github.com/paperclipai/paperclip";
    license = lib.licenses.mit;
    mainProgram = "paperclip-mcp";
    platforms = lib.platforms.linux;
  };
})
