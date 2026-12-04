# Build-time patch for omarchy's bin/omarchy-network-wifi (used by the
# omarchy-bin-shadow in modules/omarchy-hm.nix). See the comment there.
# Usage: python3 omarchy-network-wifi-eduroam.py <path-to-omarchy-network-wifi>
import sys

path = sys.argv[1]
text = open(path).read()


def rep(old, new):
    global text
    if text.count(old) != 1:
        sys.exit("omarchy-network-wifi eduroam patch: anchor not found: " + old.splitlines()[0])
    text = text.replace(old, new)


rep('''    validate_secret("802-1x.password", password)
    con_uuid = str(uuid_mod.uuid4())
''', '''    validate_secret("802-1x.password", password)
    eduroam = ssid == "eduroam"  # nix-config: eduroam patch
    if eduroam:
        listing = run_cmd(["nmcli", "-t", "-f", "UUID,TYPE", "connection", "show"], check=True).stdout
        for line in listing.splitlines():
            existing, _, ctype = line.partition(":")
            if ctype != "802-11-wireless":
                continue
            meta = run_cmd(
                ["nmcli", "-e", "no", "-g", "802-1x.eap,802-11-wireless.ssid", "connection", "show", "uuid", existing],
                check=True,
            ).stdout.splitlines()
            if len(meta) >= 2 and meta[0].strip() == "ttls" and meta[1].strip() == ssid:
                run_cmd(["nmcli", "connection", "modify", "uuid", existing, "802-1x.identity", identity], check=True)
                nm_set_secret_via_edit(existing, "802-1x.password", password)
                run_cmd(
                    ["nmcli", "--wait", "28", "connection", "up", "uuid", existing, "ifname", target_iface],
                    check=True,
                    timeout=30,
                )
                return
    con_uuid = str(uuid_mod.uuid4())
''')

rep('''        "802-1x.eap",
        "peap",
        "802-1x.phase2-auth",
        "mschapv2",
''', '''        "802-1x.eap",
        *(
            ["ttls", "802-1x.phase2-auth", "pap", "802-1x.ca-cert", "/etc/eduroam-ca.pem"]
            if eduroam
            else ["peap", "802-1x.phase2-auth", "mschapv2"]
        ),
''')

open(path, "w").write(text)
