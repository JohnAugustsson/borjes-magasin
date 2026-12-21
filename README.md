# borjes-magasin

A dependency-free WoW Forever guild ledger, **version 0.9.0**, for Interface 16001.
The roster and statistics now come from the client and guild addon messages.
There are no built-in fictional members or statistics.

## Install and share

Copy the `borjes-magasin` folder into `_forever_/Interface/AddOns/`, enable it,
and `/reload`. Give the same ZIP to guild members and have them do the same.
Each character shares only its own snapshot on WoW's hidden **GUILD addon
channel**. Members without this addon receive no visible chat messages.
No companion application, account, web service, HTTP call or external database
is involved.

Open the ledger with `/bm`, `/borjes`, `/borjes-magasin`, or the minimap bear.
Drag the title bar to move it. The ledger remembers its position and fits
smaller screens. Press Escape or click the close button to dismiss it.
Use `/bm reset` to center the window and clear the filters.

### Guild blacklist

Open **Blacklist**, enter a player's first name and surname, and add a reason.
You can also right-click their name in chat and choose **Add to Börjes blacklist**.
The form fills in both names and focuses the reason field. If you have a saved
note for that player, you can edit it here. Click **Save note** when ready.
Any guild member can contribute, including reports about players outside the guild.
Adding the same player again updates your own note. Other members' notes about that
player remain visible with their authors. Each guild keeps its own list.

The guild master and ranks with WoW's **Is Officer** permission can choose
**Remove player** on any of that player's reports. The confirmation counts every
note about the player, including notes hidden by your search. Confirming clears
those notes and any active party warning. A guildmate can still add a fresh report.

Guildmates need version 0.8.3 or later to receive removals. If you missed one
while offline or sharing was paused, use **Sync now** with sharing enabled while
an updated officer who has the removal is online. Each client remembers synced
removals across reloads so receiving an older report cannot bring it back.
Each guild can retain removal records for 1,000 distinct players. At that limit
the addon reports that the removal could not be saved and leaves the notes intact.

When a listed player is in your party or your five-player raid subgroup, a popup
shows the reason and who reported it. Use **Next note** to read other reports.
**Dismiss** acknowledges that player for this visit. If they leave and rejoin,
you get a fresh warning. Warnings also work with the ledger closed and guild
sharing paused, using the notes already saved for your guild.

Notes are saved locally and shared with guildmates running 0.8.0 or later over the
guild addon channel. Guildmates can pass on saved reports while the original author
is offline. **Pause sharing** lets you keep adding notes locally. Resuming sharing
or using **Sync now** reconciles copies. Each guild retains its 1,000 most recent
notes. The list is informational and does not change your in-game ignore list.

### Guild professions

Open **Professions** and choose a profession on the left. The number beside
each profession counts matching guildmates. The middle column lists them by
current skill, highest first, with ties sorted by name. Member and class
search and **Party only** update both the counts and the rankings.

The highest-skilled member's recipe book opens first. Pick another name to
browse that member's recipes on the right. Recipes follow the category
headings from the crafter's profession book. Type a recipe name, spell ID,
or category into the recipe filter. A member can appear in the rankings
before they share a recipe book.

Open each of your own crafting books with the profession filters cleared,
then click **Sync now** to share the latest collection. The regular sync
schedule also shares profession updates. Guildmates can browse your last
shared collection while you are offline.

Version 0.6.0 can share recipe lists. To share their native categories,
each crafter needs 0.7.0 and must open their books again. Older lists
remain searchable while you wait for updated snapshots.

Sharing starts enabled. **Pause sharing** stops sending and receiving; local
tracking continues. Existing copies on other players' computers remain there.
**Sync now** asks online addon users to publish their own latest snapshot.
Discovery requests are limited to one every 30 seconds. A snapshot takes several
seconds to arrive because messages are queued and throttled.

Version 0.3.6 fixes Forever's **first name + surname** identities. For example,
`Suer Fisk` is one character; `Fisk` is a surname, not a realm. The self row,
guild roster, party/raid filter, PvP names and addon-message senders retain both
words. Spaced and hyphenated full names match the same character, while people
sharing only a first name or surname stay distinct. Incomplete names are never
matched by guessing. This replaces the incorrect realm assumption in earlier
versions, which could show the player twice and reject party/sync matches.
Existing local history is retained, and cached full-name entries with the old
extra suffix migrate to the corrected identity, keeping the newest snapshot.
Guildmates should update too so both clients handle names correctly.

