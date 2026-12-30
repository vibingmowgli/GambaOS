<p align="center"><img src="docs/logo.png" width="120" alt="GambaOS logo"></p>

<h1 align="center">GambaOS</h1>

<p align="center">A phone and a laptop inside World of Warcraft, full of party games for you and your group.</p>

<p align="center">
  <a href="https://github.com/vibingmowgli/GambaOS/releases/latest/download/GambaOS.zip"><img src="https://img.shields.io/github/v/release/vibingmowgli/GambaOS?label=Download%20GambaOS&style=for-the-badge&color=2ea043" height="44" alt="Download the latest version of GambaOS"></a>
</p>

<p align="center">
  <a href="https://github.com/vibingmowgli/GambaOS/releases/latest/download/GambaOS.zip"><b>⬇ Download the latest version (zip)</b></a>
  &nbsp;·&nbsp; <a href="#install">How to install</a>
  &nbsp;·&nbsp; <a href="https://github.com/vibingmowgli/GambaOS/releases">All versions</a>
  &nbsp;·&nbsp; <a href="CHANGELOG.md">What's new</a>
</p>

![Wailing Caverns](docs/caverns.jpg)

Open it with `/gamba`, invite your party with a click, and play together while you wait for the next pull. Play just for fun, or set a buy-in and play for in-game gold.

**The addon never moves any gold.** It only keeps count of who owes whom, and players settle up themselves in the normal trade window. It has nothing to do with real money.

Made for **World of Warcraft: Forever**.

## Games

All games are for 2 to 5 players, and bots can fill the empty seats.

| Game | How it works |
|---|---|
| **Booty Bay Blackjack** | One player is the house, with their own bank and their own bet limits. The others hit, stand, double and split against them. |
| **Scholomance Roulette** | A European wheel with one zero. Everyone gets 100 new chips each spin and bets in secret. Best score after five spins takes the pot. |
| **Gate of Scholomance** | A five-reel slot with wild symbols, portals and a bonus round where you choose which doors to open. |
| **Wailing Caverns** | A six-reel slot with up to 4,096 ways to win. Eggs hatch into wilds and raise the multiplier, and three banners give free spins. |
| **Death Roll** | Roll from 1 to the last number. Roll a 1 and you're out. The last one standing takes the pot. |
| **Candy Slots** | Matching candy bursts, new candy falls in, and chains keep scoring. |
| **Greedy Goblin** | A push-your-luck party game with an angry goblin. |

| | |
|---|---|
| ![Scholomance Roulette](docs/roulette.jpg) | ![Gate of Scholomance](docs/gate.jpg) |
| ![Death Roll](docs/deathroll.jpg) | ![Candy Slots](docs/candy.jpg) |

![Booty Bay Blackjack](docs/blackjack.jpg)

## Tournaments

The party or raid leader can start a tournament for 4 to 40 players. Everyone in the group with GambaOS is signed up automatically.

- **You choose:** which games to play, a free tournament or a buy-in, extra gold in the pot, and how it is split between the top 1 to 5.
- **Format:** two groups, three points per win, then playoffs and a final.
- **Dashboard:** your next match, live matches, standings, who is knocked out, the bracket and every result.

Blackjack is not part of tournaments, since the house has an edge there.

## Fair odds

- **Nobody rolls alone.** The random numbers are made by all players together, and every player's addon checks each move. If the host changes something, the game stops and nobody owes anything.
- In every game with a pot, all players pay the same buy-in and have the same odds.
- Blackjack is different, just like in a casino: the house has a small edge of about 0.65% against perfect play. Six decks are shuffled before every hand, and blackjack pays 3:2.
- The rules are shown inside each game, and you can read them in the code: every game keeps its rules in its own `*Rules.lua` file.

## Apps

- **Tournament**: groups, playoffs and a prize pool for your party or raid.
- **Find Players**: see who wants to play right now, and post that you're looking.
- **Debts**: who owes whom. Debts are crossed off when the gold has been traded.
- **Stats**: your wins, your best streak, and a leaderboard with the people you've played with.
- **Party** and **Chat**: see who in your party has GambaOS, and talk without leaving the game.
- **Settings**: music, sound effects, notices and screen size.

<p align="center"><img src="docs/home.jpg" width="420" alt="The home screen"> &nbsp; <img src="docs/stats.jpg" width="215" alt="The Stats app"></p>

## Install

1. [Download GambaOS.zip](https://github.com/vibingmowgli/GambaOS/releases/latest/download/GambaOS.zip) and close World of Warcraft.
2. If you have an older version, delete the old `GambaOS` folder. Your settings and debts are kept.
3. Unzip, and copy the folder `GambaOS` to `World of Warcraft\_forever_\Interface\AddOns`.
4. Start the game, check that GambaOS is enabled under AddOns, and type `/gamba`.

Everyone who plays together needs the same version.

## How to play

1. Type `/gamba` in the chat, or click the chip by the minimap.
2. The party leader opens a game and invites players or adds bots.
3. The others click **Join**, and the leader clicks **Start**.

You can switch between the phone and the laptop at any time. In combat the laptop closes, but the phone can stay open.

## Problems or ideas?

[Open an issue](https://github.com/vibingmowgli/GambaOS/issues) and tell what happened, which version you have, and any error text. `/console scriptErrors 1` shows errors in the game.

## License

All Rights Reserved. You may download and use the addon for free, but not upload it elsewhere or share changed versions. See [LICENSE](LICENSE).

GambaOS is a fan-made addon and is not affiliated with or endorsed by Blizzard Entertainment. World of Warcraft is a trademark of Blizzard Entertainment, Inc.
