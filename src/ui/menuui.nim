# SPDX-License-Identifier: MPL-2.0
import
    ../audio/mpv/player,

    ../utils/[
      utils,
      jsonutils
    ],
    ../misc/favorites

import
    terminal, random, os,
    strutils

import ../vendor/illwill

when not defined(simple):
    import stationstatus

using str: string

import commonui

proc say*(
    message: string,
    color = fgYellow,
    xOffset = MenuColOffset,
    shouldEcho = true
) =
    if color in {fgBlue, fgGreen}:
        setCursorXPos(xOffset)
        if color == fgGreen and not shouldEcho:
            stdout.styledWrite(fgGreen, message)
        else:
            styledEcho(color, message)
    else:
        styledEcho(color, message)

proc showQuotes*(configDir: string = "") =
    let quotesPath = (if configDir != "": configDir /
            "qoute.json" else: resolveAssetsDir() / "config" / "qoute.json")
    let quotesData = loadQuotes(quotesPath)
    let rand = rand(0 .. quotesData.quotes.high)

    when utils.debug:
        echo "free mem: ", $(getFreeMem() / 1024), " kB"
        echo "total/max mem: ", $(getTotalMem() / 1024), " kB"
        echo "occupied mem: ", $(getOccupiedMem() / 1024), " kB"

    if quotesData.quotes[rand] == "":
        error("no quote found")

    styledEcho(fgCyan, quotesData.quotes[rand], "...")
    setCursorXPos(15)
    styledEcho(fgGreen, "—", quotesData.authors[rand])

    if quotesData.authors[rand] == "":
        error("there can be no quote without an author")
        if rand * 2 != -1:
            error("@ line: " & $(rand * 2) & " in qoute.json")

proc showExitMessage* =
    setCursorPos(0, 15)
    echo ""
    quit(QuitSuccess)

proc drawSeperatorUI*(xpos = -1, sep = '=', offset = 5, color = fgGreen,
        width: int = terminalWidth()) =
    if not xpos == -1:
        setCursorXPos xpos
    say(sep.repeat(width), color, offset)

proc drawHeader*(appState: AppState) =
    ## Draws the application header with decorative lines and emojis.
    updateTermWidth(appState)
    if appState.termWidth < MinTerminalWidth:
        raise newException(UIError, "Terminal width too small.")

    # Draw the top border using the theme's separator color
    drawSeperatorUI(xpos = -1, offset = 0, color = appState.theme.separator,
            width = appState.termWidth)

    # Draw the application title with emojis using the theme's header color
    let title = (
      if appState.terminalSupportsEmoji:
        "       🎧 " & AppName & " 🎧"
    else:
        "          " & AppName
    )
    say(title, appState.theme.header, xOffset = max(0, (appState.termWidth -
            displayWidth(title)) div 2))

    # Draw the bottom border of the header using the theme's separator color
    drawSeperatorUI(xpos = -1, offset = 0, color = appState.theme.separator,
            width = appState.termWidth)

proc formatOptionText(option: string, index, maxColLen, termWidth: int): string =
    var prefix = (
        if index < 9: $(index + 1) & "."
        elif index < MenuChars.len: $MenuChars[index] & "."
        else: "?"
    )
    prefix = " " & prefix
    let truncatedName = truncateName(option, maxColLen - prefix.len, termWidth)
    var dashToSpaced = truncatedName
    if dashToSpaced.find("!") >= 0:
        dashToSpaced = dashToSpaced.replace("!", "")
        if dashToSpaced.len > 0:
            dashToSpaced[0] = dashToSpaced[0].toUpperAscii()
    if dashToSpaced.find("_") >= 0:
        let getVal = dashToSpaced.find("_")
        dashToSpaced = dashToSpaced.replace("_", " ")
        if getVal + 1 < dashToSpaced.len:
            dashToSpaced[getVal + 1] = dashToSpaced[getVal + 1].toUpperAscii()
    result = prefix & dashToSpaced