**Sync now** immediately shows **Sync queued**, then packet progress and a count
of received guild snapshots. Once your own snapshot is sent, it shows **Waiting
for guild replies** or **No guild replies received** after 90 seconds without
a response. This does not claim other members have received your data or that
they lack the addon. Paused sharing, missing guild membership and client message
restrictions are shown explicitly. Progress updates do not rebuild the roster.

Use `/bm debug` for live sync and party-filter diagnostics.
The local report records the running version, queue state, packet counters,
rejection reasons, actual send result, advisory restriction flag, API errors,
and the guild/party names used for matching. Own echoes are counted separately
from accepted guild snapshots.
It saves to `BorjesMagasinDB.lastSyncReport` on `/reload` or logout, never to guild
chat. The event history is capped at 24 entries and contains no snapshot payloads.
An error in a send timer now stops the queue with a visible error instead of
leaving it stuck on “Sync queued”; a manual request can retry. A client restriction
is recorded and remains visible after retries expire, rather than being replaced
with a generic timeout. Correct names cannot override a client message restriction.

Version 0.3.8 fixes an early-send check: a local Forever 1.60.1 test
reported the outgoing restriction flag as true while the ordinary send API
returned Success (0) and the GUILD/self-WHISPER probes echoed back. Normal sync
now records that flag for diagnostics and uses the actual send result, retaining
throttling, bounded retries and actual API lockdown handling. Self echoes do not
prove delivery between accounts; that remains a separate live check.

The **Settings** tab offers a heartbeat of **Off, 5, 10, 15 or 30 minutes**.
As of version 0.3.7 it defaults to **15 minutes** when no valid choice is saved.
Existing choices, including **Off**, are preserved. The choice is saved for this
account. Changing it starts a new interval and
cancels any unfinished heartbeat transfer. Pause sharing also stops heartbeats;
resuming starts a fresh interval without an immediate broadcast.

Login/reload and logout still sync when the heartbeat is off. Guildmates' login
or manual requests can also receive your latest snapshot. A heartbeat publishes
only your own snapshot; it does not ask the entire guild to send theirs.
Logout starts a paced transfer during the countdown, then attempts any remaining
data at final logout. This is **best effort**: an instant exit, disconnect or
client throttle can prevent delivery. Your own latest data is still saved locally
on normal logout/reload. Canceling logout stops its unfinished transfer.

## What is shown

- **Guild roster:** actual members, including members with no received snapshot.
  Unknown values are marked Unknown/No snapshot, rather than zero. An offline
  member keeps the last snapshot received on this computer. Lack of a snapshot
  does not prove the addon is absent. The party filter uses your actual party,
  or your five-person subgroup in a raid; only guild members appear, plus you.
- **World PvP:** personal or own-pet killing blows observed through `PARTY_KILL`
  while outside instances. Non-gray enemies at your level minus five or higher
  count as qualifying; gray enemies count as ganks. Lower non-gray enemies are
  out of range. Unknown/secret levels or missing gray classification remain
  unclassified. Enemy identity/level must have been observed on a target,
  mouseover or nameplate within 30 seconds. Duplicate death events within five
  seconds are ignored. Battlegrounds, arenas and all other instances are
  excluded. Counters begin when this live version is first used; historical
  kills cannot be reconstructed. Last 7 days means the current UTC day and six
  previous UTC days. All time survives reloads and guild changes.
- **Dungeon quests:** all 35 dungeons and wings, including Forever's nine new
  dungeons, with 359 known dungeon quest IDs. Scroll the dungeon list and use
  Previous/Next to view four quests at a time. Hover headings for full names.
  Completion, log presence, ready-to-turn-in status and objective progress come
  from each character's quest APIs. Known class/faction/minimum-level restrictions
  and the previously verified hard prerequisites are checked. "Not in log" does
  not assert availability; undocumented prerequisites are not guessed. Quest
  coverage follows the known journal catalog, not every possible server quest.
  Quests shared across dungeon wings display the same recorded progress.
