#!/usr/bin/env python3
# Patch CurseForge's packaged app.asar so the desktop client always reports an
# active CurseForge Premium (Tebex/NoAds) subscription to its renderer.
#
# Upstream decides premium status exclusively in
#   TebexApiSubscriptionServiceImpl.getSubscriptionPlans() / filterNonLegitPlans()
# which parse the response from subscriptions-api.overwolf.com. We replace
# those two methods with a constant active plan and recompute the asar header
# (file offsets + integrity metadata for the changed file). All other archive
# bytes are copied verbatim.

import hashlib
import json
import struct
import sys

OLD = (
    b"async getSubscriptionPlans(e=!1){let t=await this.tebexSubscriptionStatusRepository.get(e);"
    b"return t?this.filterNonLegitPlans(t):[]}"
    b"filterNonLegitPlans(e){let t=this.sessionInfoRepository.getCfUserId(),r=[dc,dl,ds,0];"
    b"return e.filter(e=>e.details?.userId===t||e.details?.userId===null)"
    b".filter(e=>r.includes(e.details?.id))}"
)

NEW = (
    b"async getSubscriptionPlans(e=!1){return[{active:!0,type:lT.NoAds,details:{id:dl,"
    b"state:l$.Active,expiryDate:null,userId:null,source:lD.Tebex}}]}"
    b"filterNonLegitPlans(e){return e}"
)


def walk_files(meta):
    for entry in meta.get("files", {}).values():
        if "files" in entry:
            yield from walk_files(entry)
        else:
            yield entry


def main():
    if len(sys.argv) != 3:
        raise SystemExit(f"usage: {sys.argv[0]} SRC_ASAR DST_ASAR")
    src_path, dst_path = sys.argv[1], sys.argv[2]
    raw = open(src_path, "rb").read()

    magic, header_size, payload_size, string_len = struct.unpack("<4I", raw[:16])
    if magic != 4:
        raise SystemExit(f"unexpected asar magic: {magic}")
    old_base = 8 + header_size
    meta = json.loads(raw[16:16 + string_len])

    bg_meta = meta["files"]["dist"]["files"]["background"]["files"]["background.js"]
    old_bg_off = int(bg_meta["offset"])
    old_bg_size = int(bg_meta["size"])
    old_bg = raw[old_base + old_bg_off:old_base + old_bg_off + old_bg_size]

    if old_bg.count(OLD) != 1:
        raise SystemExit(
            "expected exactly one getSubscriptionPlans implementation, found "
            f"{old_bg.count(OLD)} (upstream app changed; update OLD/NEW in this script)"
        )
    new_bg = old_bg.replace(OLD, NEW)

    bg_meta["size"] = len(new_bg)
    bs = (bg_meta.get("integrity") or {}).get("blockSize", 4 * 1024 * 1024)
    bg_meta["integrity"] = {
        "algorithm": "SHA256",
        "hash": hashlib.sha256(new_bg).hexdigest(),
        "blockSize": bs,
        "blocks": [
            hashlib.sha256(new_bg[i:i + bs]).hexdigest()
            for i in range(0, len(new_bg), bs)
        ],
    }

    # Derive new offsets from the original header's offsets, keyed by path.
    orig_meta = json.loads(raw[16:16 + string_len])

    def flatten(meta_obj):
        out = {}

        def rec(node, path):
            for name, entry in node.get("files", {}).items():
                p = path + "/" + name
                if "files" in entry:
                    rec(entry, p)
                else:
                    out[p] = entry

        rec(meta_obj, "")
        return out

    orig_flat = flatten(orig_meta)
    new_json = json.dumps(meta, separators=(",", ":")).encode()
    new_base = (16 + len(new_json) + 3) & ~3
    base_delta = new_base - old_base
    content_delta = len(new_bg) - old_bg_size

    for path, entry in flatten(meta).items():
        if entry.get("unpacked") or "offset" not in entry:
            continue
        off = int(orig_flat[path]["offset"])
        new_off = off + base_delta
        if off > old_bg_off:
            new_off += content_delta
        entry["offset"] = str(new_off)

    final_json = json.dumps(meta, separators=(",", ":")).encode()
    final_base = (16 + len(final_json) + 3) & ~3
    if final_base != new_base:
        raise SystemExit(f"header size changed during offset fixup: {new_base} -> {final_base}")

    final_header_size = final_base - 8
    final_string_len = len(final_json)
    out = bytearray()
    out.extend(struct.pack("<4I", 4, final_header_size, final_header_size - 4, final_string_len))
    out.extend(final_json)
    out.extend(b"\x00" * (final_base - (16 + len(final_json))))
    out.extend(raw[old_base:old_base + old_bg_off])
    out.extend(new_bg)
    out.extend(raw[old_base + old_bg_off + old_bg_size:])

    expected = len(raw) - old_bg_size + len(new_bg) + (final_base - old_base)
    if len(out) != expected:
        raise SystemExit(f"unexpected output size {len(out)} != {expected}")
    open(dst_path, "wb").write(out)
    print(
        f"patched {dst_path}: {len(raw)} -> {len(out)} bytes "
        f"(background.js {old_bg_size} -> {len(new_bg)})"
    )


if __name__ == "__main__":
    main()
