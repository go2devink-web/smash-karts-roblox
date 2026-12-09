# Game passes

Game passes are optional Robux upgrades that a player buys once and keeps
forever. This game has three, all defined in
`src/ReplicatedStorage/GameConfig.luau`.

| Pass | What it does | Suggested price |
| --- | --- | --- |
| **2x Speed** (`DoubleSpeed`) | Doubles top speed. | 100 R$ |
| **Gold Kart** (`GoldKart`) | +50 max HP (150 instead of 100), gold body, +20% speed. | 250 R$ |
| **Explosive Bullets** (`ExplosiveBullets`) | Shots blast an 18-stud area for splash damage. | 100 R$ |

Owning 2x Speed and Gold Kart together stacks to x2.4 speed and 150 HP.

The actual price is set on the Roblox website when you create the pass. The
`Price` numbers in the config are only a fallback shown in the shop before the
live price is fetched.

## In the shop

The **SHOP** button sits top-right, under the scoreboard. It opens a
**GAME PASSES** panel with **R$ price**, **BUY** or **OWNED** for each pass.
After a purchase the client asks the server to re-check ownership (the
`RefreshPasses` RemoteEvent), so bonuses apply straight away.

## Create the passes (required before BUY works)

1. Go to <https://create.roblox.com> and sign in.
2. Open **your experience** -> **Monetization** -> **Passes** -> **Create a Pass**.
3. Create each one:

   | Name | Price |
   | --- | --- |
   | `2x Speed` | 100 |
   | `Gold Kart` | 250 |
   | `Explosive Bullets` | 100 |

4. Add a simple icon (any image works) and save.
5. Open each pass and copy its numeric **Pass ID** (a number, not the name).

Passes belong to one experience: a pass made in another game will not work here.

## Plug the IDs in

1. Open `src/ReplicatedStorage/GameConfig.luau`.
2. Paste each number into its pass:

   ```lua
   DoubleSpeed = { Id = 123456789, Name = "2x Speed", Price = 100, ... },
   GoldKart    = { Id = 987654321, Name = "Gold Kart", Price = 250, ... },
   ExplosiveBullets = { Id = 555555555, Name = "Explosive Bullets", Price = 100, ... },
   ```

3. Keep `TestUnlockInStudio = false` for real purchases. Set it to `true` only
   if you want free passes while testing in Studio.
4. Rebuild and re-publish:

   ```powershell
   python tools/build_place.py
   ```

An `Id = 0` means "not created yet": the shop shows a setup hint instead of
charging anyone.

## Testing

- **In Studio**, Roblox does **not** allow purchases. With
  `TestUnlockInStudio = false` the shop shows the real prices, but clicking BUY
  opens the normal prompt and cannot complete.
- To test a real purchase: publish the experience, open it on roblox.com, and buy
  the pass there. Purchases stick to the player account, so they persist across
  servers and rejoins.
- Prices are live: the server calls `MarketplaceService:GetProductInfo` and shows
  the website price, not the config guess.

## Troubleshooting

- **BUY does nothing / "not created yet" hint** -> that pass still has
  `Id = 0`. Create it on the website, paste the ID, and rebuild.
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
