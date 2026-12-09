# SPDX-License-Identifier: MPL-2.0
# radiob.nim - Live Radio-Browser API client with mirror discovery & stream grouping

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
        UserAgentStr = "pnimrp/0.3"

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

    proc cleanStationName(raw: string): string =
        result = raw.strip().replace("_", " ").replace("!", "").replace("\t", " ").replace("\n", " ")
        while "  " in result:
            result = result.replace("  ", " ")
        if result.len > MaxStationNameLength:
            result = result[0 ..< MaxStationNameLength].strip()

    proc searchOnlineStations*(
        mode: SearchMode,
        query: string,
        cachedHost: var string,
        maxResults: int = 20
    ): tuple[names, urls: seq[string], streams: seq[seq[StreamInfo]]] =
        ## Searches Radio-Browser live, filters tag-spam, and groups multi-bitrate streams.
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
            # Mirror might have gone stale; rediscover once and retry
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

        var grouped = initOrderedTable[string, seq[StreamInfo]]()
        var seenUrls = initTable[string, bool]()

        for item in parsed:
            if item.kind != JObject: continue
            let rawName = item.getOrDefault("name").getStr("")
            let name = cleanStationName(rawName)
            if name.len == 0: continue

            if mode == smTag:
                let tags = item.getOrDefault("tags").getStr("")
                if tags.len > 0 and tags.split(',').len > 16:
                    continue

            var sUrl = item.getOrDefault("url_resolved").getStr("").strip()
            if sUrl.len == 0:
                sUrl = item.getOrDefault("url").getStr("").strip()
            if sUrl.len == 0: continue
            sUrl = normalizeUrl(sUrl)

            let baseUrl = sUrl.split('?')[0]
            if seenUrls.hasKey(baseUrl): continue
            seenUrls[baseUrl] = true

            let bitrate = item.getOrDefault("bitrate").getInt(0)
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
