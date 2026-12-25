# Notes for App Review

No account or login is needed. The app works as soon as it opens.

**What it is.** A live game with one shared world: one creature for all players, kept alive by one press a day from each of them. Native features beyond the button: a Home Screen widget, watch shifts by notification, a collection of numbered cards and badges, a daily worldwide vote, a shared wardrobe, a graveyard with statistics.

**Test world.** Review and TestFlight builds play in a separate test world, so nothing you do or buy touches the creature that real players see. Purchases behave exactly as in the real world.

**How to see a death and the revival purchase.** Settings (the gear) > "Test world: drain the battery". The creature dies within ten seconds. The dark screen then offers "Bring Kevin back" (consumable). The first revival of a creature is one life at the first price, the second one life at the second price. From the third on it takes several people: each buys one life ("Join the rescue"), and the creature comes back when five (later ten) have joined in time. A life that was not used, because the others did not come or someone else was faster, stays with the buyer, never expires, and is offered as "Use your saved life" the next time. A revived creature cannot die for one hour.

**Where the other purchases are.**
- Dress the creature for a day: the shirt icon > Wardrobe.
- Name a future creature: the gravestone icon > "Name a future creature".
- A candle (burns on the grave of a past creature for everyone to see, forever): the gravestone icon "Graves" > tap any grave > "Light a candle".
- Leaves (soft currency that decides which question the world votes on next): the globe icon > "Get 20 leaves".

All purchases are consumables. A purchase made without a stored choice (for example a name bought with an empty field after a reinstall) is kept on the server and can be used later.

**Names from players.** A name is shown to nobody until a person has approved it. Anyone can report a name: Settings > "Report a name", or the address on the support page. Reported names are removed within 24 hours.

**Notifications.** Asked for only after the player's first press, with an explanation. They are: a watch shift, the daily battery failure (never at night in the player's time zone), the death of a creature the player helped, a friend who joined through the player's link, the result of a submitted name, and a local reminder when the daily press is available again. No marketing.

**Data.** An anonymous token, the country derived from the connection, purchases, and anonymous usage events (Firebase Analytics). No tracking. "Delete my data" in Settings removes everything on the server and resets the analytics identity.

Support: dawnwell.app+dontletitdie@gmail.com
