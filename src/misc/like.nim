# SPDX-License-Identifier: MPL-2.0
import
    os, terminal, times,

    ../utils/utils,
    ../audio/mpv/player

proc appendToFileReUsable(filen: string, config: MenuConfig, isLike: bool,
        appState: AppState) =
    try:
        let file = open(filen, fmAppend)
        defer: file.close()

        # Append the song and a newline

        file.writeLine(
            getDateStr() & " | " &
            getClockStr() & " | " &
            config.currentSection & " | " &
            config.stationName & " | " &
          appState.fullMediaTitle
        )
        if isLike:
            appState.showToast("Song added to likedSongs.txt", fgGreen)

    except IOError as e:
        warn("Failed to save song to likedSongs.txt: " & e.msg)

    finally:
        stdout.flushFile()

template appendToLikedSongs*(appState: AppState, config: MenuConfig) =
    appendToFileReUsable(getPnimrpDataDir() / "likedSongs.txt", config, isLike = true, appState)

template appendToHistory*(appState: AppState, config: MenuConfig) =
    appendToFileReUsable(getPnimrpDataDir() / "history.txt", config, isLike = false, appState)
