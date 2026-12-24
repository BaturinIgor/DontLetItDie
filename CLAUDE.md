# Rules

- The server decides everything: time, presses, death, purchases. The app only shows it. Use `Game.now`, never the phone's clock.
- `server/src/rules.ts` holds the game rules. The timer follows the number of players: about one death every five days at any crowd size.
- `World` runs on one thread, but every `await` lets other requests in. Verify first, then read fresh rows and change them without an `await` in between.
- A purchase is finished in the app only after the server has recorded it. A buyer who is too late keeps the life (`credits`).
- Badges: the server awards them (`badgesFor` in `rules.ts`, `award` in `world.ts`), the app holds title, text, rarity and symbol (`Badges.swift`). The keys must match. Only `necro` may depend on a purchase.
- Outfits: keys in `rules.ts` and `Outfit` in `World.swift` must match. Free ones open with the world's presses of all time, bought ones are worn for 24 hours in the order they were paid.
- Cards: whoever saved a creature gets its numbered card, the last to press holds the only "last hope". One golden moment a day at a secret time: its time never leaves the server. Cards and the golden moment are never for sale.
- Votes: exactly one a day. Leaves go into a pool, the richest question is asked next. Only fixed questions and options, never text from players. Leaves buy the question, never the result: one player, one vote.
- Every paid name is approved by a person: `GET /admin/names`, then `POST /admin/names/<id>` with `{"ok":true}` or `{"ok":false}` and the header `Authorization: Bearer <ADMIN_KEY>`.
- No player names, no chat, no exact location. Other people are only "someone in Norway".
- Humour stays in the texts. No guilt about real death, illness or self-harm.
- UI text: English literals, no "…", nothing under 12 pt, touch targets from 44 pt, Dynamic Type.
- Screens for tests and screenshots: launch argument `-demo <scene>`, see `DemoAPI.swift`.
- No `NSPrivacyTrackingDomains` key in the privacy manifest. iPhone only.
- Server: `cd server && npm ci && npm test`. The app builds in GitHub Actions.
- The server must stay cheap: `/v1/state` is asked all the time, so it may not write anything or read a number of rows that grows with the crowd. The widget looks once an hour.
