# Monra - Libraries

Shared data and tools for Monratis' WoW Forever addons (Monra - Quest Buddy, Monra - Who Won That, Monra - EasyBags).

- **Auction house prices** for EU and US, every faction and ruleset, published twice a day. Keep the addon
  updated to keep the prices fresh; data older than 14 days is ignored.
- The shared **"Who does what"** window of those addons.
- **Monra Addons** hub: a button in the Esc menu (or `/mlib hub`) with every Monra addon and its settings.
- `/mlib` shows which data is in use, `/mlib [item link]` the price of an item.

Auction data is provided by **Blizzard Entertainment** through its Game Data API. This addon is not affiliated with
or endorsed by Blizzard Entertainment.

## For addon authors

```lua
if MonraAHData then
    local copper, at = MonraAHData.Price(itemLink) -- per piece and when the auction house was read, or nil
end
```

```lua
-- an addon that scans the auction house hands its prices over (key -> copper, "123" or "123+12754"):
if MonraAHData and MonraAHData.Submit then pcall(MonraAHData.Submit, prices, time()) end
```

`Submit` returns `false` for a scan older than the kept one. The library stores the scan, answers `Price` with it when it is newer than the published data, and writes plain
items into Auctionator's database (`/mlib auctionator off` stops that). It never scans the auction house itself and
never pretends to be another addon. Who does what across addons: `INTEGRATION_CONTRACT.md` ("Auction prices").

## Publishing

`.github/workflows/publish.yml` runs twice a day (asked for at 14:17 Warsaw time and 14:17 New York time; GitHub starts them hours late, the aim is to be out before prime time). It needs the secrets `BLIZZARD_CLIENT_ID`,
`BLIZZARD_CLIENT_SECRET` and `CF_API_KEY`, the `## X-Curse-Project-ID` line in the `.toc`, and the repository
variable `PUBLISH` set to `true` for the scheduled runs to publish.

A missing or nearly empty answer for a faction house (items or commodities) stops the release. To only fetch and check the
data: `gh workflow run publish.yml --ref <branch> -f dry_run=true`.