- **Gold:** copper-accurate personal balances, known-balance totals/averages,
  and the last observed balance on each of the past seven UTC days. Unobserved
  days stay blank/Unknown. No bank inventories or transaction history is read.
- **Gear:** all 19 equipped inventory slots, preserving item strings including
  enchants and modifiers, with normal item tooltips. Empty and unknown slots
  are distinct. Item names/icons load from the receiving client's item cache.
  Characters below level 60 also show current/required XP, a percentage and a
  progress bar toward their next level. Hover it for remaining XP and snapshot
  age. Level 60 characters have no XP section. Missing XP stays unknown, and a
  newer guild-roster level hides progress from a previous-level snapshot.

Gold, equipment, quests and XP update locally on their relevant client events.
XP events are combined into a lightweight update that avoids rescanning equipment
and quests. They do not trigger a broadcast or add a repeating timer.
Opening the character pane also refreshes your local snapshot. These updates,
PvP kills, zoning and roster changes do not trigger a broadcast. Login, logout,
manual requests and an optional heartbeat are the sync points. Data is captured
again before sending. Each view shows snapshot age; guild roster online status
is separate from snapshot freshness.

Two users need to be online in the same guild at overlapping times to exchange
snapshots. This version does not relay third-party profiles, so a newly installed
client cannot recover offline members' snapshots from another guild member.
Members report their own counters; this is a cooperative guild ledger, not a
server-authoritative anti-cheat leaderboard. Client restrictions are respected
and reported in the panel; they never trigger a visible-chat fallback.

## Performance and local profiling

Version 0.3.2 defers roster rendering while the ledger is closed, combines
visible update bursts into one refresh, resolves gear only for the member being
viewed, and caches item metadata. Unrelated item-cache events no longer rebuild
the roster. Pending item reads are throttled and refresh when that item loads.

Version 0.3.3 removes idle sync polling, the 30-second background capture and
change-triggered broadcasts. A send timer runs only while a transfer is queued;
failed requests stop retrying after two minutes. The heartbeat uses one timer per
chosen interval. With heartbeat off and no transfer queued, sync does no idle
work. Frame sampling runs only during a performance capture.

The first login after a version upgrade records a **120-second local profile**.
It stops automatically and saves a compact report in `BorjesMagasinDB.lastProfile`.
`/bm profile report` prints it in your own chat window. `/bm profile start` starts
another two-minute capture; `/bm profile stop` ends it early and displays results.
Logout/reload also saves a partial capture.

The report records function call counts, total/average/worst milliseconds, event counts,
and frames taking longer than 50 ms. Function timings include nested calls and
must not be added together. Total means all calls across the entire capture,
not milliseconds per frame; worst call is one invocation. Frame delays describe
the whole client, so they do
not establish that this addon caused every slow frame. The profiler does not
change WoW's global `scriptProfile` setting, collect messages/member details, or
send results to guildmates or any server.

## Solo sync diagnostic (0.3.8)

After installing, `/reload`, run `/bm selftest` and wait 15 seconds. The report
separates local profile codec validation, the actual send API return value, and
an observed echo. It records raw returned sender names and whether they match
your full character identity. `/bm selftest report` repeats the latest report.
Use `/reload` afterward to write `BorjesMagasinDB.lastSelfTest` to SavedVariables
for local inspection; a reload during the test marks it interrupted.

The test makes at most three tiny, hidden addon-message attempts, one second
apart: one GUILD probe and self-WHISPER probes addressed as `First Last` and
`First-Last` on Forever. It uses a separate `BorjesDebug1` prefix containing only
a unique test token, without gold, gear, quest data or synthetic members. No
guildmate needs to install anything. A missing guild skips that probe. There are
no retries or idle polling, and repeat runs have a 60-second cooldown.

The restriction flag is recorded, then the ordinary send API is called once per
probe so we can compare the flag with its actual behavior. Client/server
restrictions remain enforced. This manual diagnostic can run while sharing is
paused; it leaves that preference and the 15-minute default heartbeat unchanged.
Normal guild sync also uses actual API results as of 0.3.8, with its
existing throttling and bounded retry policy.

