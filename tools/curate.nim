# SPDX-License-Identifier: MPL-2.0
# tools/curate.nim - Pure Nim catalog auditor, cleaner, and Radio-Browser search CLI

import
    os, json, strutils, unicode, tables, algorithm, parseopt,
    ../src/api/radiob,
    ../src/utils/utilstypes

proc resolveStationsDir(customDir: string): string =
    if customDir.len > 0:
        return customDir
    if dirExists("assets" / "stations"):
        return "assets" / "stations"
    let appStations = getAppDir().parentDir() / "assets" / "stations"
    if dirExists(appStations):
        return appStations
    return "assets" / "stations"

proc auditCatalog(stationsDir: string): bool =
    echo ""
    echo "======================================================="
    echo " Catalog Audit: ", stationsDir
    echo "======================================================="

    var totalFiles = 0
    var totalStations = 0
    var jsonErrors: seq[string] = @[]
    var countViolations: seq[string] = @[]
    var nameViolations: seq[string] = @[]
    var genreCounts = initOrderedTable[string, int]()

    var files: seq[string] = @[]
    for path in walkDirRec(stationsDir):
        if path.endsWith(".json"):
            files.add(path)
    files.sort()

    for path in files:
        let rel = relativePath(path, stationsDir).replace("\\", "/")
        if rel.startsWith("deadStation"):
            continue
        inc totalFiles
        let parts = rel.split('/')
        let genre = if parts.len > 1: parts[0] else: "root"

        try:
            let data = parseJson(readFile(path))
            let stations = data.getOrDefault("stations")
            if stations.isNil or stations.kind != JObject:
                jsonErrors.add(rel & " (missing 'stations' object)")
                continue

            let nCount = stations.len
            totalStations += nCount
            genreCounts[genre] = genreCounts.getOrDefault(genre, 0) + nCount

            if nCount > 22:
                countViolations.add(rel & " (" & $nCount & " stations > 22)")

            for name, _ in stations.pairs:
                if name.runeLen > MaxStationNameLength:
                    nameViolations.add(rel & ": '" & name & "' (" & $name.runeLen & " chars)")
        except Exception as e:
            jsonErrors.add(rel & " (" & e.msg & ")")

    echo ""
    echo "Audit Summary:"
    echo "  Total JSON files:    ", totalFiles
    echo "  Total Live stations: ", totalStations
    echo ""
    echo "Genre Breakdown:"
    var genres: seq[string] = @[]
    for k in genreCounts.keys:
        genres.add(k)
    genres.sort()
    for g in genres:
        echo "  - ", g.alignLeft(16), ": ", genreCounts[g], " stations"

    echo ""
    echo "Validation Results:"
    if jsonErrors.len == 0:
        echo "  [PASS] 0 JSON syntax errors"
    else:
        echo "  [FAIL] ", jsonErrors.len, " JSON errors:"
        for e in jsonErrors: echo "    - ", e

    if countViolations.len == 0:
        echo "  [PASS] 0 station count violations (all <= 22 stations)"
    else:
        echo "  [FAIL] ", countViolations.len, " count violations:"
        for v in countViolations: echo "    - ", v

    if nameViolations.len == 0:
        echo "  [PASS] 0 station name length violations (all <= ", MaxStationNameLength, " chars)"
    else:
        echo "  [FAIL] ", nameViolations.len, " name length violations:"
        for v in nameViolations: echo "    - ", v

    echo ""
    result = jsonErrors.len == 0 and countViolations.len == 0 and nameViolations.len == 0

