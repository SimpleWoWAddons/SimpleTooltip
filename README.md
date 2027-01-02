# TikalsTooltip

Move the game tooltip for WoW Forever, or attach it to your cursor with an offset. On the cursor it never leaves the screen.

## Install

1. Download `TikalsTooltip-<version>.zip` from the
   [latest release](https://github.com/TikalsWoWAddons/TikalsTooltip/releases/latest).
2. Extract it into `World of Warcraft\_forever_\Interface\AddOns\`, so you end up with
   `AddOns\TikalsTooltip\TikalsTooltip.toc`.
3. `/reload` or restart the game.

Do not use GitHub's green **Code > Download ZIP** button: that zip unpacks to a folder named
`TikalsTooltip-main`, which WoW will not load unless you rename it to `TikalsTooltip`.

## Usage

| Command | What it does |
| --- | --- |
| `/ttt` | Open or close the options window |
| `/ttt unlock` | Show a frame where the tooltip will appear, which you can drag |
| `/ttt lock` | Stop moving (right-clicking the frame does the same) |
| `/ttt reset` | Restore all defaults |

The window can also be opened from **Game Menu → Options → AddOns → TikalsTooltip**.

The tooltip's spot also shows while Blizzard's **Edit Mode** is open. Drag it there like any other
frame: it gets Edit Mode's blue selection box, snaps to the screen, the grid and other frames
(following Edit Mode's Snap setting), and Shift places it freely.

### Options

- **Position:** Blizzard default (where Edit Mode puts it) or Custom (dragged). The custom spot is saved against the nearest screen corner, so the tooltip grows away from that edge.
- **Cursor:**
  - Attach to cursor
  - Don't attach in combat: in combat the tooltip goes back to the default or custom position, and follows the cursor again when combat ends
  - Which corner of the tooltip sits at the cursor
  - Offset X / Y

  If the tooltip would run off the screen, it flips to the other side of the cursor, and it is kept fully on screen.

## Notes

- Only tooltips that use the game's default spot are changed: units and objects in the world, action buttons, and so on. Tooltips that a frame or addon places itself stay where they are.
- Settings are account-wide (`TikalsTooltipDB`).

## License

MIT, see [LICENSE](LICENSE).
