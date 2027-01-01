# Monra - Libraries

Summary: Required by Monra addons: one settings hub in the Esc menu and auction house prices updated twice a day.

**Auction house prices for WoW Forever, delivered with your addon updates.** A small data and library addon used by
Monra - Quest Buddy, Monra - Who Won That and Monra UI, which all require it.

## What it does

- Adds a **Monra Addons** button to the Esc menu: one window with all your Monra addons and their settings.
- Ships the lowest current auction price of every item for **EU and US**, for each faction and ruleset
  (Normal, PvP, RP, RP-PvP), including items with random suffixes.
- The data is refreshed **twice a day**. Keep the addon updated to keep the prices fresh. Prices older than
  14 days are ignored.
- Provides the shared "Who does what" window, where Monratis' addons let you pick which one handles a feature.
- Works out of the box: no settings and no scanning needed.

## In game

| Command | What it shows |
|---|---|
| `/mlib` | which auction house data is in use and how old it is |
| `/mlib [shift-click an item]` | the price of that item |

## Who uses the data

- **Monra - Quest Buddy**: finds gear upgrades on the auction house before you have scanned it yourself.
- **Monra - Who Won That**: values loot when no price addon knows the item.
- **Monra UI**: values your bags.

Your own scans and price addons always come first.

When a Monra addon scans the auction house and you use Auctionator, the scanned prices are also written to
Auctionator's database. `/mlib auctionator off` turns that off.

## Good to know

- The addon does not automate anything, does not buy or sell, and does not send or collect any data about you.
- Free, MIT license. No paid features. [Source and bug reports](https://github.com/Monratis/MonraLibraries)

## For addon authors

```lua
if MonraAHData then
    local copper, at = MonraAHData.Price(itemLink) -- per piece and when the auction house was read, or nil
end
```

## Data source

Auction data is provided by **Blizzard Entertainment** through its official Game Data API. This addon is not
affiliated with or endorsed by Blizzard Entertainment.
