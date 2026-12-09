# SPDX-License-Identifier: MPL-2.0
# menu.nim

import
    terminal, os,
    strutils, net,
    random


import
    vendor/illwill,
    ui/[
        playerui,
        menuui,
    ],

    utils/[
      utils,
      utilstypes,
      jsonutils
    ],

    audio/[
      audio,
      mpv/player,
      mpv/libmpv
    ],

    misc/favorites

when not defined(simple):
    import
        asyncdispatch, times,
        api/radiob,
        ui/[
          stationstatus,
        ],
        json/[
            statuscache
        ]

proc chooseForMeOrChooseYourself(appState: AppState, itemsLen: int,
        items: seq[string] = @[], paths: seq[string] = @[],
        isJSON: bool = false, timeoutMs: int32 = int32.high): Key =
    if appState.chooseForMe:
        randomize()
        appState.chooseForMe = false # Reset the flag after use

        var rndIdx = 0
        if isJSON and items.len == itemsLen and appState.favorites.len > 0:
            var pool = newSeqOfCap[int](itemsLen * 2)
            for i in 0 ..< itemsLen:
                if i == appState.lastStationIdx and itemsLen > 1:
                    continue
                let url = if i < paths.len: paths[i] else: ""
                let weight = if appState.isFavorite(items[i], url): 3 else: 1
                for _ in 0 ..< weight:
                    pool.add(i)
            rndIdx = if pool.len > 0: pool[rand(pool.len - 1)] else: rand(itemsLen - 1)
        else:
            rndIdx = rand(itemsLen - 1) # Generate random index within bounds
            while rndIdx == appState.lastStationIdx and itemsLen >
                    1: # Ensure it doesn't pick the last station again
                rndIdx = rand(itemsLen - 1)
        appState.lastStationIdx = rndIdx # Update the last station index

    # Convert the random index to a menu key (1-9, A-M)
        if rndIdx < 9:
            result = toKey(ord(Key.One) + rndIdx)
        else:
            result = toKey(ord(Key.A) + rndIdx - 9)
    else:
        return getKeyWithTimeout(timeoutMs)

type
    handleMenuIsHandling = enum
        hmIsHandlingDirectory,
        hmIsHandlingUrl,
        hmIsHandlingJson

func isHandlingJSON(state: handleMenuIsHandling): bool =
    if state == hmIsHandlingJson: true else: false

when not defined(simple):
    template accumulateStationStatusStateFromItemsPaths(
        stations: seq[StationStatus],
        items: seq[string],
        paths: seq[string],
        appState: AppState
    ) =
        for i in 0 ..< items.len:
            stations.add(
                StationStatus(
                    name: items[i],
                    coord: appState.emojiPositions[i], # From ui.nim
                    url: paths[i], # Station URL
                    status: lsChecking # Initial state
                )
            )

template accumulateToSubItemsAndPathsFromLoadCat(
    result: tuple[names: seq[string], paths: seq[string]],
    subItems, subPaths: seq[string]
) =
    for nameOffolder in result[0]:
        subItems.add(nameOffolder)
    for folderPath in result[1]:
        subPaths.add(folderPath)

template keyToChar(key: Key): char = char(int(key))

template toChar(key: Key): char = keyToChar(key)

template ordinalizeKeyForIndx: int =
    if key.toChar() in {'1' .. '9'}:
        ord(key.toChar()) - ord('1')
    else: ord(toLowerAscii(key.toChar())) - ord('a') + 9

template directoryHandlerHM(items: seq[string]) =
    var subItems, subPaths = newSeqOfCap[string](32)

    let result = loadCategories(selectedPath)
    result.accumulateToSubItemsAndPathsFromLoadCat(subItems, subPaths)

    if subItems.len != 0:
        # Navigate to subcategories with isMainMenu = false
        appState.handleMenu(
          items[choosenItem],
          subItems,
          subPaths,
          isMainMenu = false,
          baseDir = selectedPath,
          handleMenuIsHandling = hmIsHandlingDirectory,
        )
    else:
        warn("No station lists available in this category.")

