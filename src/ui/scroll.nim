# SPDX-License-Identifier: MPL-2.0
# scroll.nim
import ../utils/utils

import strutils, unicode, terminal, ../vendor/illwill

proc clearLineForScroll(start: int; len: int; width: int = terminalWidth(); indentLevel: int = 0) =
    ## Clears a specific portion of the line for scrolling.

    # Ensure start is within bounds
    if start >= 0 and start < width:
        setCursorPos(start, RowNowPlaying)

        # Ensure we don't clear beyond the terminal width
        let clearLen = min(len, width - start)

        if clearLen > 0:
            stdout.write(" ".repeat(clearLen))
            stdout.flushFile()

func getVisibleChunk(
    text: string;
    offset, width: int;
    indentLevel: int = 0
): string =
    ## Gets the visible portion of the text to be scrolled (UTF-8 rune-safe).
    let textRunes = text.toRunes
    if textRunes.len <= width:
        result = text
    else:
        let loopedRunes = (text & " • ").toRunes
        let start = offset mod loopedRunes.len
        let endIdx = start + width

        result =
            if endIdx <= loopedRunes.len:
                $loopedRunes[start ..< endIdx]
            else:
                $loopedRunes[start ..^ 1] & $loopedRunes[0 ..< endIdx - loopedRunes.len]

proc scrollTextOnce*(
    text: string;
    offset, width, xStart: int;
    indentLevel: int = 0
) =
    ## Calculates and prints a single frame of the scrolled text.
    let visibleChunk = getVisibleChunk(text, offset, width - xStart - 3, indentLevel + 1)
    let clearStart = xStart

    # Ensure visibleChunk length does not exceed terminal width
    let clearLen = min(displayWidth(visibleChunk), width - clearStart)

    # Clear only the portion where the text will be displayed
    clearLineForScroll(clearStart, clearLen, width, indentLevel + 1)

    # Position cursor and write the text
    setCursorPos(clearStart, RowNowPlaying)
    stdout.styledWrite(fgCyan, visibleChunk)
    stdout.flushFile()

proc scrollTextOnce*(
    appState: AppState;
    text: string;
    offset, xStart: int;
    indentLevel: int = 0
) =
    scrollTextOnce(text, offset, appState.termWidth, xStart, indentLevel)