proc writeMenuOptionStyled(formattedOption: string, selected: bool) =
    if selected and formattedOption.len > 0:
        stdout.styledWrite(fgGreen, styleBright, ">", fgCyan, styleBright, formattedOption[1 ..^ 1])
    else:
        stdout.styledWrite(fgBlue, formattedOption)

proc drawMenuSelectionHighlight*(appState: AppState, options: MenuOptions,
        prevIdx, newIdx: int) =
    if options.len == 0: return
    let (numColumns, maxColumnLengths, spacing) = calculateColumnLayout(options, appState.termWidth)
    let itemsPerColumn = (options.len + numColumns - 1) div numColumns

    for target in [(prevIdx, false), (newIdx, true)]:
        let idx = target[0]
        let isSel = target[1]
        if idx < 0 or idx >= options.len: continue
        let col = idx div itemsPerColumn
        let row = idx mod itemsPerColumn
        var xPos = MenuColOffset
        for i in 0 ..< col:
            xPos += maxColumnLengths[i] + spacing
        let yPos = MenuItemsStartRow + row
        let formattedOption = formatOptionText(options[idx], idx, maxColumnLengths[col], appState.termWidth)
        setCursorPos(xPos, yPos)
        writeMenuOptionStyled(formattedOption, isSel)
    stdout.flushFile()

proc renderMenuOptions(
    appState: AppState,
    options: MenuOptions, numColumns: int, maxColumnLengths: seq[int],
    spacing: int, isHandlingJSON: bool = false, selectedIdx: int = 0
) =
    ## Renders the menu options in a multi-column layout.
    when not defined(simple):
        appState.emojiPositions.setLen(0) # Clear previous positions
    let itemsPerColumn = (options.len + numColumns - 1) div numColumns

    updateTermWidth(appState)

    var currentY = MenuItemsStartRow # Starting Y coordinate (after header and category title)

    for row in 0 ..< itemsPerColumn:
        setCursorXPos(MenuColOffset)
        for col in 0 ..< numColumns:
            let index = row + col * itemsPerColumn
            var extraOverflow = 0
            if index < options.len:
                # Calculate the prefix for the menu option
                var prefix = (
                  if index < 9: $(index + 1) & "." # Use numbers 1-9
                    elif index < MenuChars.len: $MenuChars[index] & "." # Use A-Z
                    else: "?" # Fallback
                )

                when not defined(simple):
                    # Calculate X position for the emoji
                    var emojiX = 0
                    for i in 0 ..< col:
                        emojiX += maxColumnLengths[i] + spacing

                    emojiX += prefix.len + 1 # +1 for the space after the number/letter

          # Add to emojiPositions.  currentY is calculated *before* adding the line.
                    appState.emojiPositions.add((emojiX, currentY))

                let formattedOption = formatOptionText(options[index], index,
                        maxColumnLengths[col], appState.termWidth)
                let padding = maxColumnLengths[col] - formattedOption.len
                writeMenuOptionStyled(formattedOption, index == selectedIdx)

                var usedExtra = 0
                if isHandlingJSON and appState.isFavorite(options[index]):
                    let favBadge = if appState.terminalSupportsEmoji: " ♥" else: " <3"
                    stdout.styledWrite(fgMagenta, favBadge)
                    usedExtra = if appState.terminalSupportsEmoji: 2 else: 3

                let remainingPad = max(0, padding - usedExtra)
                if remainingPad > 0:
                    stdout.write(" ".repeat(remainingPad))
                extraOverflow = max(0, usedExtra - padding)

            else:
                # Add empty space
                stdout.write(" ".repeat(maxColumnLengths[col]))

            # Add spacing between columns
            if col < numColumns - 1:
                stdout.write(" ".repeat(max(1, spacing - extraOverflow)))

        echo ""
        currentY += 1 # Increment Y *after* drawing the line


