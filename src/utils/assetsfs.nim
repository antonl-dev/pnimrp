# SPDX-License-Identifier: MPL-2.0
# assetsfs.nim - XDG user paths & FHS assets directory resolution

import os

proc getPnimrpCacheDir*(): string =
    ## Returns writable XDG cache directory (~/.cache/pnimrp), creating it if needed.
    let dir = getCacheDir() / "pnimrp"
    if not dirExists(dir):
        try:
            createDir(dir)
        except OSError:
            return getTempDir() / "pnimrp_cache"
    return dir

proc getPnimrpDataDir*(): string =
    ## Returns writable XDG data directory (~/.local/share/pnimrp), creating it if needed.
    let dir = getDataDir() / "pnimrp"
    if not dirExists(dir):
        try:
            createDir(dir)
        except OSError:
            return getAppDir()
    return dir

proc resolveAssetsDir*(): string =
    ## Resolves external assets directory in FHS/XDG priority order.
    let candidates = [
        getDataDir() / "pnimrp" / "assets",
        getAppDir() / "assets",
        getCurrentDir() / "assets",
        "/usr/share/pnimrp/assets"
    ]
    for c in candidates:
        if dirExists(c):
            return c
    return getAppDir() / "assets"

proc getBellAudioPath*(assetsDir: string = ""): string =
    let base = if assetsDir.len > 0: assetsDir else: resolveAssetsDir()
    return base / "config" / "sounds" / "bell.ogg"