template jsonFileHandlerHM(items: seq[string]) =
    # Handle JSON files (station lists)
    let stations = loadStations(selectedPath)
    if stations.names.len == 0 or stations.urls.len == 0:
        warn("No stations available. Please check the station list.")
    else:
        # Navigate to station list with isMainMenu = false
        appState.handleMenu(
          items[choosenItem],
          stations.names,
          stations.urls,
          stations.streams,
          isMainMenu = false,
          baseDir = baseDir,
          handleMenuIsHandling = hmIsHandlingJson,
        )

when not defined(simple):
    template statusCacheHandlerHM(
        items: seq[string], handleMenuIsHandling: handleMenuIsHandling,
                appState: AppState
    ): Future[void] =
        if isHandlingJSON(handleMenuIsHandling):
            var statuscontext = StatusCache(sectionName: section)

            var stations = newSeqOfCap[StationStatus](32)

            stations.accumulateStationStatusStateFromItemsPaths(items, paths, appState)
            hookCacheResolveAndDisplay(stations, statuscontext, appState)
        else:
            nil

proc handleMenu*(
    appState: AppState,
    section: string,
    items: seq[string],
    paths: seq[string],
    streamsList: seq[seq[StreamInfo]] = @[],
    isMainMenu: bool = false,
    baseDir: string = "",
    handleMenuIsHandling: handleMenuIsHandling,
) =
    ## Handles a generic menu for station selection or main category selection.
    ## Supports both directories and JSON files.
    let resolvedBaseDir = (if baseDir == "": appState.stationsDir else: baseDir)
    var curItems = items
    var curPaths = paths
    var selectedIdx = 0
    while true:
        if curItems.len == 0:
            break
        if selectedIdx >= curItems.len:
            selectedIdx = max(0, curItems.len - 1)
        var returnToParent = false
        clear()
        appState.drawHeader()

        # Display the menu
        appState.drawMenu(
          section,
          curItems,
          isMainMenu = isMainMenu,
          isPlayerUI = false,
          isHandlingJSON = isHandlingJSON(handleMenuIsHandling),
          selectedIdx = selectedIdx,
        ) # Pass isPlayerUI here

        when not defined(simple):
            var pendingStatusFut = curItems.statusCacheHandlerHM(
                    handleMenuIsHandling, appState)
            var spinnerState = 0
            let statusCheckStart = getTime()

        while true:
            try:
                if appState.checkTerminalResize():
                    inc appState.currentMenuGen
                    break

                var keyTimeout: int32 = 250
                when not defined(simple):
                    if pendingStatusFut != nil:
                        if not pendingStatusFut.finished and
                                (getTime() - statusCheckStart).inSeconds < 10:
                            try:
                                if hasPendingOperations():
                                    poll(5)
                            except ValueError, OSError:
                                discard
                            when defined(asynccheckspinner):
                                spinnerState.spinLoadingSpinnerOnce(appState,
                                        (appState.termWidth - MenuSpinnerOffsetX, MenuSpinnerRow))
                            keyTimeout = 50
                        else:
                            setCursorPos(appState.termWidth - MenuSpinnerOffsetX, MenuSpinnerRow)
                            stdout.write("   ")
                            stdout.flushFile()
                            pendingStatusFut = nil

                let key = appState.chooseForMeOrChooseYourself(curItems.len, curItems, curPaths,
                        isHandlingJSON(handleMenuIsHandling), timeoutMs = keyTimeout)
                template activateSelectedItem(choosenItem: int) {.dirty.} =
                    inc appState.currentMenuGen
                    let selectedPath = curPaths[choosenItem]
                    if assetDirExists(selectedPath):
                        directoryHandlerHM(curItems)

                    elif assetFileExists(selectedPath) and selectedPath.endsWith(".json"):
                        jsonFileHandlerHM(curItems)

                    else:
                        # Treat as a station URL and play directly
                        let stStreams = if choosenItem < streamsList.len: streamsList[choosenItem] else: @[]
                        let config = MenuConfig(
                          ctx: appState.audioCtx,
                          currentSection: section,
                          currentSubsection: "",
                          stationName: curItems[choosenItem],
                          stationUrl: selectedPath,
                          streams: stStreams,
                          currentStreamIdx: 0
                        )
                        appState.lastStationIdx = choosenItem
                        appState.playStation(config)

                case key
                of Key.None:
                    continue
                of Key.Tab:
                    let pickedIdx = appState.tabSearchMenu(curItems, selectedIdx)
                    if pickedIdx >= 0 and pickedIdx < curItems.len:
                        let choosenItem = pickedIdx
                        activateSelectedItem(choosenItem)
                        break

                of Key.Enter:
                    if selectedIdx >= 0 and selectedIdx < curItems.len:
                        let choosenItem = selectedIdx
                        activateSelectedItem(choosenItem)
                        break

                of Key.One .. Key.Nine, Key.A .. Key.M:
                    let choosenItem = ordinalizeKeyForIndx()

                    if choosenItem >= 0 and choosenItem < curItems.len:
                        activateSelectedItem(choosenItem)
                        break
                    else:
                        appState.showInvalidChoice()

                of Key.O:
                    when not defined(simple):
                        if isMainMenu:
                            let req = appState.promptOnlineSearch()
                            if not req.cancelled:
                                let row = min(appState.toastY, max(1, terminalHeight() - 1))
                                setCursorPos(0, row)
                                eraseLine()
                                setCursorXPos(MenuColOffset)
                                stdout.styledWrite(fgYellow, "Searching Radio-Browser for '" & req.query & "'...")
                                stdout.flushFile()

                                let sMode = case req.mode
                                    of 0: smName
                                    of 1: smTag
                                    else: smCountry
                                let res = searchOnlineStations(sMode, req.query, appState.radioBrowserHost)
                                setCursorPos(0, row)
                                eraseLine()
                                stdout.flushFile()

                                if res.names.len == 0:
                                    appState.showToast("No stations found for '" & req.query & "'.", fgRed)
                                else:
                                    inc appState.currentMenuGen
                                    appState.handleMenu(
                                      "Online: " & req.query,
                                      res.names,
                                      res.urls,
                                      res.streams,
                                      isMainMenu = false,
                                      baseDir = resolvedBaseDir,
                                      handleMenuIsHandling = hmIsHandlingJson,
                                    )
                                    break
                        else:
                            appState.showInvalidChoice()
                    else:
                        appState.showInvalidChoice()

                of Key.X, Key.Delete:
                    if section == "Favorites" and selectedIdx >= 0 and selectedIdx < curItems.len:
                        if appState.removeFavoriteAt(selectedIdx):
                            curItems.delete(selectedIdx)
                            curPaths.delete(selectedIdx)
                            appState.showToast("Removed from Favorites.", fgYellow, delayMs = 500)
                            if curItems.len == 0:
                                returnToParent = true
                            break
                    else:
                        appState.showInvalidChoice()

                of Key.V:
                    if isMainMenu:
                        if appState.favorites.len == 0:
                            warn("No favorite stations yet! Press [F] while playing.")
                        else:
                            inc appState.currentMenuGen
                            var favNames = newSeqOfCap[string](22)
                            var favUrls = newSeqOfCap[string](22)
                            let limit = min(appState.favorites.len, 22)
                            for i in 0 ..< limit:
                                favNames.add(appState.favorites[i].name)
                                favUrls.add(appState.favorites[i].url)
                            appState.handleMenu(
                              "Favorites",
                              favNames,
                              favUrls,
                              isMainMenu = false,
                              baseDir = resolvedBaseDir,
                              handleMenuIsHandling = hmIsHandlingJson,
                            )
                        break
                    else:
                        appState.showInvalidChoice()

                of Key.N:
                    if isMainMenu: # Only allow Notes in the main menu
                        inc appState.currentMenuGen
                        appState.showNotes()
                        break
                    else:
                        appState.showInvalidChoice()

                of Key.U, Key.QuestionMark, Key.F1:
                    inc appState.currentMenuGen
                    appState.showHelp()
                    break

                of Key.R, Key.BackSpace:
                    if not isMainMenu:
                        inc appState.currentMenuGen
                        returnToParent = true
                        break
                    else:
                        appState.showInvalidChoice()

                of Key.S:
                    appState.chooseForMe = true

                of Key.Q, Key.Escape, CtrlQ:
                    showExitMessage()
                    break

                of Key.Up, Key.Down, Key.Left, Key.Right:
                    if curItems.len > 0:
                        let prevIdx = selectedIdx
                        let (numCols, _, _) = calculateColumnLayout(curItems, appState.termWidth)
                        let perCol = (curItems.len + numCols - 1) div numCols
                        case key
                        of Key.Up:
                            selectedIdx = (selectedIdx - 1 + curItems.len) mod curItems.len
                        of Key.Down:
                            selectedIdx = (selectedIdx + 1) mod curItems.len
                        of Key.Left:
                            if selectedIdx - perCol >= 0:
                                selectedIdx -= perCol
                        of Key.Right:
                            if selectedIdx + perCol < curItems.len:
                                selectedIdx += perCol
                        else:
                            discard
                        if prevIdx != selectedIdx:
                            appState.drawMenuSelectionHighlight(curItems, prevIdx, selectedIdx)

                of Key.Mouse:
                    discard

                else:
                    appState.showInvalidChoice()

            except IndexDefect:
                warn "IndexDefect, did you fill too much stations?"
                break

        if returnToParent:
            break

