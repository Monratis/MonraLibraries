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
    local copper, fetchedAt = MonraAHData.Price(itemLink) -- per piece, or nil
end
```

## Publishing

`.github/workflows/publish.yml` runs twice a day (19:00 Warsaw time and 19:00 New York time, an hour before prime time). It needs the secrets `BLIZZARD_CLIENT_ID`,
`BLIZZARD_CLIENT_SECRET` and `CF_API_KEY`, the `## X-Curse-Project-ID` line in the `.toc`, and the repository
variable `PUBLISH` set to `true` for the scheduled runs to publish.