API Success means acceptance, not delivery. A missing GUILD echo alone is
inconclusive because self-echo behavior may differ from delivery to other
players. A self-whisper echo confirms only the self route, not GUILD delivery or
cross-account delivery. The codec test uses your actual local snapshot through
the production pack/unpack functions; it does not simulate a second live client.

## Commands and storage

- `/borjes`: toggle the guild ledger.
- `/borjes sync`: refresh your data and request online members' snapshots.
- `/borjes share`: pause/resume guild data sharing.
- `/borjes reset` centers the ledger and clears the member, party, recipe and blacklist filters.
- `/borjes help`: show commands.
- `/bm selftest`: run the manual solo diagnostic.
- `/bm selftest report`: repeat the last solo diagnostic report.

`BorjesMagasinDB` saves UI preferences, each local character's snapshot and
counters, and received snapshots and blacklist notes separated by guild and realm. Data for former
guilds is not displayed or sent in a new guild. Old prototype preferences migrate;
fictional data was never saved and is not carried into the live roster.
Normal WoW logout/reload writes SavedVariables; an abnormal client termination
can lose changes made since the last save.

The teddy-bear icon is the Börjes Magasin Discord server image, chosen by the
user. The original is in `assets/discord-server-icon.webp`; the runtime texture
is `Textures/MinimapIcon.tga`. Its PNG copy is in the user's Downloads folder.

## Implementation and protocol

`Data.lua` contains the curated quest catalog and view model; `Capture.lua`
collects local data and resolves guild/party membership; `Codec.lua` implements
bounded length-prefixed arrays/strings; `Sync.lua` implements versioned discovery,
chunk assembly and rate-limited sends. `UI.lua`, `Guild.lua` and `Core.lua` handle
the standalone ledger, its launch controls and game events.

`Blacklist.lua` stores one current note per player and author within each guild.
`BlacklistWire.lua` compares a fingerprint of the list and replays saved reports
through the guild channel when guildmates' lists differ. Forwarded reports retain the author
recorded in the original guildmate's copy.

Prefix `BorjesMagasin1`, protocol 1: `1|H` requests snapshots;
`1|S|transfer-id|part|count|chunk` sends a snapshot. Chunks contain at most 180
bytes, total snapshots at most 16,000 bytes, with no more than one packet per
0.4 seconds during ordinary transfers. Final logout makes one bounded synchronous
attempt and stops on the first send failure, since later timers cannot run.
Receivers accept only current guild-roster senders on the GUILD
channel; payloads cannot choose a profile owner. Complete snapshots undergo
schema, size, numeric, timestamp, text and item-string validation. There is no
`loadstring`, received code execution, or arbitrary hyperlink execution.
One assembly per sender, at most 64 concurrent assemblies, expires after 90
seconds. Missing chunks leave the previous complete snapshot intact; a later
enabled heartbeat, login or manual sync can repair the loss. Guild changes discard
pending traffic and restart a configured heartbeat interval; they do not send an
immediate snapshot. Expired incoming assemblies are cleaned up on the next message.

Version 0.5.0 uses snapshot schema 3 with quest IDs rather than positional
catalog entries. It reads older schema-1/2 snapshots and saved history, leaving
new quest statuses unknown; schema 1 has no XP. Older addon versions cannot read
schema 3, so guildmates must update to 0.5.0 and reload for two-way sharing.
Unknown future quest IDs are ignored after validation, and duplicate IDs are
rejected. Only active objective text is transmitted. If a snapshot would exceed
16,000 bytes, optional objective text is omitted while retaining all statuses.
The transport and sync schedule are unchanged; XP, quests, gear and gold use the
same complete snapshot. Quest display tables are created only for the selected
dungeon, rather than for every dungeon for every guild member.

