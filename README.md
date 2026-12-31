# WubEx

Summons, food/water (Portals Soon) and lockpicking services for **WoW: Forever**, in one addon.

WubEx is a modified fork of [Wuber](https://github.com/WuberAddon/wuber) by Anita Lift.

## Thank you, AnitaLift

WubEx exists because of your work. You built Wuber, its network and its community, and you shared it openly. Thank you! This project aims to keep it alive for the players who enjoy it.

## Features

- **Warlock summons:** see which Warlocks are online, where they are and their price, and request a summon. Warlocks can drive.
- **WubEx Eats:** Mages deliver conjured food and water.
- **Picklock (new):** find a Rogue to open your lockbox, or offer the service yourself. Ported from LockSmith Express.

WubEx uses the same network as Wuber and LockSmith Express, so their users and WubEx users can still see each other.

## What we are working on

- Testing and polishing the first release.
- A Mage portals tab (planned).

## Messages and privacy of your chat

- Yell, Trade and Say messages are never sent automatically: you always press Enter.
- Automatic whispers are off until you turn them on.
- There are no paid or founder ranking privileges.

## Install

1. Download the zip.
2. Put the `WubEx` folder in your `Interface/AddOns` folder.
3. Disable Wuber and LockSmith Express, so they do not run at the same time.

Commands: `/wubex` (or `/ride`), `/picklock`, `/picklock ad`.

## Credits and license

- Based on Wuber 4.2.0, Copyright (c) 2026 Anita Lift, GPL-3.0-only.
- Changes by Sogoten, from 2026-12-31. WubEx is not made or endorsed by the Wuber author.
- Picklock is ported from LockSmith Express (MIT), Sogoten's own addon.
- Wuber's textures keep the MIT License. See [NOTICE](NOTICE) and [LICENSE](LICENSE).

## How ranking works (summons)

- Open drivers come first, then busy, then paused. Drivers seen directly come before drivers only reported by others.
- A driver who did not answer you or turned you down moves lower.
- Then the listed price, cheapest first. A lowered price counts for the order after 3 minutes.
- A free driver ranks as the cheapest only after staying Free for 3 minutes.
- Each rider ahead or waiting counts like a 15% higher price (up to 2 ahead and 4 waiting).
- When WubEx picks for you, fares within about 1g of the cheapest (and at most 1.5 times it) share riders. 
- The smallest listed fare is 50s. Nobody can buy a position.
- Service names cannot contain links or sales words such as "gold" or "sell".
- If someone mentions Wuber in public chat, WubEx may send them one hidden addon message to find out if they are driving.
- Wuber founder characters are still used to help find drivers on the network.