proc displayMenu*(
    appState: AppState,
    options: MenuOptions,
    showReturnOption = true,
    highlightActive = true,
    isMainMenu = false,
    isPlayerUI = false,
    isHandlingJSON = false,
    selectedIdx: int = 0,
    isFavorites: bool = false
) =
    ## Displays menu options in a formatted multi-column layout.
    updateTermWidth(appState)

    var options = options

    # 1. Initialization (drawHeader occupies MenuHeaderRows)
    var currentY = MenuHeaderRows

    # Draw the "Station Categories" section header
    let categoriesHeader = (
        if appState.terminalSupportsEmoji:
            "         📻 Station Categories 📻"
        else:
            "         \\[o=] Station Categories [o=]/"
    )
    say(categoriesHeader, fgCyan, xOffset = max(0, (appState.termWidth -
            displayWidth(categoriesHeader)) div 2))
    currentY += 1 # Increment after header

    # Draw the separator line
    drawSeperatorUI(xpos = -1, sep = '-', offset = 0,
            width = appState.termWidth)
    currentY += 1 # Increment after separator

    # Calculate column layout and render menu options
    let (numColumns, maxColumnLengths, spacing) = calculateColumnLayout(options,
            appState.termWidth)
    appState.renderMenuOptions(options, numColumns, maxColumnLengths, spacing,
            isHandlingJSON, selectedIdx)

    # 3. Counting Rows (after rendering)
    let itemsPerColumn = (options.len + numColumns - 1) div numColumns
    currentY += itemsPerColumn

    when not defined(simple):
        if isHandlingJSON:
            appState.initDrawMenuEmojis() # Draw yellow emojis *after* rendering text
    echo ""
    currentY += 1 # Increment after the empty line
    # 4. Tracking the Separator's Y
    appState.lastMenuSeparatorY = currentY # Store the Y position *before* drawing, renamed variable
    # Draw the separator line
    drawSeperatorUI(xpos = -1, sep = '-', offset = 0,
            width = appState.termWidth)
    currentY += 1 #increment after second separator

    # Display the footer options
    let footerOptions = getFooterOptions(isMainMenu, isPlayerUI, isFavorites)
    say(footerOptions, fgYellow, xOffset = max(0, (appState.termWidth -
            displayWidth(footerOptions)) div 2))
    currentY += 1

    # Draw the bottom border
    drawSeperatorUI(xpos = -1, offset = 0, width = appState.termWidth)
    currentY += 1 #we are not tracking this, but it's good practice
    appState.toastY = currentY + 1

proc drawMenu*(
    appState: AppState,
    section: string,
    options: string | MenuOptions,
    subsection = "",
    showNowPlaying = true,
    isMainMenu = false,
    isPlayerUI = false,
    isHandlingJSON = false,
    selectedIdx: int = 0,
    isFavorites: bool = false
) =
    ## Draws a complete menu with header and options.
    clear()

    # Draw header
    appState.drawHeader()
    # Display menu options
    when options is string:
        for line in splitLines(options):
            say(line, fgBlue)
    else:
        appState.displayMenu(
          options,
          isMainMenu = isMainMenu,
          isPlayerUI = isPlayerUI,
          isHandlingJSON = isHandlingJSON,
          selectedIdx = selectedIdx,
          isFavorites = (section == "Favorites")
        )

proc showFooter*(
    appState: AppState,
    lineToDraw = 4,
    isMainMenu = false,
    isPlayerUI = false,
    separatorColor = fgGreen,
    footerColor = fgYellow
) =
    ## Displays the footer with dynamic options based on the context.
    updateTermWidth(appState)
    setCursorPos(0, lineToDraw)
    drawSeperatorUI(xpos = -1, '-', offset = 0, color = separatorColor,
            width = appState.termWidth)

    # Add footer with controls at the bottom
    setCursorPos(0, lineToDraw + 1)
    let footerOptions = getFooterOptions(isMainMenu, isPlayerUI)
    say(footerOptions, footerColor, xOffset = (appState.termWidth -
            footerOptions.len) div 2)

    # Draw bottom border
    setCursorPos(0, lineToDraw + 2)
    drawSeperatorUI(xpos = -1, '=', offset = 0, color = separatorColor,
            width = appState.termWidth)

proc drawHeader*(appState: AppState, section: string) =
    ## Draws the application header with the current section.
    updateTermWidth(appState)

    if appState.termWidth < MinTerminalWidth:
        raise newException(UIError, "Terminal width too small")

    # Draw header
    say(AppNameShort & " > " & section, fgGreen)
    drawSeperatorUI(xpos = -1, '-', width = appState.termWidth)

