import terminal

func getFooterOptions*(isMainMenu, isPlayerUI: bool): string =
    result =
        if isMainMenu:
      "[Q] Quit | [N] Notes | [U] Help | [V] Favs | [S] ImFeelingLucky"
    elif isPlayerUI:
      "[Q] Quit | [R] Back | [P] Pause | [-/+] Vol | [E] EQ | [B] Bitrate | [F] Fav | [L] Like"
    else:
      "[Q] Quit | [R] Return | [U] Help | [S] ImFeelingLucky"

proc volumeColor*(volume: int): ForegroundColor =
    if volume > 110: fgRed
    elif volume < 60: fgBlue
    else:
        fgGreen