proc handleMenu*(
    ctx: AudioContext,
    section: string,
    items: seq[string],
    paths: seq[string],
    streamsList: seq[seq[StreamInfo]] = @[],
    isMainMenu: bool = false,
    baseDir: string = getAppDir() / "assets",
    handleMenuIsHandling: handleMenuIsHandling,
) =
    var appState = newAppState()
    appState.audioCtx = ctx
    appState.handleMenu(section, items, paths, streamsList, isMainMenu, baseDir, handleMenuIsHandling)

when not defined(vlc):
    proc handleMenu*(
        ctx: ptr Handle,
        section: string,
        items: seq[string],
        paths: seq[string],
        streamsList: seq[seq[StreamInfo]] = @[],
        isMainMenu: bool = false,
        baseDir: string = getAppDir() / "assets",
        handleMenuIsHandling: handleMenuIsHandling,
    ) =
        var appState = newAppState()
        appState.mpvCtx = ctx
        appState.audioCtx = MpvAudioContext(mpvHandle: ctx)
        appState.handleMenu(section, items, paths, streamsList, isMainMenu, baseDir, handleMenuIsHandling)

proc drawMainMenu*(appState: AppState, baseDir = "") =
    ## Draws and handles the main category menu.
    when not defined(release) or defined(debug):
        const fullscreen = false
    else:
        const fullscreen = true
        ## stack traces are cleared, we dont want fullscreen until not debug
    illwillInit(fullscreen)
    let dir = (if baseDir == "": appState.stationsDir else: baseDir)
    let categories = loadCategories(dir)
    appState.handleMenu(
      "Main",
      categories.names,
      categories.paths,
      isMainMenu = true,
      baseDir = dir,
      handleMenuIsHandling = hmIsHandlingDirectory,
    )

proc drawMainMenu*(ctx: AudioContext, baseDir = getAppDir() / "assets") =
    var appState = newAppState(assetsDir = baseDir, stationsDir = baseDir / "stations")
    appState.audioCtx = ctx
    drawMainMenu(appState, baseDir)

when not defined(vlc):
    proc drawMainMenu*(ctx: ptr Handle, baseDir = getAppDir() / "assets") =
        var appState = newAppState(assetsDir = baseDir, stationsDir = baseDir / "stations")
        appState.mpvCtx = ctx
        appState.audioCtx = MpvAudioContext(mpvHandle: ctx)
        drawMainMenu(appState, baseDir)

export hideCursor, error
