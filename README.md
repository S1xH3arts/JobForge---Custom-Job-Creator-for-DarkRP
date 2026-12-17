# JobForge

Lets players make and buy their own DarkRP jobs in game. No restarts, no editing jobs.lua every time someone donates.

**[Get it on the Steam Workshop](https://steamcommunity.com/sharedfiles/filedetails/?id=3857838022)**

This is a beta, so if something breaks open an issue with the red error from your console and I'll sort it.

## What players can do

- Make a job: name, colour, weapons, model, health, speed and more
- Paste a Workshop link to use any player model
- Share jobs with friends, or make them pay for their own spot
- Edit it whenever, turn it on and off, or sell it on the marketplace

## What you can do

- Change everything from an in game admin panel, no config files
- Whitelist/blacklist weapons and categories by rank or SteamID
- Approve jobs before they go live, ban Workshop addons
- VIP perks, staff permissions, rentals, logs, Discord webhook
- Use JobForge credits, DarkRP cash, Pointshop 1/2 or your own currency

Picks up M9K, CW2, FA:S2, ArcCW, ARC9 and TFA guns if you have them.

## Setup

Needs [DarkRP](https://github.com/FPtje/DarkRP).

1. Subscribe on the Workshop, or download this repo and put the `jobforge` folder in `garrysmod/addons`
2. Restart the server
3. Look at the floor where you want the NPC
4. Type `!jfadmin` and follow the setup

Don't run the Workshop version and the folder at the same time.

## Commands

| Command | What it does |
|---|---|
| `!jfadmin` | Admin panel |
| `!jobforge` | Player menu |
| `jobforge_givecredits "SteamID" amount` | Server console, for donation stores |
| `jobforge_hud 0` | Hide the credits HUD |
| `jobforge_downloads 0` | Don't download Workshop models |