Forever API references:
[chat](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatInfoDocumentation.lua),
[chat result enums](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ChatConstantsDocumentation.lua),
[club roster](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/ClubDocumentation.lua),
[quest log](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/QuestLogDocumentation.lua),
[unit events](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/UnitDocumentation.lua),
[session events](https://github.com/Gethe/wow-ui-source/blob/forever/Interface/AddOns/Blizzard_APIDocumentationGenerated/SystemDocumentation.lua).
Dungeon names, quest IDs/names and class/faction/minimum-level facts were checked
against the installed ForeverDungeonJournal 2.0.5 data on 2026-11-15. The original
24-quest catalog's verified prerequisites are retained. The bundled catalog
contains game facts only and does not require DungeonJournal or Questie at runtime.

## Verification

GitHub Actions runs the automated checks and builds an installable ZIP on every
branch push, pull request and manual workflow run. Download the `addon-package`
artifact from the run and extract its inner `borjes-magasin-<version>.zip`.
These runs **do not upload a version to CurseForge**.

To run the same checks and build locally (Python 3.10+ and Lua 5.1 required):

```sh
bash tools/check.sh
python3 tools/package.py
```

Output goes to `dist/ci/`. The ZIP contains only TOC-listed runtime files, the
minimap icon, README and changelog. It excludes tests, repository configuration,
local reports and SavedVariables.

### Publishing a future version

The repository secret `CF_API_KEY` must contain a CurseForge author API token.
Keep it in GitHub **Settings → Secrets and variables → Actions**, never in a
file or workflow. The token is exposed only to the tag upload step.

1. Update the version in the TOC, `Data.lua` and the introduction above, and add
   that version's section to `CHANGELOG.md`. Commit and push the changes.
2. Wait for the ordinary branch build to pass and inspect its ZIP if needed.
3. Create and push a **new** tag exactly matching the addon version, such as
   `v0.3.9` when the addon version is `0.3.9`.

A new `v*` tag push runs the checks, verifies the tag/version/changelog match,
then uploads the ZIP to CurseForge project **1796534**, for **WoW Forever 1.60.1**.
Uploads keep the project's **Beta** classification (`-alpha.N` versions use
Alpha) and publish after CurseForge processing/review. Change the mapping in
`tools/package.py` deliberately when moving to another client version or Stable.
No GitHub Release is created. Branch pushes, pull requests and **Run workflow**
remain safe ways to test the build, even when the API secret is configured.

Version 0.3.8 was uploaded manually before this workflow existed; do not tag it
just to test the integration. Do not rerun a successful upload or move an old
tag. If an upload times out, check CurseForge's files page before retrying to
avoid duplicate files. Retrying a failed upload job is available after resolving
its error; a newly successful upload is still subject to CurseForge review.

### Individual checks and optional UI previews

Run from this project directory:

```sh
luac5.1 -p borjes-magasin/*.lua
lua5.1 tests/test.lua
lua5.1 tests/sync.lua
lua5.1 tests/performance.lua
lua5.1 tests/settings.lua
lua5.1 tests/realm.lua
lua5.1 tests/surnames.lua
lua5.1 tests/diagnostics.lua
lua5.1 tests/selftest.lua
lua5.1 tests/xp.lua
for scenario in preloaded late failed combat; do lua5.1 tests/bootstrap.lua "$scenario"; done
python tests/render_mock.py
```

Tests exercise independent client environments connected through simulated addon
packets: discovery, full gear/quest/gold/counter transfer, throttling, reordered
and missing chunks, malformed input, sender validation, reload persistence,
sharing pauses, client restrictions, guild changes and date rollover. Capture
checks include quest states, money/equipment/character-pane events, restricted
values, gray and qualifying kills, unknown levels, own pets, duplication and
instance exclusion. A 203-member stress test checks lazy gear reads, hidden-window inactivity, coalesced updates, item-cache invalidation, and the profiler lifecycle. UI tests retain filtering, sorting, tooltips, empty rosters,
widget reuse, minimap placement, standalone window positioning, independent guild navigation,
and opening with the native guild UI disabled or during combat. Mock previews are not in-game screenshots.
Forever surname tests reproduce the split unit-name API results and spaced guild
roster observed in the actual client. They check one self row, party/raid filters,
same-first-name and same-surname members, accented names, spaced/hyphenated senders,
two-client exchange, incomplete-name rejection, and saved-history/cache migration.
Separate compatibility tests retain conventional Name-Realm handling for clients
without regional names. Timer-error tests cover stopped queues and manual recovery.

Actual server delivery still requires two online guild members with this version:
reload both clients, open `/borjes`, use Sync now, wait for snapshots, then change
gear/gold, sync manually or wait for an enabled heartbeat, and verify the receiving view. Test a known world-PvP killing blow and
quest update as well. Automated tests cannot prove live server behavior.
