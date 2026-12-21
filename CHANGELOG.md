# Changelog

## 0.9.0 — 2026-12-21

- Open **Professions** and pick a profession to see everyone who has shared it. The number beside each profession counts matching guild members.
- Members appear in descending order of current skill, with ties sorted by name. The highest-skilled member's book opens first. Select anyone in the list to browse their recipes.
- Member search and **Party only** narrow the profession counts and rankings together. Offline guildmates keep their last shared skill and recipes.

## 0.8.3 — 2026-12-10

- Guild officers and the guild master can select **Remove player** on the Blacklist tab. The confirmation shows the player's full name and how many notes will be removed. Removing the player also clears their active party warning.
- Update to 0.8.3 to receive removals. Guildmates who were offline can catch up with **Sync now** while an updated officer with the removal is online. An older copy of a report cannot restore it after the removal has synced.
- This release also includes the chat shortcut from 0.8.2. Right-click a character's name and choose **Add to Börjes blacklist** to add or edit your note.

## 0.8.2 — 2026-11-30

- Right-click a character's name in chat and choose **Add to Börjes blacklist** to open the guild report form with their full name filled in. Enter a reason and click **Save note** to share it.
- If you have already reported that player, the form opens your existing reason for editing. Switching between players keeps unfinished notes separate.

## 0.8.1 — 2026-11-29

- Show a dismissible warning when a player on the guild blacklist joins your party or raid subgroup. The popup includes the reason and reporting guildmate and lets you read other notes for that player.
- Check your current group at login and when the first report arrives during a party. A dismissed warning can appear again after the player leaves and rejoins.

## 0.8.0 — 2026-11-29

- Add a guild-wide **Blacklist** page. Any guild member can enter a player's full name and a reason. Reports show who added them, and guildmates can add independent notes about the same player.
- Save notes separately for each guild and share them with other 0.8.0 clients. Joining or returning members can catch up from an online guildmate who has a copy.

## 0.7.0 — 2026-11-22

- Open the guild ledger in a larger, movable window with `/bm` or the minimap bear. It remembers its position, fits smaller displays, and leaves guild chat and the roster available.
- Browse guildmates’ professions and trained recipes, including their last shared books while offline. Recipes follow the category headings and order from the profession window. Search the selected book by recipe name, spell ID, or category.
- After updating, open each of your profession books and use **Sync now** to share its categories. Existing recipe lists remain readable.

## 0.6.0 — 2026-11-21

- Add a Professions tab to the guild ledger. Select a member to see their
  profession skills and search the recipes they have learned.
- Record recipes from your own opened crafting books. Share them on the existing
  guild sync schedule or with **Sync now**, and browse the last received
  collection while the crafter is offline.
- Keep profession data separate from gear and quest snapshots so guildmates on
  0.5.0 can continue exchanging those snapshots while they update.

## 0.5.0 — 2026-11-15

- List all 35 Forever dungeons and wings, including all nine new dungeons.
  Expand coverage from 24 quests to 359 known dungeon quest IDs.
- Add a scrollable dungeon list and Previous/Next quest pages; longer lists and
  partial final pages are usable without hiding quests. Hover names for full titles.
- Share quest status by ID in schema-3 snapshots so reordered catalogs and quests
  shared across wings cannot shift progress onto the wrong quest. Read older
  schema-1/2 snapshots and preserve existing gold, gear, XP and PvP history;
  quests absent from those snapshots remain Unknown.
- Check known class restrictions. Build quest display rows only for the dungeon
  being viewed, and keep transmissions bounded by omitting redundant status text.
  Sync schedules and the saved heartbeat setting are unchanged.

Guildmates must update to 0.5.0 and reload for two-way sharing; earlier versions
cannot read schema-3 snapshots. Quest coverage is based on the known catalog in
ForeverDungeonJournal 2.0.5, not a guarantee that every server quest is documented.

## 0.4.0 — 2026-11-14

- Show XP progress below the character details in Gear: current/required XP,
  percentage, next level and a bar. Hover for remaining XP and snapshot age.
  Hide the section at level 60; unavailable XP is explicitly unknown.
- Capture local XP on player XP/level events and normal snapshot refreshes.
  XP-only events coalesce without rescanning gear/quests or sending extra traffic.
- Include XP in validated schema-2 snapshots and preserve old saved history.
  Older schema-1 snapshots remain readable, with no invented XP. Progress from
  an earlier level is hidden when the guild roster reports a newer level.

Guildmates must update to 0.4.0 and reload for two-way sharing: older versions
cannot decode the new snapshot schema. Sync intervals remain unchanged.

## 0.3.8 — 2026-11-11

- Fix sync stopping before sending when Forever reports an outgoing restriction
  flag even though the normal addon-message API works. Sending now uses the
  actual API result, retaining throttling, bounded retries and lockdown errors.
- Default the optional heartbeat to 15 minutes for missing or invalid settings.
  Existing choices, including Off, are preserved.
- Add `/bm selftest`, a manual 15-second solo diagnostic for local profile
  decoding, actual send results, and guild/self-whisper echoes. It tests both
  full-name formats and sends at most three tiny hidden test messages.
  `/bm selftest report` repeats the locally saved result.
- Expand `/bm debug` with the actual send result, advisory restriction flag and
  own-echo count. Self echoes are never counted as another member's snapshot.

Validation: 391 automated checks, four startup scenarios and Lua 5.1 syntax
checks passed. Live testing confirmed complete outgoing transfers and their
self echoes. Delivery between different accounts remains unverified.

Guildmates should install this version and reload before testing shared data.
