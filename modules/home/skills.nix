# Snapshot of desktop's standalone Claude skills. Omarchy and Claude sync
# manage their own entries. Add a skills/<name>/SKILL.md to share a new one.
{ lib, pkgs, ... }:
{
  home.file.".local/share/nix-config/skills".source = ../../skills;

  home.activation.sharedSkills = lib.hm.dag.entryAfter [ "linkGeneration" ] ''
    shared="$HOME/.local/share/nix-config/skills"
    for root in .agents/skills .claude/skills .codex/skills .pi/agent/skills; do
      dir="$HOME/$root"
      run mkdir -p "$dir"

      # Only retire links belonging to this module.
      for link in "$dir"/*; do
        if [[ -L "$link" && "$(readlink "$link")" == "$shared/''${link##*/}" && ! -f "$link/SKILL.md" ]]; then
          run unlink "$link"
        fi
      done

      for src in "$shared"/*; do
        [[ -f "$src/SKILL.md" ]] || continue
        dest="$dir/''${src##*/}"
        if [[ -L "$dest" ]]; then
          # Desktop's Claude links already point through ~/.agents/skills.
          if [[ ! "$dest" -ef "$src" ]]; then
            echo "Keeping existing skill link $dest" >&2
          fi
          continue
        fi
        if [[ -e "$dest" ]]; then
          backup="$HOME/.local/state/nix-config/skill-backups/$root/''${src##*/}"
          if [[ -e "$backup" || -L "$backup" ]] ||
             ! ${pkgs.diffutils}/bin/diff -qr --no-dereference --exclude=__pycache__ --exclude=.coverage "$src" "$dest" >/dev/null; then
            echo "Keeping local skill $dest" >&2
            continue
          fi
          run mkdir -p "$(dirname "$backup")"
          run mv -T "$dest" "$backup"
        fi
        run ln -sT "$src" "$dest"
      done
    done
  '';
}