proc showInfoDialog*(appState: AppState, title, content: string) =
    ## Displays a formatted info/notes dialog with consistent theme, borders, and controls.
    let lines = content.strip.splitLines()
    let lineToDraw = max(8, lines.len + 5)
    while true:
        var shouldReturn = false
        appState.drawMenu(
            title,
            content,
            showNowPlaying = false
        )
        appState.showFooter(lineToDraw = lineToDraw, isMainMenu = false)
        appState.toastY = lineToDraw + 3

        while true:
            let k = getKeyWithTimeout(int32.high)
            case k:
            of Key.R, Key.BackSpace, Key.Escape, Key.Enter, Key.Space:
                shouldReturn = true
                break
            of Key.Q, CtrlQ:
                showExitMessage()
            of Key.None:
                continue
            else:
                appState.showInvalidChoice()

        if shouldReturn:
            break

proc showHelp*(appState: AppState) =
    ## Displays instructions on how to use the app.
    const helpContent = """1. Navigation: Arrow keys + Enter, or hotkeys 1-9 / A-M
2. Player controls:
   [P] Pause/Play      [-/+] Adjust Volume
   [E] EQ preset       [B] Switch bitrate
   [L] Like song       [F] Favorite station
   [R] Return to menu  [Q] Quit application
3. Menu shortcuts:
   [U] / [?] Help      [N] Notes (main menu)
   [V] Favorites       [X/Del] Unfavorite (in Favorites)
   [O] Online search   [S] I'm Feeling Lucky
   [Tab] Inline search / filter menu items"""
    appState.showInfoDialog("Help", helpContent)

proc showNotes*(appState: AppState) =
    ## Displays copyright and license notes.
    const notesContent = """PNimRP Copyright (C) 2021–2022, 2024–2026 antonl-dev
This program comes with ABSOLUTELY NO WARRANTY
This is free software, and you are welcome to redistribute
under certain conditions."""
    appState.showInfoDialog("Notes", notesContent)

proc findSearchMatches(items: seq[string], query: string): seq[int] =
    if query.len == 0:
        for i in 0 ..< items.len:
            result.add(i)
        return
    let q = query.toLowerAscii()
    for i in 0 ..< items.len:
        let cleanName = items[i].replace("_", " ").replace("!", "").toLowerAscii()
        if cleanName.startsWith(q):
            result.add(i)
    for i in 0 ..< items.len:
        if i notin result:
            let cleanName = items[i].replace("_", " ").replace("!", "").toLowerAscii()
            if cleanName.contains(q):
                result.add(i)

proc tabSearchMenu*(appState: AppState, items: seq[string], selectedIdx: var int): int =
    ## Interactive inline search prompt triggered by Tab in menu screens.
    ## Moves the menu highlight live as matches change. Returns selected index, or -1 if cancelled.
    if items.len == 0:
        return -1

    let promptY = min(appState.toastY, max(1, terminalHeight() - 1))
    var query = ""
    var matchIdx = 0
    var curHighlighted = selectedIdx

    showCursor()
    defer:
        setCursorPos(0, promptY)
        eraseLine()
        hideCursor()
        stdout.flushFile()

    while true:
        let matches = findSearchMatches(items, query)
        if matchIdx >= matches.len:
            matchIdx = 0

        if matches.len > 0:
            let newHi = matches[matchIdx]
            if newHi != curHighlighted:
                appState.drawMenuSelectionHighlight(items, curHighlighted, newHi)
                curHighlighted = newHi

        setCursorPos(0, promptY)
        eraseLine()
        setCursorXPos(MenuColOffset)
        stdout.styledWrite(fgYellow, "Search: ", fgCyan, query)

        if matches.len > 0:
            let idx = matches[matchIdx]
            let hotkey = (
                if idx < 9: $(idx + 1)
                elif idx < MenuChars.len: $MenuChars[idx]
                else: "?"
            )
            let cleanName = items[idx].replace("_", " ").replace("!", "")
            stdout.styledWrite(fgWhite, " -> ", fgGreen, "[" & hotkey & "] " & cleanName)
            if matches.len > 1:
                stdout.styledWrite(fgYellow, " (" & $(matchIdx + 1) & "/" & $matches.len & ")")
        else:
            stdout.styledWrite(fgRed, " -> No match")

        if appState.termWidth >= 78:
            stdout.styledWrite(fgWhite, "  [Tab:Next Enter:Open Esc:Cancel]")
        stdout.flushFile()

        let k = getKeyWithTimeout(int32.high)
        case k
        of Key.Escape:
            if curHighlighted != selectedIdx:
                appState.drawMenuSelectionHighlight(items, curHighlighted, selectedIdx)
            return -1
        of Key.Enter:
            if matches.len > 0:
                selectedIdx = matches[matchIdx]
                return matches[matchIdx]
        of Key.Tab:
            if matches.len > 0:
                matchIdx = (matchIdx + 1) mod matches.len
        of Key.Backspace:
            if query.len > 0:
                query.setLen(query.len - 1)
                matchIdx = 0
        else:
            if ord(k) >= 32 and ord(k) <= 126:
                query.add(char(ord(k)))
                matchIdx = 0

