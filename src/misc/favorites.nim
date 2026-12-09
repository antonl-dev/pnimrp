# SPDX-License-Identifier: MPL-2.0
# favorites.nim

import
    os, strutils,
    ../utils/utilstypes

proc getFavoritesPath*(): string =
    let cfgDir = getConfigDir() / "pnimrp"
    if not dirExists(cfgDir):
        try:
            createDir(cfgDir)
        except OSError:
            return getAppDir() / "favorites.txt"
    return cfgDir / "favorites.txt"

proc loadFavorites*(appState: AppState) =
    if appState == nil: return
    appState.favorites.setLen(0)
    let path = getFavoritesPath()
    if not fileExists(path):
        return
    try:
        for line in lines(path):
            let trimmed = line.strip()
            if trimmed.len == 0: continue
            let parts = trimmed.split('\t', maxsplit = 1)
            if parts.len == 2:
                appState.favorites.add(FavoriteStation(
                    name: parts[0].strip(),
                    url: parts[1].strip()
                ))
    except IOError:
        discard

proc saveFavorites*(appState: AppState) =
    if appState == nil: return
    let path = getFavoritesPath()
    try:
        var f = open(path, fmWrite)
        defer: f.close()
        for fav in appState.favorites:
            f.writeLine(fav.name & "\t" & fav.url)
    except IOError:
        discard

proc isFavorite*(appState: AppState, name: string, url: string = ""): bool =
    if appState == nil: return false
    for fav in appState.favorites:
        if url.len > 0 and fav.url == url:
            return true
        if fav.name == name:
            return true
    return false

proc toggleFavorite*(appState: AppState, name, url: string): bool =
    if appState == nil: return false
    for i in 0 ..< appState.favorites.len:
        if (url.len > 0 and appState.favorites[i].url == url) or appState.favorites[i].name == name:
            appState.favorites.delete(i)
            appState.saveFavorites()
            return false
    appState.favorites.add(FavoriteStation(name: name, url: url))
    appState.saveFavorites()
    return true

proc removeFavoriteAt*(appState: AppState, idx: int): bool =
    if appState == nil or idx < 0 or idx >= appState.favorites.len:
        return false
    appState.favorites.delete(idx)
    appState.saveFavorites()
    return true