proc cleanCatalog(stationsDir: string) =
    var totalCleaned = 0
    var multiCount = 0
    var singleCount = 0

    var files: seq[string] = @[]
    for path in walkDirRec(stationsDir):
        if path.endsWith(".json"):
            files.add(path)
    files.sort()

    for path in files:
        let rel = relativePath(path, stationsDir).replace("\\", "/")
        if rel.startsWith("deadStation"):
            continue
        try:
            let data = parseJson(readFile(path))
            let stations = data.getOrDefault("stations")
            if stations.isNil or stations.kind != JObject:
                continue

            var cleaned = newJObject()
            for name, val in stations.pairs:
                if val.kind == JObject:
                    let defUrl = val.getOrDefault("default").getStr("")
                    let streams = val.getOrDefault("streams")
                    var bitrateMap = initTable[int, string]()
                    var seenBaseUrls: seq[string] = @[]
                    var fallbackUrl = defUrl

                    if not streams.isNil and streams.kind == JArray:
                        for s in streams:
                            var fullUrl = ""
                            var br = 0
                            if s.kind == JObject:
                                fullUrl = s.getOrDefault("url").getStr("").strip()
                                br = s.getOrDefault("bitrate").getInt(0)
                            elif s.kind == JString:
                                fullUrl = s.getStr("").strip()
                            if fullUrl.len == 0: continue
                            if fallbackUrl.len == 0:
                                fallbackUrl = fullUrl

                            let baseUrl = fullUrl.split('?')[0]
                            if baseUrl in seenBaseUrls: continue
                            seenBaseUrls.add(baseUrl)

                            if br <= 0:
                                br = inferBitrateFromUrl(name, fullUrl)
                            if br > 0 and not bitrateMap.hasKey(br):
                                bitrateMap[br] = fullUrl

                    if bitrateMap.len >= 2:
                        var bitrates: seq[int] = @[]
                        for b in bitrateMap.keys:
                            bitrates.add(b)
                        bitrates.sort(SortOrder.Descending)
                        var streamArr = newJArray()
                        for b in bitrates:
                            streamArr.add(%*{"url": bitrateMap[b], "bitrate": b})
                        cleaned[name] = %*{
                            "default": bitrateMap[bitrates[0]],
                            "streams": streamArr
                        }
                        inc multiCount
                    elif bitrateMap.len == 1:
                        for _, u in bitrateMap.pairs:
                            cleaned[name] = %u
                            break
                        inc singleCount
                    else:
                        cleaned[name] = %fallbackUrl
                        inc singleCount
                else:
                    cleaned[name] = val
                    inc singleCount

            let outRoot = %*{"stations": cleaned}
            writeFile(path, outRoot.pretty(indent = 2) & "\n")
            inc totalCleaned
        except Exception as e:
            echo "  [WARN] Skipped ", rel, ": ", e.msg

    echo "  [OK] Cleaned ", totalCleaned, " JSON files."
    echo "  [OK] Multi-bitrate stations: ", multiCount
    echo "  [OK] Single-stream stations: ", singleCount

proc searchCmd(query: string) =
    var host = ""
    let res = searchOnlineStations(smTag, query, host)
    echo "Host: ", host
    echo "Found ", res.names.len, " pure matches for '", query, "':"
    for i in 0 ..< res.names.len:
        let br = if res.streams[i].len > 0 and res.streams[i][0].bitrate > 0:
            $res.streams[i][0].bitrate & "k"
        else:
            "?"
        echo "  ", (i + 1), ". ", res.names[i].alignLeft(24), " [", br, "] ", res.urls[i]

proc showUsage() =
    echo """pnimrp Nim Catalog Tool
Usage:
  nim c -r -d:ssl tools/curate.nim --audit [--dir <path>]
  nim c -r -d:ssl tools/curate.nim --clean [--dir <path>]
  nim c -r -d:ssl tools/curate.nim --search "<query>"
"""

when isMainModule:
    var customDir = ""
    var doAudit = false
    var doClean = false
    var searchQuery = ""

    var p = initOptParser()
    while true:
        p.next()
        case p.kind
        of cmdEnd: break
        of cmdShortOption, cmdLongOption:
            case p.key
            of "a", "audit": doAudit = true
            of "c", "clean": doClean = true
            of "d", "dir": customDir = p.val
            of "s", "search": searchQuery = p.val
            of "h", "help":
                showUsage()
                quit(QuitSuccess)
            else: discard
        of cmdArgument:
            if searchQuery.len == 0 and not doAudit and not doClean:
                searchQuery = p.key

    let stationsDir = resolveStationsDir(customDir)
    if doAudit:
        let ok = auditCatalog(stationsDir)
        quit(if ok: QuitSuccess else: QuitFailure)
    elif doClean:
        cleanCatalog(stationsDir)
    elif searchQuery.len > 0:
        searchCmd(searchQuery)
    else:
        showUsage()
