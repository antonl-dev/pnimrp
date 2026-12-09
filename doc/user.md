# PNimRP User Guide

## Navigation (Menus)
You can navigate menus in three ways:
- **Arrow Keys + Enter:** Move with `Up` / `Down` / `Left` / `Right` and press `Enter` to open a category or play a station.
- **Hotkeys (`1–9`, `A–M`):** Jump directly to an item by its prefix key.
- **Inline Search (`Tab`):** Press `Tab`, type to filter items, press `Tab` to cycle matches, and press `Enter` to open/play (`Esc` to cancel).

### Menu Shortcuts
| Key | Action |
| :--- | :--- |
| `U` / `?` / `F1` | Open Help dialog |
| `V` | Open Favorites list (Main menu) |
| `N` | Open Notes / License info (Main menu) |
| `S` | "I'm Feeling Lucky" (random pick, weighted toward Favorites) |
| `R` / `Backspace` | Return to parent menu |
| `Q` / `Esc` | Quit |

---

## Player Controls
| Key | Action |
| :--- | :--- |
| `P` / `Space` | Pause / Resume |
| `M` | Mute / Unmute |
| `-` / `+` | Decrease / Increase volume |
| `E` | Cycle 10-band Equalizer preset |
| `B` | Cycle stream bitrate / quality (when multiple streams exist) |
| `F` | Add / Remove current station from Favorites (`~/.config/pnimrp/favorites.txt`) |
| `L` | Save current song title to `~/.local/share/pnimrp/likedSongs.txt` |
| `R` / `Backspace` | Stop playback and return to menu |
| `Q` / `Esc` | Quit |

---

## Status Indicators
- `🟢` / `/` — Stream reachable
- `🔴` / `x` — Stream unreachable / failed
- `🟡` / `o` — Checking status in background (non-blocking; you can select any station immediately)
- `♥` / `<3` — Favorited station

*(On raw Linux TTY consoles with `TERM=linux`, ASCII indicators are used automatically.)*
