# PadRP

A controller-first roleplay addon built around **WoW: Forever** and **Blizzard's built-in Gamepad UI** (also tagged for Retail, and works fine with mouse and keyboard).

I made PadRP because I play on a controller and got tired of fighting mouse-heavy RP sheets. It gives you D-pad/bumper navigation for your profile, a radial wheel for emotes and rolls, and full **LibMSP** compatibility so you can read and share profiles with **TRP3**, **MRP**, and **XRP** users. Extra UI pieces (nameplates, tooltips, target HUD, chat tags, gratitude) can be toggled off in Settings if you already use other addons for them.

***

### Known Issues

-   **Party-Leave & `BuffFrame` Taint Error (Investigating):** Leaving a party can still block group actions and trigger a Blizzard UI taint error (`Blizzard_BuffFrame/BuffFrame.lua:1338: attempt to compare field 'expirationTime' (a secret number value, while execution tainted by 'PadRP')`). Still tracking down the root cause.

_Note on Clients:_ Built and tested primarily on **WoW: Forever** with Blizzard's Gamepad UI turned on. Mouse & keyboard work, but running on other WoW flavors or with Gamepad UI disabled hasn't been as heavily tested yet.

***

### What's Included

**Gamepad Navigation & MSP Compatibility**

-   Navigate menus, tabs, lists, and dossiers with `[LB]`/`[RB]`, D-pad, `[A]` to select, and `[B]` to go back.
-   Uses **LibMSP / Chomp** to communicate directly with Total RP 3, MyRolePlay, XRP, and other MSP addons.

**360° RP Flyout Wheel**

-   Aim with the Right Stick or D-pad, flip pages with `[LB]`/`[RB]`, confirm with `[A]`, close with `[B]`.
-   **Status & Quick Actions:** Toggle IC/OOC, cycle Walk-Up status (Welcome / Ask First / Closed), swap "Currently" presets, trigger **Quick Thank** (with live helper/target status previews), inspect your target's profile, set target standing, or open the main menu.
-   **Emotes & Custom Lines:** 16 starter emotes plus a searchable list of 150+ WoW emotes with custom icon support, plus custom `/e`, `/s`, and `/y` lines using `%name` and `%target` tokens.
-   **Dice Roller & Languages:** Built-in d20, d100, d12, d10, d8, d6, d4, and Coin Flip, plus a spoken-language toggle on page 2 (or `/padrp lang`).

**Profiles, Directory & Dossier**

-   Per-character profiles covering identity, titles, custom colors, RP preferences, up to 5 First Glances with custom icons, appearance, OOC notes, and backstory.
-   Profile Manager to create, switch, cycle, and back up characters locally.
-   RP Directory organized by standing (per-character standings with account-wide notes) and a controller-friendly Dossier window for reading other players' profiles.

**Optional World, Chat & Gratitude Tools**

-   **Tooltips & Target HUD:** TRP3-style player tooltips (RP name, title, IC/OOC, walk-ups, standing) and an optional floating Target HUD toast with configurable hold and fade-out timing.
-   **Friendly Nameplates:** Optional RP names, class colors, IC/OOC tags, and standing markers.
-   **Chat Tools:** Optional RP names in chat, character/nickname mention pings, `[Target]` speaker tags, and spoken-language cycling (`/padrp lang`).
-   **Gratitude:** Automatically responds with `/thank` on qualifying buffs, heals, resurrections, summons, and portals/cooldowns, while letting manual **Quick Thank** presses send custom `/e` lines from dedicated `IC`, `OOC`, `Res`, `Summon`, and `Special` phrase pools (with cooldowns, a **No Party** toggle, and a **Reset Pool** button). Enabling **Friendly Player Nameplates (`Shift+V`)** also helps resolve nearby casters for untargeted buffs when combat-log data is restricted.

***

### Installation

1.  Install via the CurseForge app, or download the latest `.zip` and extract the `PadRP` folder into your WoW `Interface\AddOns\` directory (so `Interface\AddOns\PadRP\PadRP.toc` exists).
2.  Restart WoW or type `/reload`.

***

### Slash Commands & Keybindings

| Command                                                        | Action                                                    |
| -------------------------------------------------------------- | --------------------------------------------------------- |
| <code>/padrp</code> or <code>/padtoggle</code>                 | Open or close the main PadRP menu                         |
| <code>/padwheel</code> or <code>/padrp wheel</code>            | Open or close the 360° RP Flyout Wheel                    |
| <code>/padrp thank</code> or <code>/padrp quickthank</code> | Trigger **Quick Thank** for your target or recent helper |
| <code>/padrp lang</code>                                       | Cycle spoken chat language                                |
| <code>/padrp fetch &lt;Name&gt;</code>                         | Pull a player's latest MSP/TRP3 profile remotely          |
| <code>/padrp open &lt;Name&gt;</code>                          | Fetch and open a player's Dossier by name or target       |
| <code>/padrp scan</code>                                       | Manually scan nearby players for RP profiles              |
| <code>/padrp minimap</code>                                    | Toggle or reset the minimap button                        |
| <code>/padrp resetcam</code>                                   | Restore gamepad camera speed if the wheel was interrupted |

Open **Options → Keybindings → AddOns → PadRP** to bind the Flyout Wheel, Main Menu, IC/OOC toggle, Walk-Up cycle, Quick Thank, or Inspect Target to a single button.

**Trigger Combo Tip:** WoW's Keybindings menu only allows one controller button per bind. If you want a trigger combo (like `LT + button`) to open the wheel or cycle languages, drop a macro with `/padwheel` or `/padrp lang` onto an action bar slot on your trigger layer.

***

### Solo-Dev Note

PadRP is a solo project built out of wanting a better way to RP on a controller. If you hit a bug, run into a Steam Deck / gamepad quirk, or have a suggestion, drop a comment or open an issue.

Thanks for trying it out—you can find me in-game on Forever's RP servers as **Malachar Grey** or **Nythra Gloomwhisper**.
