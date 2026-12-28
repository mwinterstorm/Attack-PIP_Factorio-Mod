# Attack Picture-in-Picture

See what’s happening at a distant wall or outpost without leaving what you’re building. Attack PiP opens a small live camera when a hostile force damages something your force owns.

## Install

Requires **Factorio 2.1**. Runs in the base game and with Space Age. In multiplayer, add the mod to the server’s mod list. Each player controls their own camera settings.

Install **Attack Picture-in-Picture** through Factorio’s in-game mod browser. For a manual install, put `attack-pip_0.1.0.zip` in your Factorio mods folder and enable it in **Mods**. If you already have an unpacked copy, move that folder out of the mods directory before installing the ZIP.

## Use the camera

- Drag the title bar to move the window. Attack PiP remembers where you left it.
- Click the camera to open the location in **Remote View**.
- Select **Pin** to hold the current location and keep the window open.
- Select **Close** to dismiss the camera and mute that location until combat there goes quiet. A different attack can still appear.

Hits around the same location keep the view steady and refresh its timeout. Attack PiP remembers one other location during the retarget cooldown and gives incoming damage priority over turret fire in the queue. It skips combat close to where you’re already looking.

## Per-player settings

Open **Settings → Mod settings → Per player**.

| Setting | Default | What it does |
| --- | --- | --- |
| Enable Attack PiP | On | Toggles the camera for your player. |
| Show turret engagements | Off | Opens the camera where your force’s turret hits a hostile target, even if your factory has taken no damage. |
| Auto-hide timeout (seconds) | 12 | Controls how long an unpinned camera stays open after combat goes quiet and how long a dismissed location needs to stay quiet before it can appear again. |
| Retarget cooldown (seconds) | 3 | Sets the minimum time between camera switches. A different surface or a site more than 32 tiles away counts as a separate location. |
| Camera size (px) | 300 | Sets the width and height of the camera. |
| Camera zoom | 0.45 | Lower values show a wider area. |

## License

See [LICENSE](LICENSE).