proc promptOnlineSearch*(appState: AppState): tuple[cancelled: bool, mode: int, query: string] =
    ## Prompts the user for Radio-Browser search mode (Name/Genre/Country) and query on toastY.
    result = (cancelled: true, mode: 0, query: "")
    let promptY = min(appState.toastY, max(1, terminalHeight() - 1))

    defer:
        setCursorPos(0, promptY)
        eraseLine()
        hideCursor()
        stdout.flushFile()

    # Step 1: Pick search mode
    setCursorPos(0, promptY)
    eraseLine()
    setCursorXPos(MenuColOffset)
    stdout.styledWrite(fgYellow, "Online Search: ", fgGreen, "[1] Name  [2] Genre  [3] Country  ", fgWhite, "[Esc:Cancel]")
    stdout.flushFile()

    var chosenMode = -1
    while true:
        let k = getKeyWithTimeout(int32.high)
        case k
        of Key.Escape:
            return
        of Key.One:
            chosenMode = 0
            break
        of Key.Two:
            chosenMode = 1
            break
        of Key.Three:
            chosenMode = 2
            break
        else:
            continue

    # Step 2: Type search term
    let modeLabel = case chosenMode
        of 0: "Station Name"
        of 1: "Genre/Tag"
        else: "Country"
    var query = ""
    showCursor()

    while true:
        setCursorPos(0, promptY)
        eraseLine()
        setCursorXPos(MenuColOffset)
        stdout.styledWrite(fgYellow, modeLabel & ": ", fgCyan, query)
        stdout.styledWrite(fgWhite, "  [Enter:Search Esc:Cancel]")
        stdout.flushFile()

        let k = getKeyWithTimeout(int32.high)
        case k
        of Key.Escape:
            return
        of Key.Enter:
            let trimmed = query.strip()
            if trimmed.len > 0:
                return (cancelled: false, mode: chosenMode, query: trimmed)
            return
        of Key.Backspace:
            if query.len > 0:
                query.setLen(query.len - 1)
        else:
            if ord(k) >= 32 and ord(k) <= 126:
                query.add(char(ord(k)))

proc exit*(ctx: ptr Handle, isPaused: bool) =
    showExitMessage()
    quit(QuitSuccess)

proc spinLoadingSpinnerOnce*(frame: var int, appState: AppState = nil, coord = (
        -1, -1)) =
    const spinner = @["-", "\\", "|", "/"]
    let width = (if appState != nil: appState.termWidth else: terminalWidth())
    if coord == (-1, -1): setCursorPos(width - 3, 2)
    else: setCursorPos(coord[0], coord[1])
    stdout.write("[" & spinner[frame] & "]")
    stdout.flushFile()
    if frame == 3: frame = 0
    else: frame += 1

when isMainModule:
    var spinnerFrame = 0
    while true:
        spinnerFrame.spinLoadingSpinnerOnce()
