# SPDX-License-Identifier: MPL-2.0
# assetsfs.nim - Dual-mode (disk FHS + compile-time embedded) asset & XDG path layer

import
    os, strutils, tables, sets, algorithm

const isEmbeddedAssets* = defined(embedAssets)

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
    when isEmbeddedAssets:
        return "assets"
    else:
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

when isEmbeddedAssets:
    import macros

    proc normalizeRelAsset(p: string): string =
        result = p.replace("\\", "/")
        while result.startsWith("./"):
            result = result[2 ..^ 1]
        if result.startsWith("assets/"):
            result = result[7 ..^ 1]
        elif result == "assets":
            result = ""
        while result.endsWith("/"):
            result.setLen(result.len - 1)

    macro buildEmbeddedAssets(): untyped =
        let projectRoot = currentSourcePath().parentDir().parentDir().parentDir()
        let assetsRoot = projectRoot / "assets"
        var pairsNode = newNimNode(nnkTableConstr)
        for fullPath in walkDirRec(assetsRoot):
            if fileExists(fullPath):
                let rel = relativePath(fullPath, assetsRoot).replace("\\", "/")
                let content = staticRead(fullPath)
                let pair = newNimNode(nnkExprColonExpr)
                pair.add(newLit(rel))
                pair.add(newLit(content))
                pairsNode.add(pair)
        result = newCall(ident("toTable"), pairsNode)

    const EmbeddedAssetsTable* = buildEmbeddedAssets()

proc assetFileExists*(pathOrRel: string): bool =
    when isEmbeddedAssets:
        let rel = normalizeRelAsset(pathOrRel)
        result = EmbeddedAssetsTable.hasKey(rel)
        if not result:
            result = fileExists(pathOrRel)
    else:
        result = fileExists(pathOrRel)

proc assetDirExists*(pathOrRel: string): bool =
    when isEmbeddedAssets:
        let rel = normalizeRelAsset(pathOrRel)
        if rel.len == 0:
            return EmbeddedAssetsTable.len > 0
        let prefix = rel & "/"
        for k in EmbeddedAssetsTable.keys:
            if k.startsWith(prefix):
                return true
        return dirExists(pathOrRel)
    else:
        result = dirExists(pathOrRel)

proc readAssetFile*(pathOrRel: string): string =
    when isEmbeddedAssets:
        let rel = normalizeRelAsset(pathOrRel)
        if EmbeddedAssetsTable.hasKey(rel):
            return EmbeddedAssetsTable[rel]
        return readFile(pathOrRel)
    else:
        return readFile(pathOrRel)

proc listAssetCategories*(baseDir: string): tuple[names, paths: seq[string]] =
    result = (names: newSeqOfCap[string](32), paths: newSeqOfCap[string](32))
    when isEmbeddedAssets:
        let relBase = normalizeRelAsset(baseDir)
        let prefix = if relBase.len > 0: relBase & "/" else: ""
        var seenDirs = initHashSet[string]()
        var fileKeys: seq[string] = @[]

        for k in EmbeddedAssetsTable.keys:
            if not k.startsWith(prefix):
                continue
            let rest = k[prefix.len ..^ 1]
            let slashIdx = rest.find('/')
            if slashIdx == -1:
                if rest == "qoute.json":
                    continue
                fileKeys.add(rest)
            else:
                let subDir = rest[0 ..< slashIdx]
                when defined(release) or defined(danger):
                    if subDir == "deadStation":
                        continue
                if subDir == "config":
                    continue
                seenDirs.incl(subDir)

        fileKeys.sort()
        for filename in fileKeys:
            let name = filename.changeFileExt("").capitalizeAscii
            result.names.add(name)
            result.paths.add(prefix & filename)

        var dirList: seq[string] = @[]
        for d in seenDirs:
            dirList.add(d)
        dirList.sort()
        for d in dirList:
            result.names.add(d & "/")
            result.paths.add(prefix & d)
    else:
        let nativePath = baseDir / "*".unixToNativePath
        for file in walkFiles(nativePath):
            let filename = file.extractFilename
            if filename == "qoute.json":
                continue
            let name = filename.changeFileExt("").capitalizeAscii
            result.names.add(name)
            result.paths.add(file)

        for dir in walkDirs(nativePath):
            let name = dir.extractFilename & DirSep
            if name == "config/":
                continue
            when defined(release) or defined(danger):
                if name == "deadStation/":
                    continue
            result.names.add(name)
            result.paths.add(dir)

proc getBellAudioPath*(assetsDir: string = ""): string =
    when isEmbeddedAssets:
        let cacheBell = getPnimrpCacheDir() / "bell.ogg"
        if not fileExists(cacheBell) and EmbeddedAssetsTable.hasKey("config/sounds/bell.ogg"):
            try:
                writeFile(cacheBell, EmbeddedAssetsTable["config/sounds/bell.ogg"])
            except IOError:
                discard
        return cacheBell
    else:
        let base = if assetsDir.len > 0: assetsDir else: resolveAssetsDir()
        return base / "config" / "sounds" / "bell.ogg"
