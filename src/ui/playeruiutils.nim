import
    menuui,
    commonui,
    strutils,
    ../utils/utils,
    ../utils/utilstypes,
    ../audio/equalizer,
    tables

import
    terminal

proc drawHeaderPlayerUI*(appState: AppState, section: string, isFav: bool = false) =
    ## Draws the header section of the player UI.

    # Draw header if section is provided
    if section.len > 0:
        setCursorPos(0, RowHeader)
        eraseLine()
        setCursorXPos(5)
        stdout.styledWrite(fgYellow, AppNameShort & " > " & section)
        if isFav:
            let badge = if appState != nil and appState.terminalSupportsEmoji: " ♥" else: " <3"
            stdout.styledWrite(fgMagenta, badge)
        stdout.flushFile()

proc formatStreamBadge*(stream: StreamInfo, idx: int = 0, total: int = 0): string =
    if stream.bitrate > 0:
        if total > 1:
            result = $stream.bitrate & "k (" & $(idx + 1) & "/" & $total & ")"
        else:
            result = $stream.bitrate & "k"
    elif total > 1:
        result = "Stream " & $(idx + 1) & "/" & $total
    else:
        result = ""

proc drawStatusAndVolumePlayerUI*(appState: AppState, status: string, volume: int, eqPresetName: string = "", streamBadge: string = "") =
    ## Draws the status, volume, active equalizer preset, and stream/bitrate badge in the player UI.
    setCursorPos(0, RowStatus)
    eraseLine()
    setCursorPos(0, RowStatus)
    let volumeColor = volumeColor(volume)
    var eqName = eqPresetName
    if eqName.len == 0 and appState != nil:
        if appState.equalizerConfig.presets.len > 0:
            let actPreset = appState.equalizerConfig.getActivePreset()
            eqName = actPreset.name
        else:
            eqName = "Flat"

    let isNarrow = appState.termWidth < 68
    if isNarrow:
        stdout.styledWrite(fgGreen, "Status: " & status & " | Vol: ")
        stdout.styledWrite(volumeColor, $volume & "%")
        stdout.styledWrite(fgGreen, " | EQ: ")
        stdout.styledWrite(fgMagenta, eqName)
        if streamBadge.len > 0:
            stdout.styledWrite(fgGreen, " | ")
            stdout.styledWrite(fgCyan, streamBadge)
    else:
        stdout.styledWrite(fgGreen, "Status: " & status & "    | Volume: ")
        stdout.styledWrite(volumeColor, $volume & "%")
        stdout.styledWrite(fgGreen, "    | EQ: ")
        stdout.styledWrite(fgMagenta, eqName)
        if streamBadge.len > 0:
            stdout.styledWrite(fgGreen, "    | Stream: ")
            stdout.styledWrite(fgCyan, streamBadge)
    stdout.flushFile()

proc drawNowPlayingPlayerUI(appState: AppState, nowPlaying: string) =
    when defined(simple):
        stdout.styledWrite(fgCyan, "Now Playing:   ", nowPlaying.truncateMe(
                appState.termWidth))

    else:
        # In normal mode, use the existing approach
        stdout.styledWrite(fgCyan, "   Now Playing:  ")
        if appState.terminalSupportsEmoji:
            appState.startingX = "  Now Playing: ".len + 1 # +1 for emoji space
        else:
            appState.startingX = "  Now Playing: ".len + 3 # +3 because "[>]" is 3 chars long

        if not nowPlaying.checkIfTooLongForUI(appState.termWidth):
            stdout.styledWrite(fgCyan, nowPlaying)

proc updateVolumePlayerUI*(appState: AppState, newVolume: int, status: string = "", streamBadge: string = "") =
    let st = if status.len > 0: status else: (if appState.terminalSupportsEmoji: "🎵" else: "[>]")
    appState.drawStatusAndVolumePlayerUI(st, newVolume, streamBadge = streamBadge)

proc updateCurrentSongPlayerUI*(appState: AppState, songName: string) =
    setCursorPos(0, RowNowPlaying)
    eraseLine()
    setCursorPos(0, RowNowPlaying)
    appState.drawNowPlayingPlayerUI(songName)
    stdout.flushFile()

proc updatePlayMutedStatePlayerUI*(appState: AppState, status: string, volume: int = -1, streamBadge: string = "") =
    let vol = if volume >= 0: volume else: (if appState != nil: appState.lastVolume else: 100)
    appState.drawStatusAndVolumePlayerUI(status, vol, streamBadge = streamBadge)

proc drawPlayerUIInternal(appState: AppState, section, nowPlaying,
        status: string, volume: int, isFav: bool = false) =
    ## Internal function that handles the common logic for drawing and updating the player UI.
    appState.updateTermWidth() # Ensure the terminal width is up-to-date

    # Clear the screen and reset cursor position
    clear()

    # Draw header if section is provided
    if appState != nil:
        appState.toastY = RowToast
    appState.drawHeaderPlayerUI(section, isFav)

    # Draw top separator
    setCursorPos(0, RowTopSep)
    drawSeperatorUI(xpos = -1, sep = '-', offset = 0, color = fgGreen,
            width = appState.termWidth)

    # Display "Now Playing" with truncation if necessary
    setCursorPos(0, RowNowPlaying)
    eraseLine()
    appState.drawNowPlayingPlayerUI(nowPlaying)

    # Display status and volume on the same line
    appState.drawStatusAndVolumePlayerUI(status, volume)

    # Draw separator after status/volume
    setCursorPos(0, RowBotSep)
    drawSeperatorUI(xpos = -1, sep = '-', offset = 0, color = fgGreen,
            width = appState.termWidth)

    # Display footer options
    setCursorPos(0, RowFooter)
    let footerOptions = getFooterOptions(isMainMenu = false, isPlayerUI = true)
    say(footerOptions, fgYellow, xOffset = max(0, (appState.termWidth -
            displayWidth(footerOptions)) div 2))

    # Draw the bottom border
    setCursorPos(0, RowBotBorder)
    drawSeperatorUI(xpos = -1, sep = '=', offset = 0, color = fgGreen,
            width = appState.termWidth)

proc drawPlayerUI*(appState: AppState, section, nowPlaying, status: string,
        volume: int, isFav: bool = false) =
    ## Draws the modern music player UI with dynamic layout and visual enhancements.
    clear()
    appState.drawPlayerUIInternal(section, nowPlaying, status, volume, isFav)

