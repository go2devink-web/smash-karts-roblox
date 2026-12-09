# Publishing SmashKarts to Roblox

`SmashKarts.rbxlx` is a complete, self-contained Roblox **place**: parts, scripts, UI, and settings are all inside the file. You do **not** need plugins, uploaded assets, Rojo, or any other tooling to play or publish it.

There are two ways to publish:

| Goal | Method |
| --- | --- |
| First release (name, genre, audience, ratings) | Roblox Studio — recommended |
| Repeat updates from a terminal | `tools/publish_opencloud.ps1` — optional |

> **Steps only you can do:** install and sign in to Studio, publish/release the experience, answer Roblox's content-rating questionnaire, and create an Open Cloud API key. All of these require your own Roblox account and login. The script cannot create an experience for you.

## 1. Install or update Roblox Studio

1. Open the official Studio setup page: <https://create.roblox.com/docs/studio/setup> (the download button goes to `https://www.roblox.com/download/studio`).
2. Run the installer (`RobloxStudio.exe` on Windows, `RobloxStudio.dmg` on macOS) and launch Studio.
3. Sign in with your Roblox account. If Studio is already installed, click the **Update** button in the upper-right corner when it appears.

Studio is free. Every Roblox game runs on the current engine, so keeping Studio updated avoids most "unknown property/API" problems.

## 2. Open and play locally

1. In Studio: **File → Open from File…**
2. Select `SmashKarts.rbxlx` from this project folder. (Shortcut: **Ctrl+O**. "Open from File" is the command that opens local places.)
3. Wait for the place to load. Check the **Output** window (View → Output) for red errors.
4. Press **F5**, or click the **Play/Test** button in the toolbar. Current Studio labels the default mode **Test**; older versions call it **Play**. You spawn as a player and the client/server simulation starts.
5. Press **Shift+F5** or **Stop** to end the test.

### Local multiplayer testing

Solo Test mode runs one simulated client and one server, which is enough to check driving and shooting, but not two karts at once.

- In current Studio, open the testing-mode dropdown next to the Play button and choose **Server & Clients**, set **2** (up to 8) clients, then press **Play** or **F7**.
- If the testing-mode dropdown is missing, update Studio.
- Click **End Session** (or stop each window) when finished.

The place is fully self-contained: no external assets, plugins, or API keys are needed to play it locally.

## 3. Publish from Studio (first time)

1. Sign in to Studio, then choose **File → Publish**. The first publish opens the **Game details** window and creates the experience when you save.
   - **Publish** publishes the file you have open: the first time it creates a new experience; later it updates the same place.
   - **Publish As** (some versions say **Publish to Roblox As…**) publishes *this file* into an **existing** experience or place that you choose. Use it to overwrite a place you already have instead of creating a new experience.
2. In the **Game details** window:
   - Name: e.g. `SmashKarts Arena`
   - Description: summarize the game in the first sentence, e.g. "Drive a kart, grab weapons, and blast friends in a fast arena battle."
   - Genre and optional Subgenre: choose the closest fit (usually **Racing** or **Action**).
   - Icon/thumbnail: optional; you can add them later on the Creator Dashboard.
3. Click **Save**. Roblox uploads the place and creates:
   - a **Universe ID** for the experience,
   - a **Place ID** for the start place.

   The new experience is **private by default** — only you, editors, and group members with permission can play it.

### Release it so friends can play

Publishing uploads the file; **releasing** makes it playable by other accounts.

1. In Studio choose **File → Publish** again, then **Continue** when the release prompt appears.
2. Answer the **Content ratings** question about age-restricted content.
   - Answering **No** gives the rating **Content May Vary**, and the experience can only be released to age-checked 16+ users.
   - Answering **Yes** opens the full questionnaire.
   - You can change these answers later in Creator Dashboard → your experience → **Publish settings → Content ratings**.
   Inaccurate answers can lead to moderation.
