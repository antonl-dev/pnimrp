# SPDX-License-Identifier: MPL-2.0
# radiob.nim - Live Radio-Browser API client with mirror discovery, purity scoring & stream grouping

when not defined(simple):
    import
        net, httpclient, uri, json,
        strutils, random, tables, algorithm,
        ../utils/utilstypes

    from ../link/linkbase import normalizeUrl

    type
        SearchMode* = enum
            smName = "name"
            smTag = "tag"
            smCountry = "country"

    const
        FallbackHosts = [
            "de1.api.radio-browser.info",
            "de2.api.radio-browser.info",
            "at1.api.radio-browser.info",
            "fr1.api.radio-browser.info",
            "nl1.api.radio-browser.info",
            "fi1.api.radio-browser.info"
        ]
        UserAgentStr = "pnimrp/0.3.1"
        ExcludeNameKeywords = [
            "christmas", "xmas", "holiday", "noel", "navidad", "weihnacht"
        ]

    let GenreNegativeTags* = {
        "blues_rock": @[
            "death metal", "prog rock", "progressive rock", "metalcore", "hair metal",
            "edm", "techno", "house", "trance", "hip hop", "rap", "eurodance",
            "talk", "news", "luxembourg", "disco", "pop rock", "italiana"
        ],
        "dancehall": @[
            "techno", "trance", "house", "edm", "hypertechno", "eurodance",
            "ambient", "charts", "mashup", "deep house", "heavy metal", "rock",
            "classical", "talk", "news", "peru", "huancayo", "surf"
        ],
        "ambient_drone": @[
            "hard rock", "metal", "techno", "trance", "edm", "hip hop", "dance",
            "pop rock", "punk", "talk", "news"
        ],
        "dub": @[
            "dubstep", "house", "techno", "trance", "pop", "rock", "metal",
            "hair metal", "talk"
        ],
        "roots": @[
            "techno", "house", "edm", "pop", "metal", "talk", "news"
        ],
        "death_black": @[
            "pop", "dance", "edm", "hip hop", "r&b", "country", "reggae", "disco", "talk"
        ],
        "thrash_speed": @[
            "pop", "dance", "edm", "hip hop", "r&b", "country", "reggae", "disco", "talk"
        ],
        "doom_sludge": @[
            "pop", "dance", "edm", "hip hop", "r&b", "country", "synthwave", "disco"
        ],
        "delta_acoustic": @[
            "heavy metal", "hard rock", "techno", "edm", "dance", "synth", "pop"
        ],
        "chicago_electric": @[
            "death metal", "techno", "edm", "dance", "pop", "talk"
        ]
    }.toTable

    proc makeClient(timeoutMs: int = 6000): HttpClient =
        newHttpClient(
            timeout = timeoutMs,
            sslContext = newContext(verifyMode = CVerifyNone),
            userAgent = UserAgentStr
        )

    proc discoverRadioBrowserHost*(): string =
        ## Discovers and verifies a working Radio-Browser API mirror.
        var hosts: seq[string] = @[]
        let client = makeClient(4000)
        defer: client.close()

        try:
            let body = client.getContent("https://all.api.radio-browser.info/json/servers")
            let arr = parseJson(body)
            if arr.kind == JArray:
                for item in arr:
                    let h = item.getOrDefault("name").getStr("").strip()
                    if h.len > 0 and h notin hosts:
                        hosts.add(h)
        except Exception:
            discard

        if hosts.len == 0:
            for h in FallbackHosts:
                hosts.add(h)

        randomize()
        hosts.shuffle()

        for h in hosts:
            try:
                let pingClient = makeClient(3500)
                defer: pingClient.close()
                let resp = pingClient.getContent("https://" & h & "/json/stats")
                if resp.len > 0:
                    return "https://" & h
            except Exception:
                continue

        return "https://" & FallbackHosts[0]

    proc toTitleCaseWords(s: string): string =
        ## Title-cases words separated by spaces or hyphens (for Radio-Browser country queries).
        var words = s.strip().splitWhitespace()
        for wi in 0 ..< words.len:
            var parts = words[wi].split('-')
            for pi in 0 ..< parts.len:
                if parts[pi].len > 0:
                    parts[pi] = toUpperAscii($parts[pi][0]) & toLowerAscii(parts[pi][1 ..^ 1])
            words[wi] = parts.join("-")
        result = words.join(" ")

    proc cleanStationName*(raw: string, maxLen: int = MaxStationNameLength): string =
        ## Normalizes station names, shortens verbose broadcaster prefixes, and enforces maxLen.
        var name = raw.strip().replace("_", " ").replace("!", "").replace("\t", " ").replace("\n", " ")
        while "  " in name:
            name = name.replace("  ", " ")

        for suffix in [
            "[128k]", "(128k)", "[64k]", "(64k)", "[320k]", "(320k)",
            "(AAC)", "[AAC]", "(MP3)", "[MP3]", " - MP3", " - AAC", " 128k", " 320k"
        ]:
            if name.toLowerAscii().endsWith(suffix.toLowerAscii()):
                name = name[0 ..< name.len - suffix.len].strip()

        const prefixes = [
            ("Radio Caprice - ", "radcap "),
            ("Radio Caprice: ", "radcap "),
            ("Radio Caprice ", "radcap "),
            ("181.FM - ", "181.fm "),
            ("181.fm - ", "181.fm "),
            ("Concertzender - ", "CZ "),
            ("Concertzender ", "CZ "),
            ("SomaFM - ", "SomaFM ")
        ]
        for (pfx, rep) in prefixes:
            if name.startsWith(pfx):
                name = rep & name[pfx.len ..^ 1].strip()
                break

        name = name.strip(leading = false, chars = {'-', '|', ':', ',', ' '})
        if name.len > maxLen:
            name = name[0 ..< maxLen].strip()
        if name.endsWith("(") or name.endsWith("["):
            name = name[0 ..^ 2].strip()
        elif "(" in name and ")" notin name:
            name = name.split("(")[0].strip()
        result = name

    proc inferBitrateFromUrl*(name, url: string): int =
        let text = (name & " " & url).toLowerAscii()
        for br in [320, 256, 192, 160, 128, 96, 64, 48, 32]:
            let s = $br
            if (s & "k") in text or ("-" & s & "-") in text or ("_" & s & "_") in text or
               ("_" & s & "k") in text or ("/" & s) in text or ("-" & s & ".") in text or
               ("/" & s & ".") in text:
                return br
        return 0

    proc scorePurity*(item: JsonNode, targetKeywords: seq[string], genreKey: string = ""): float =
        ## Scores a Radio-Browser station for genre purity, penalizing tag-spammers and mismatches.
        let name = item.getOrDefault("name").getStr("").toLowerAscii()
        let rawTags = item.getOrDefault("tags").getStr("").toLowerAscii()
        var tags: seq[string] = @[]
        for t in rawTags.split(','):
            let ts = t.strip()
            if ts.len > 0:
                tags.add(ts)
        let votes = item.getOrDefault("votes").getInt(0)
        let country = item.getOrDefault("countrycode").getStr("").toUpperAscii()

        if genreKey.len > 0 and GenreNegativeTags.hasKey(genreKey):
            for neg in GenreNegativeTags[genreKey]:
                if neg in tags or neg in name:
                    return -999.0

        if tags.len > 20:
            return -500.0

        var score = 0.0
        for kw in targetKeywords:
            if kw in name:
                score += 60.0
                break

        if tags.len > 0:
            for kw in targetKeywords:
                if kw == tags[0]:
                    score += 40.0
                    break
                elif tags.len > 1 and kw == tags[1]:
                    score += 25.0
                    break
                elif kw in tags:
                    score += 15.0
                    break

        if name.startsWith("radcap ") or name.startsWith("radio caprice"):
            score += 50.0

        if genreKey == "dancehall" and country == "JM":
            score += 25.0

        if tags.len > 10:
            score -= float(tags.len - 10) * 3.0

        score += min(float(votes), 50.0) * 0.2
        result = score

    proc searchOnlineStations*(
        mode: SearchMode,
        query: string,
        cachedHost: var string,
        maxResults: int = 20
    ): tuple[names, urls: seq[string], streams: seq[seq[StreamInfo]]] =
        ## Searches Radio-Browser live, filters tag-spam via scorePurity, and groups multi-bitrate streams.
        result = (names: @[], urls: @[], streams: @[])
        var cleanQuery = query.strip()
        if cleanQuery.len == 0:
            return
        if mode == smCountry:
            cleanQuery = toTitleCaseWords(cleanQuery)

        if cachedHost.len == 0:
            cachedHost = discoverRadioBrowserHost()

        let encodedQ = encodeUrl(cleanQuery, usePlus = false)
        let paramName = $mode
        let apiUrl = cachedHost & "/json/stations/search?" &
            paramName & "=" & encodedQ &
            "&limit=100&order=clickcount&reverse=true&hidebroken=true&lastcheckok=1"

        var rawJson = ""
        let client = makeClient(8000)
        try:
            rawJson = client.getContent(apiUrl)
        except Exception:
            cachedHost = discoverRadioBrowserHost()
            let retryUrl = cachedHost & "/json/stations/search?" &
                paramName & "=" & encodedQ &
                "&limit=100&order=clickcount&reverse=true&hidebroken=true&lastcheckok=1"
            try:
                rawJson = client.getContent(retryUrl)
            except Exception:
                client.close()
                return
        client.close()

        var parsed: JsonNode
        try:
            parsed = parseJson(rawJson)
        except Exception:
            return
        if parsed.kind != JArray:
            return

        let normGenreKey = cleanQuery.toLowerAscii().replace(" ", "_")
        let keywords = @[cleanQuery.toLowerAscii()]

        type ScoredItem = tuple[score: float, item: JsonNode]
        var candidates: seq[ScoredItem] = @[]
        for item in parsed:
            if item.kind != JObject: continue
            let rawName = item.getOrDefault("name").getStr("").toLowerAscii()
            var skipSeasonal = false
            for bad in ExcludeNameKeywords:
                if bad in rawName:
                    skipSeasonal = true
                    break
            if skipSeasonal: continue

            let pScore = if mode == smTag: scorePurity(item, keywords, normGenreKey) else: 0.0
            if pScore <= -400.0: continue
            candidates.add((score: pScore, item: item))

        if mode == smTag:
            candidates.sort(proc(a, b: ScoredItem): int = cmp(b.score, a.score))

        var grouped = initOrderedTable[string, seq[StreamInfo]]()
        var seenUrls = initTable[string, bool]()

        for cand in candidates:
            let item = cand.item
            let name = cleanStationName(item.getOrDefault("name").getStr(""))
            if name.len == 0: continue

            var sUrl = item.getOrDefault("url_resolved").getStr("").strip()
            if sUrl.len == 0:
                sUrl = item.getOrDefault("url").getStr("").strip()
            if sUrl.len == 0: continue
            sUrl = normalizeUrl(sUrl)

            let baseUrl = sUrl.split('?')[0]
            if seenUrls.hasKey(baseUrl): continue
            seenUrls[baseUrl] = true

            var bitrate = item.getOrDefault("bitrate").getInt(0)
            if bitrate <= 0:
                bitrate = inferBitrateFromUrl(name, sUrl)
            let info = StreamInfo(url: sUrl, bitrate: bitrate, codec: "", region: "")

            if grouped.hasKey(name):
                grouped[name].add(info)
            elif grouped.len < maxResults:
                grouped[name] = @[info]

        for name, stList in grouped.pairs:
            var sortedList = stList
            sortedList.sort(proc(a, b: StreamInfo): int = cmp(b.bitrate, a.bitrate))
            result.names.add(name)
            result.urls.add(sortedList[0].url)
            result.streams.add(sortedList)
