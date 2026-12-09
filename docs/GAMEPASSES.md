# Game passes

Game passes are optional Robux upgrades that a player buys once and keeps
forever. This game has three, all defined in
`src/ReplicatedStorage/GameConfig.luau`.

| Pass | What it does | Price today |
| --- | --- | --- |
| **2x Speed** (`DoubleSpeed`) | Doubles top speed. | Locked until you create it |
| **Gold Kart** (`GoldKart`) | +50 max HP (150 instead of 100), gold body, +20% speed. | Locked until you create it |
| **Explosive Bullets** (`ExplosiveBullets`) | Shots blast an 18-stud area for splash damage. | **Free for everyone right now** (`FreeForEveryone = true`) |

Owning 2x Speed and Gold Kart together stacks to x2.4 speed and 150 HP.

## In the shop

The **SHOP** button sits top-right, under the scoreboard. It opens a
**GAME PASSES** panel with **BUY**, **OWNED** or **FREE** for each pass. After a
real purchase the client asks the server to re-check ownership (the
`RefreshPasses` RemoteEvent), so bonuses apply straight away.

## Create the passes

1. Go to <https://create.roblox.com> and sign in.
2. Open **your experience** -> **Monetization** -> **Passes** -> **Create a Pass**.
3. Fill in a name, description and icon, set a price in Robux, then create it.
4. Open the new pass and copy its numeric **Pass ID** (a number, not the name).

Passes belong to one experience: a pass made in another game will not work here.
Roblox sets the actual price on the website; the `Price` value in
`GameConfig.luau` is only used for display.

## Plug the IDs in

1. Open `src/ReplicatedStorage/GameConfig.luau`.
2. Paste each number into its pass:

   ```lua
   DoubleSpeed = { Id = 123456789, Name = "2x Speed", ... },
   GoldKart    = { Id = 987654321, Name = "Gold Kart", ... },
   ```

3. For Explosive Bullets, either leave it free
   (`FreeForEveryone = true`) or turn that off, set its `Id`, and charge for it:

   ```lua
   ExplosiveBullets = {
       Id = 555555555,
       Name = "Explosive Bullets",
       Price = 100,
       FreeForEveryone = false,
       SplashRadius = 18,
       SplashDamage = 30,
   },
   ```

4. Set `TestUnlockInStudio = false` when you want to test real purchases.
5. Rebuild and re-publish:

   ```powershell
   python tools/build_place.py
   ```

An `Id = 0` means "not configured yet": the shop shows a setup hint instead of
prompting a purchase. A pass with `FreeForEveryone = true` is granted to every
player without any prompt.

## Testing

- **In Studio** every pass is unlocked while `TestUnlockInStudio = true`: you
  spawn in a yellow gold kart with 150 HP and x2.4 speed, and shots explode.
- Roblox does **not** let you buy passes inside a Studio playtest. To test a
  real purchase, publish the experience, open it on roblox.com, and buy it
  there.
- Set `TestUnlockInStudio = false`, rebuild and publish before testing the real
  flow. Purchases stick to the player account, so they persist across servers
  and rejoins.

## Troubleshooting

- **BUY does nothing / "no ID" hint** -> the pass `Id` is still `0`. Create the
  pass on the website, paste the ID, and rebuild. You cannot buy a pass that
  does not exist yet.
- **Bought it but no bonus** -> rejoin the server, or click SHOP again to trigger
  the re-check. Confirm the pass ID matches this experience.
- **Bonus in Studio, not live** -> `TestUnlockInStudio` is still `true` in the
  published place, or the place was not re-published after the edit.
- **You get less Robux than the price** -> Roblox keeps a marketplace fee/tax on
  each sale; the player still pays the full listed price.
- **Pass "missing"** -> passes are per experience; check you are in the right one.

## Safety

Pass IDs are public information and safe to commit. **Never** put API keys,
tokens or `.env` files in this public repo.