3. On the Creator Dashboard (<https://create.roblox.com/dashboard/creations>), open the experience and go to **Publish settings → Manage Audience → Manage access**.
4. Under the **Public** tab:
   - Leave **Friends** enabled to allow only your friends.
   - Disable **Friends** to allow anyone on Roblox (subject to age/region rules).
5. Click **Save Changes**.

Roblox's 2025–2026 release rules also require the publishing account to be in good standing and at least 2 days old, and to pass an age check (facial age estimation or government ID) to release to ages 16+. Releasing to all ages / Roblox Kids & Select has additional requirements (2FA, a subscription or fee, a full questionnaire, and review). **These requirements apply to later updates and audience changes too** — not just the first publish. Follow the prompts Studio shows; Roblox keeps the experience limited to the audiences your account qualifies for.

First-time releases are limited to **5 games per day**.

**Early testers instead of a public release:** **File → Invite early testers** lets you invite up to 10 friends to preview without a full public release. This is often the quickest way to test multiplayer with a friend.

### Copy the game link

The public link uses the **start place's Place ID**:

```text
https://www.roblox.com/games/<PlaceId>
```

- **Universe ID** identifies the whole experience (all its places, settings, and audience).
- **Place ID** identifies one place file inside it. The game link uses the start place's Place ID, not the Universe ID.

Find both in the Creator Dashboard: open your experience → **Configurations → Places → start place**. The URL then looks like `.../experiences/<UniverseId>/places/<PlaceId>/configure`. Friends must be signed in and old enough for the experience's content rating.

## 4. Update a published game later

1. Open `SmashKarts.rbxlx` in Studio and make your changes.
2. Choose **File → Publish** and confirm. This uploads a new version to the same experience/place.
   - If you used **Publish As**, select the same experience and choose **Overwrite** for the existing place instead of creating a new one.
3. If you changed content covered by the questionnaire, update the content rating answers.
4. To move players onto the new version immediately: Creator Dashboard → your experience → **Configurations → Server management → Restart Servers**, and select **Restart only servers with outdated versions**.

You do **not** need to create a new experience for each update.

## 5. Optional: publish from the command line (Open Cloud)

> **What Open Cloud can and cannot do:** the script only **uploads/saves a place version**. It does **not** release the experience, set the audience, or complete content ratings — do those in Studio first (or afterwards) exactly as in §3.

> **Which API?** Roblox's current official guide (checked December 2026) documents the **Assets API**: `PATCH https://apis.roblox.com/assets/v1/assets/{placeId}` with multipart form data, then polling `GET /assets/v1/operations/{operationId}`. Our script uses the **Beta place-versions endpoint** because it returns the version number synchronously and is simpler for one file. That endpoint is still listed in the API reference and in the OpenAPI spec (checked December 2026). If it ever stops working, publish from Studio or switch to the Assets API.

### 5.1 Prerequisites

- The experience must **already exist**. The API updates an existing place; it cannot create an experience. Publish once in Studio first.
- Your **Universe ID** and **Place ID** (see above).
- A **user-owned** Open Cloud API key. Group-owned keys cannot be granted the publish permission.

### 5.2 Create the API key

1. Sign in and open **Creator Dashboard → Credentials → API Keys**: <https://create.roblox.com/dashboard/credentials?activeTab=ApiKeysTab>.
2. Click **Create API Key**, give it a name such as `SMASHKARTS_PLACE_PUBLISH`, and keep it enabled.
3. Under **Access Permissions**, choose **Select API System** → **`universe-places`**. Keep **Restrict by Experience** and pick your SmashKarts experience. Then under **Select Operations**, choose **`write`**.
   - The exact scope is **`universe-places:write`**. This is the scope declared by the official OpenAPI spec for `POST /universes/v1/{universeId}/places/{placeId}/versions`.
   - It is **not** `universe.place:write` (that scope belongs to the Place configuration `GET/PATCH /cloud/v2/universes/{universeId}/places/{placeId}` endpoints), and it is not `place:write`.
4. **Security / IP restriction (optional):** if you enable **Restrict IP addresses**, add your current public IP in CIDR form (e.g. `203.0.113.42/32`). If your home IP changes, the key stops working — leave the restriction off for a home connection, or update it when needed.
5. Optionally set an expiration date. Keys also auto-expire after 60 days without use or updates.
6. Click **Save & Generate key** and copy the key immediately; it is shown only once. Store it in an environment variable, never in the repo.

### 5.3 Run the script

From the repository root:

```powershell
$env:ROBLOX_API_KEY = "paste-your-key-here"   # current terminal only

.\tools\publish_opencloud.ps1 `
  -UniverseId 1234567890 `
  -PlaceId 9876543210 `
  -FilePath .\SmashKarts.rbxlx

Remove-Item Env:ROBLOX_API_KEY                  # optional cleanup
```

- `-ApiKey` is optional and defaults to `$env:ROBLOX_API_KEY`; if neither is set, the script stops with a clear message. Reading it from the environment keeps the key out of your command history.
- `-FilePath` defaults to `SmashKarts.rbxlx`.
- `-VersionType Published` (default) saves **and** publishes. `-VersionType Saved` saves a new version **without** publishing it.
- On success the script prints the new version number, e.g. `Success: place 9876543210 was published as version 7.` With `-VersionType Saved` it says the place `was saved (not published) as version 7`.

The request is:

```text
POST https://apis.roblox.com/universes/v1/{universeId}/places/{placeId}/versions?versionType=Published
x-api-key: <key>
Content-Type: application/octet-stream
<body: raw bytes of the .rbxl/.rbxlx file>
```

The Beta place-versions endpoint documents a **10,485,760-byte (10 MiB)** body limit (Studio allows places up to 100 MB). A small arena place is normally far below that; if this file grows past 10 MiB, publish from Studio instead. `413` is **not** among the documented responses, so a large-file rejection by that status is a possible/undocumented failure.

## 6. Troubleshooting

| Problem | Likely cause / fix |
| --- | --- |
| `401 Unauthorized` | Key is wrong, disabled, expired, or lacks `universe-places:write` for this experience. Recreate the key under your **user** account, not a group, and check the scope/experience selection. |
| `403 Forbidden` | Your account/key cannot publish this place: wrong owner, insufficient group role, moderated place, or an IP allowlist that does not include your current IP. |
| `404 Not Found` | Wrong `UniverseId`/`PlaceId`, or the experience does not exist yet. Publish once in Studio and copy both IDs from the Dashboard URL. |
| `409 Conflict` | The place is not part of that universe, or Roblox rejected the publish (e.g. a public publish limit). Verify the IDs; otherwise publish from Studio. |
| `400 Bad Request` | Body is not a valid place file, or the file is corrupt. Re-export from Studio. |
| `413 Payload Too Large` | Possible/undocumented for this endpoint: the Beta place-versions endpoint documents a 10 MiB (10,485,760-byte) limit but not this status. Use Studio (100 MB) or the Assets API. |
| "file must be .rbxl or .rbxlx" | `.rbxm` is a **model**, not a place. Open the place in Studio and use **File → Save to File** (or **Download a Copy**) with `.rbxlx`. |
| Script will not run | Use PowerShell 5.1+; if execution policy blocks it: `powershell -ExecutionPolicy Bypass -File .\tools\publish_opencloud.ps1 ...`. |
| TLS/connection error on old PowerShell | Update to PowerShell 7, or use Studio. The script enables TLS 1.2 on Windows PowerShell 5.1, but very old systems can still fail. |
| Published but friends cannot join | The experience is still private/unreleased. Check **Publish settings → Manage Audience**, the content rating, and your account's release eligibility. |

## Sources (official Roblox documentation)

- Studio setup and updates: <https://create.roblox.com/docs/studio/setup>
- Create and publish games/places (Publish, Publish As, audience, release requirements): <https://create.roblox.com/docs/production/publishing/publish-games-and-places>
- Studio testing modes (Test/F5, Server & Clients/F7): <https://create.roblox.com/docs/studio/testing-modes>
- Content ratings questionnaire: <https://create.roblox.com/docs/production/promotion/content-ratings>
- Release updates / restart servers: <https://create.roblox.com/docs/projects/update-games>
- Current place-publishing usage guide (Assets API): <https://create.roblox.com/docs/cloud/guides/usage-place-publishing>
- Open Cloud API keys: <https://create.roblox.com/docs/cloud/auth/api-keys>
- Place publishing API reference (Beta place-versions endpoint): <https://create.roblox.com/docs/cloud/reference/features/places>
- OpenAPI spec showing `versionType`, the `10,485,760`-byte (10 MiB) limit, and scope `universe-places:write`: <https://raw.githubusercontent.com/Roblox/creator-docs/main/content/en-us/reference/cloud/universes-api/v1.json>

**Documentation discrepancies to be aware of:** Roblox's current usage guide describes the Assets API and names `universe:publish` for publishing (and `universe-places:write` for save-only), while the Assets API reference lists `asset:write`. The exact dashboard wording may therefore differ from this guide. The scope verified for the endpoint actually used by `tools/publish_opencloud.ps1` is `universe-places:write`.
