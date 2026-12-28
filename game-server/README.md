# game-server: the Club Impz live beta

One small Node program (`server.mjs`) that runs the beta on a single web address:

- **The game:** it serves the Godot web build (`godot-game/export/web`).
- **Multiplayer:** `/ws` is the shared room. Everyone who opens the page joins the same game and sees the other Imps in their world (`godot-game/autoload/net.gd`).
- **impz.club:** `/api/imps` and `/api/profile` are forwarded to impz.club (wallet traits and the Profile account).

## Who players are

- **Signed in** (Profile menu: Glyph, then "Sign in with your wallet"): others see the impz.club username in gold, and only the traits that wallet's Impz have. The server checks both with impz.club. This needs impz-club PR #8 to be live.
- **Ages:** the game asks the player's age group before joining and says `age: "13_under"`, `"14_17"` or `"18_plus"` in its `hello`. Chat, live and recent, is only for 14 and over. Signing in with a wallet is only for 18 and over; everyone younger is a guest. A game that says nothing clear gets neither. The group is held in memory for that connection only: it isn't saved, logged or shown to other players. `node test/age.mjs` checks this. It is the player's own word; nothing proves an age.
- **Everyone else** plays as `Guest 1234` in the base green Imp. Anyone can join. There is nothing to sign up for.

## What the server checks

- Every position must be a real number.
- Each player sends at most 40 messages a second. More than that and the connection is closed.
- Each message is at most 64 KB (a save is the biggest; the save itself is held to 48 KB).
- Players only receive moves from players in their own world.
- `MAX_PLAYERS` caps the room (default 100).

Each game moves its own Imp, so this isn't cheat-proof movement. That's fine for walking around together. Anything that is worth something (drops, coins) stays on impz.club and Supabase (ACCOUNTS-AND-DATA).

## Saves (`saves.mjs`, step 1 of server saving)

A signed-in player's save is kept by the server, under their wallet, so it follows them to any device. Guests keep theirs on the device. The rules are in `docs/server_saving.md`; in short:

- After sign-in the game gets `{t: "cloud", wallet, rev, data}` (`data: null` = no save yet: the device's progress is claimed). It then sends `{t: "save", rev, data}` after changes, one at a time, and gets `{t: "saved", rev}` or `{t: "save_refused", why, rev, data}` with the server's copy, which it loads. Signing out sends `{t: "cloud", off: true}`.
- **Stale** saves are refused: `rev` must be the copy the server has, so an old window can't overwrite a newer one.
- **Too fast** saves are refused: skill XP, player XP, and worth (coins plus items at the merchant's price, `godot-game/data/prices.json`) may only grow as fast as play allows, refilled by real time since the last save. Selling just moves worth from items to coins.
- At most one write every 2 s per player; the last one waiting is written when the game closes.
- **Holder steps** (`docs/holder_progress.md`, Proposed): after sign-in and every 10 minutes the server reads the wallet's Impz from impz.club and sends `{t: "buffs", impz, settled, next_in}`. An Imp is settled once the server has seen it in the wallet for 24 hours; the first-seen times are kept in the save record (`meta.imps`).

Where saves live, set in the environment:

| Setting | Where |
|---|---|
| `SUPABASE_URL` and `SUPABASE_SERVICE_KEY` | The `game_saves` table. Run `supabase/scripts_to_run/03_game_saves.txt` once first. The key is the project's **secret** (service role) key: set it only in Render's **Environment**, never in the repo, the game or the website. |
| `SAVE_DIR` | One JSON file per wallet in that folder (local testing). |
| neither | Server saving is off. Games keep their saves on the device, as before. |

The start-up log says which one is in use. `node test/saves.mjs` (part of `npm test`) covers the rules, the Supabase calls (against a stand-in) and a whole sign-in, save and reload. When prices change in the game, run `godot --headless --path godot-game res://tests/test_prices.tscn -- --write` and commit `prices.json`; without the flag that test fails if the file is out of date.

## Ore events

Voidstone and stellarite veins don't grow in the world. The server rolls them as world events:

- Once a minute, each ore with no event running rolls its chance: voidstone 1 in 45 (about every 45 minutes), stellarite 1 in 120 (about every 2 hours). Nothing rolls while nobody is online.
- An event lasts 15 minutes. Its vein sits on one of 48 spots that every game works out the same way (`resource_landmarks.gd`), so everyone sees it in the same place.
- Every player is told when an event starts (`ore_event`) and when it ends (`ore_event_end`). Players who join during an event get it in their `welcome`.
- Mining is rolled by each game, so any number of players can mine one vein at once. The server doesn't hand out ore.

Testing: `EVENT_SCALE=600` speeds the clock up (a 15-minute event lasts 1.5 s), and `ORE_EVENT_NOW=void` starts one when the first player joins. `npm test` covers events too.

## Global chat

`{t: "chat", text}` from a player goes to everyone online aged 14 or over, in every world, as `{t: "chat", id, name, guest, text}`.
The server cleans the text (control and zero width characters removed, at most 200 characters) and runs it through
`chat_filter.mjs`, which uses the word lists in `godot-game/data/chat_filter.json` (the game checks with the same lists
first). Slurs, hate, sexist and self-harm abuse are refused with `{t: "chat_blocked", why: "filter"}`, and swearing is
starred out. More than 3 messages in 5 s (or two within 0.7 s) gets `{why: "slow"}`. The last 30 messages go to new
players in the welcome (`chat`). `node test/chat.mjs` (part of `npm test`) checks all of this.

## Run it locally

```sh
cd web-wallet
npm start            # builds Glyph, exports the game, runs this server on http://localhost:8060
```

Open http://localhost:8060 in two tabs. Desktop games join it too (`godot-game/config/server.cfg`). For a second player without a browser:

```sh
godot --headless --path godot-game -- --bot=60
```

That one walks in circles near the spawn for 60 s. `npm test` (in this folder) checks the room rules.

## Put it online (Render)

The beta runs on Render as one **Starter** web service, a fixed price of about $7 a month. It uses a ready-made image, so Render never has to build the game:

1. **GitHub builds it.** Every push to the default branch, or to `staging/multiplayer-beta`, runs `.github/workflows/beta.yml`. You can also start it by hand from **Actions → Beta → Run workflow**. It:
   - exports the game (a release build),
   - packs it with this server (`Dockerfile`),
   - pushes the result to `ghcr.io/joobajooba/club-impz-beta:latest`.
2. **Render runs it.** The service is set up once in Render's dashboard:
   - **New → Web Service → Existing Image**, with image URL `ghcr.io/joobajooba/club-impz-beta:latest`.
   - **Instance type: Starter.** Don't use Free: it sleeps after 15 minutes and drops everyone.
   - **Health check path:** `/healthz`.
   - **Region:** Frankfurt, the closest to the UK.
3. **Updates go out automatically.** Copy the service's **Deploy Hook** (Settings) into the repo secret `RENDER_DEPLOY_HOOK`. After that, each build tells Render to deploy itself.
4. **Optional: your own address.** In Render, open **Settings → Custom Domains** and add `play.impz.club`, then add the CNAME record it shows to impz.club's DNS. Render sets up HTTPS for you.

Keep it to one instance: the room lives in that instance's memory, so two instances would split the players. Deploying restarts the room, and players reconnect after a few seconds. `/healthz` reports `{ok, online}`.

## Capacity (`npm run load`)

The load test runs 100 players all walking at once for 20 s on this PC:

- **CPU:** about 2% of one core.
- **Delay:** moves arrive about 70 ms later (the 10-a-second tick is most of that).
- **Traffic:** about 18 Mbit/s goes out, which is about 8 GB an hour with all 100 moving nonstop. Real players stand still a lot and send nothing then, so it's much less in practice. Still, watch the traffic allowance in Render if many people play for hours.

The first visit downloads the game, about 115 MB. Returning players skip it unless the game changed.
