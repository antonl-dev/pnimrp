import terminal

func getFooterOptions*(isMainMenu, isPlayerUI: bool, isFavorites: bool = false): string =
    result =
        if isMainMenu:
            when defined(simple):
                "[Q] Quit | [N] Notes | [U] Help | [V] Favs | [Tab] Search | [S] Lucky"
            else:
                "[Q] Quit | [N] Notes | [U] Help | [V] Favs | [O] Online | [S] Lucky"
        elif isPlayerUI:
            "[Q] Quit | [R] Back | [P] Pause | [-/+] Vol | [E] EQ | [B] Bitrate | [F] Fav | [L] Like"
        elif isFavorites:
            "[Q] Quit | [R] Return | [X/Del] Unfav | [Tab] Search | [U] Help | [S] Lucky"
        else:
            "[Q] Quit | [R] Return | [Tab] Search | [U] Help | [S] ImFeelingLucky"

proc volumeColor*(volume: int): ForegroundColor =
    if volume > 110: fgRed
    elif volume < 60: fgBlue
    else:
        fgGreen
