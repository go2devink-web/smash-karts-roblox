# Quickstart - play SmashKarts in 2 minutes

A neon kart battle arena: drive, shoot, respawn in the lobby, jump back in.
Bots fill the arena, so it is playable solo immediately.

**Controls**

- **W / Up** = accelerate, **S / Down** = brake/reverse
- **A / Left** = steer left, **D / Right** = steer right
- **Space** or **left click** = shoot (hold for auto-fire)
- On a phone/tablet: use the on-screen vehicle stick and **FIRE** button
- **After dying:** you appear in the floating lobby - press **ENTER THE ARENA**

## Play on this PC

1. Install Roblox Studio from <https://www.roblox.com/download/studio>.
   If Studio says it is out of date, reinstall from that same page.
2. Open Studio, sign in, then **File -> Open from File** and pick
   `SmashKarts.rbxlx` from this folder.
3. Press **F5** (Test/Play).
4. Open **View -> Output**. When everything works you see:
   `[SmashKarts] server ready: 8 spawn points, arena 360 studs, 3 bots`.

## Play with a friend in Studio

In the **Test** tab, open the mode dropdown and choose **Server & Clients** with
**2** clients, then press Play (F7). Two karts spawn; both clients can drive,
shoot and score.

## Publish to roblox.com

1. In Studio: **File -> Publish**, name the experience, click **Save**.
2. Complete the content-rating questionnaire.
3. Creator Dashboard -> your experience -> **Publish settings -> Manage Access**
   -> make it **Public**.
4. Share `https://www.roblox.com/games/<PlaceId>`.

Full details (including the optional Open Cloud publish script) are in
[docs/PUBLISHING.md](PUBLISHING.md). Game passes are covered in
[docs/GAMEPASSES.md](GAMEPASSES.md).

## Troubleshooting

| Problem | Fix |
| --- | --- |
| Empty sky / no kart | Check **View -> Output** for a red script error; reopen `SmashKarts.rbxlx`. |
| Studio says out of date | Reinstall Studio from the official page, then reopen the place. |
| Friends cannot join | The experience is still private, or the content rating limits their age. |
| BUY does nothing | The pass has no ID yet: create it on the website and paste the ID into `GameConfig.luau` (see GAMEPASSES.md). |
| Nothing moves | Click the game viewport first so WASD goes to the game, not the toolbar. |

## Make it yours

Edit `src/ReplicatedStorage/GameConfig.luau` (speed, turn rate, damage, bot count,
spawn protection, colours), then rebuild the place:

```powershell
python tools/build_place.py
```

Open the regenerated `SmashKarts.rbxlx` and play.
