# Command Centre and Market Trader: fresh install guide

For WoW Forever, EU PvP Horde. Guide written 17 December 2026, for addon version 1.5.0.

You get two things:

- **The Command Centre**, a web page that updates itself about once an hour: net worth, alerts, trades, crafting profit, gear, your auctions and what each character holds.
- **The Market Trader addon**, which shows the best trades in game, prepares your listings and records your results.

It never buys or cancels for you, and it only lists something when you click Post.

**Time needed:** about 20 minutes, plus 5 minutes for the first run. It's free.

**In this guide**
1. Set up the dashboard
2. Install the addon
3. First time in game
4. Your routine
5. How each part works, settings and fixes

## What you need

| | |
|---|---|
| `market-trader.zip` | The whole project. Keep it zipped. |
| `hourly.yml` | The hourly job. You paste its text into GitHub in step 6. |
| A Battle.net account | With the Battle.net Authenticator turned on. Blizzard asks for it before giving out API keys. |
| A GitHub account | Free. You can make one in step 2. |
| A computer | Use a computer for the setup. The dashboard itself works on your phone too. |

The two preview files only show you what it looks like. You don't install them.

**Setting it up again from scratch?** Use a new repository name in step 2, such as `market-trader-2`. In your old repository, open **Actions > Update prices**, then the **...** menu, and choose **Disable workflow** so you don't run two. If the old dashboard has trades in it, use **Save a backup** on **My gold** there first.

## Part 1: set up the dashboard

### Step 1. Get your Blizzard API keys
1. Go to https://develop.battle.net and log in.
2. Open **API Access**, then press **Create Client**.
3. Give it any name, such as `Market app` and your name. If it needs a redirect URL, type `https://localhost`. If it asks for a service URL, tick that you don't have one. For the description, write "Personal auction house prices".
4. Save it. Keep the page open, because you need the **Client ID** and **Client Secret** in step 3.

Treat the secret like a password. Only ever paste it into step 3, never into a chat or a file.

### Step 2. Make a GitHub repository
1. Go to https://github.com and log in or sign up.
2. Press **+** at the top right, then **New repository**.
3. Name it `market-trader`.
4. Choose **Public**. The free dashboard needs this. Your keys stay hidden, but anyone with the link can see the market prices. Your trades are never uploaded.
5. Turn on **Add a README**, then press **Create repository**.

### Step 3. Add your keys
1. In the repository, open **Settings > Secrets and variables > Actions**.
2. Press **New repository secret**. For the name, type `BNET_CLIENT_ID`. For the secret, paste your Client ID. Press **Add secret**.
3. Press **New repository secret** again. Name: `BNET_CLIENT_SECRET`. Secret: your Client Secret. Press **Add secret**.

You should now see both names in the list.

### Step 4. Turn on the web page
1. Open **Settings > Pages**.
2. Under **Build and deployment**, set **Source** to **GitHub Actions**. It saves by itself. Ignore the suggested templates.

### Step 5. Upload the project
1. Open the **Code** tab, then **Add file > Upload files**.
2. Drag in `market-trader.zip` without unzipping it. Press **Commit changes**.

### Step 6. Add the hourly job
1. On the **Code** tab, press **Add file > Create new file**.
2. In the name box, type exactly `.github/workflows/hourly.yml`, starting with the dot. The box splits it into folders as you type.
3. Open `hourly.yml` in Notepad, copy everything, and paste it in.
4. Press **Commit changes**, then **Commit changes** again.

### Step 7. Start it
1. Open the **Actions** tab. If it asks, allow workflows.
2. Choose **Update prices** on the left, then **Run workflow**, then the green **Run workflow** button.
3. Wait for the green tick, about 5 minutes. If you get a red cross, see **If something goes wrong** below.
4. Open **Settings > Pages**. Your dashboard's address is at the top. Open it and bookmark it.

It now runs by itself, even with your computer off. Expect a few things to be empty on day one. **What to expect** below says when each part fills in.

## Part 2: install the addon

Do this on your gaming PC, after the first green tick.

1. On your dashboard, open **My gold > Add your trades** and press **Download addon**. Use this one, because it has your prices and your dashboard's address in it.
2. Close the game.
3. Open your World of Warcraft folder, then `_forever_\Interface\AddOns`. If `Interface` or `AddOns` isn't there, make it. Don't use `_retail_` or any `_classic_` folder.
4. Unzip the download there. You should end up with `AddOns\MarketTrader\MarketTrader.toc`. If you see `MarketTrader` inside another `MarketTrader`, move the inner one up.
5. Start the game. On the character screen, open **AddOns** and check **Market Trader** is ticked. If it's marked out of date, tick **Load out of date AddOns**.

## Part 3: first time in game

1. Log in and type `/mt`. The window should open, with the age of your prices at the top.
2. Open **Settings** in that window and set the size, text and opacity you like.
3. On **each character**, do this once:
   - open the bank
   - open the mailbox
   - open the auction house and click its **Auctions** tab
4. Type `/reload`. This makes the game save what the addon has seen.
5. On your dashboard, open **My gold > Add your trades** and choose this file:
   `World of Warcraft\_forever_\WTF\Account\(your account)\SavedVariables\MarketTrader.lua`
6. Check **Home** shows your characters and **My stock** shows your goods and auctions.

**Optional, but worth doing now:**
- **Gear**: type a character's name and paste its best-in-slot list.
- **Any item page**: press **Watch** and set a price alert.

## Part 4: your routine

**Before you play**
1. Double-click **Update prices.bat** in the `MarketTrader` folder. Windows may ask you to confirm the first time. All it does is download the latest price file from your dashboard, and you can open it in Notepad to check.
2. Log in. If you're already in game, type `/reload`.

**While you play**
1. Open the auction house. The Sell panel opens beside it. Click an item, check it, click **Post**.
2. Open **Chances** in `/mt` for what to buy or craft, and **Auctions** for what has been undercut.
3. Empty your mail with this addon on, so your sales are recorded.

**After you play**
1. Type `/reload` or log out.
2. Add `MarketTrader.lua` on **My gold** again. It only adds what's new.
3. Now and then, press **Save a backup**. Your trades live only in that browser.

**Commands**

| Type | To |
|---|---|
| `/mt` | Open or close the main window |
| `/mt sell` | Open the Sell panel |
| `/mt settings` | Change size, text, opacity and more |
| `/mt reset` | Bring back a lost window and reset the settings. Your trades are kept. |

# How each part works

## Listing in batches (the Sell panel)

The panel opens beside the auction house by itself. You can also type `/mt sell`. To open it by hand instead, untick **Open the Sell panel with the auction house** in Settings.

1. It lists what is in your bags, with the things to list now at the top.
2. Click an item. It checks the live price and fills in the price, the amount and how long to list for. Nothing is listed yet.
3. Change anything you like, then click **Post**. One click makes one listing.

What the labels mean:
- **List now**: the price is around or above its usual level, and no better hour is coming up soon.
- **Wait**: the price is usually at least 5% higher later in the day. It tells you the hour, in UK time.
- **Hold**: the price is 10% or more under its usual level, or below what you paid. It warns you if the price is still falling, because holding can then cost you more.
- **In your bank**: a good time to sell, so take it out. Goods in the bank stay hidden until then.
- **Listed**: your batch is already up.

You can still click and post anything, whatever its label. Your mailbox and bank also remind you in chat what is good to list, at most once an hour.

How it fills in the listing:
- **Amount:** 100 at a time, minus what you already have listed. Post a different amount when none are listed and it remembers that for the item.
- **Price:** matches the cheapest listing that isn't yours. A few odd cheap units are ignored, because they sell out quickly.
- **Floor:** it never suggests less than your break-even, counting the cut and the deposits you can expect to lose.
- **Time:** the shortest of 2, 8 or 24 hours that should still sell the batch, because longer listings cost a bigger deposit.

The labels are only as fresh as your last price update, so run **Update prices** before a selling session. The live check happens when you click an item. It lists goods that stack. Use the game's own Sell tab for gear.

## Windows and settings

- **Move**: drag a window anywhere. Let go near the left or right of the screen, or beside the auction house window, and it snaps into place. The Sell panel starts beside the auction house. To undo a snap, drag the window away.
- **Resize**: drag the bottom corner. A taller window shows more rows, and a narrow one stacks the text.
- **Collapse**: press **-** to shrink a window to a small tab at the edge. Click the tab to open it again, or drag it up, down or to the other side. The number on **MT** is how many auctions are undercut; on **Sell** it is how many goods are good to list now. A collapsed window stays collapsed next time you play.
- **Close**: press **x** or Escape.

Open **Settings** in `/mt`, or type `/mt settings`, to change:
- the size of each window, and the text size
- background opacity, and how far windows fade while your mouse is elsewhere
- locking windows in place, snapping, and opening the Sell panel with the auction house
- hiding the windows in combat, item tooltips and chat messages

Settings are shared by the characters on your account. If a window goes missing, type `/mt reset`. That also puts the settings back to normal, but keeps your trades.

## Your auctions and stock

Open **My stock** on the dashboard, or the **Auctions** tab in `/mt`.

- **My auctions** lists every character's auctions with undercut ones first, how many cheaper units are ahead of yours, and whether to leave it or relist.
- **Who holds what** lists your tradeable goods by character: bags, bank, mailbox and on auction. You can search it or pick one character. In game, hovering over an item shows who holds it.

Each character's list is as fresh as your last visit on it. The game only shows your auctions to the character that posted them, so the addon can't see a sale on another character until you log in to it. Auctions recorded more than a day ago are hidden, because they have probably ended.

When you open your auctions at the auction house, the addon says in chat how many are undercut. The prices it compares are from your last price update. **Check** gives the live price for the character you are on. It never cancels or relists by itself.

## Leatherworking and disenchanting

The **Craft** page covers alchemy and leatherworking. For leather gear it works out both ways to earn from it and shows the better one:

- **Craft**: sell it whole, if it really sells. Gear sells slowly, so it needs at least 2 sales a week.
- **Disenchant**: make it, disenchant it and sell the dust, essences and shards, if that pays more or the gear rarely sells.

Disenchant values are averages. One item may give less than it cost, so judge it over ten or more. The chances come from players' recorded results, not from Blizzard. You need Enchanting on one of your characters, with enough skill for the item's level. Gear that binds when crafted can't be sent to another character, so the leatherworker must also be the enchanter for those.

Recipes that give the same dust share one limit, so a plan doesn't flood the dust market. The addon records what you disenchant, so **My gold** shows your real profit from it.

To cover more professions, add them to `professions` in `config.json`: `blacksmithing`, `tailoring` or `engineering`. Each one adds more to follow.

## Gear lists

On the **Gear** page, type a character's name and paste a best-in-slot list. A table copied from a guide works, and so does one item per line. Each item is marked:
- **Buy it** or **Get it crafted**, whichever is cheaper now.
- **Wait** if it is 25% or more above its usual price (after three days of data).
- **Not for sale** if it isn't listed and no known recipe makes it, such as boss drops.
- **Wearing it** once the addon has seen it on that character.

Crafting costs cover ingredients only. Thread, dye and flux use Classic vendor prices.

## Alerts

The **Home** page shows price targets you set, undercut auctions, goods ready to sell, goods losing value, gear within your limit and the best new chances. Open any item and press **Watch** to follow it. **Turn on pop-ups** works while the page is open in a browser tab. Dismissed alerts come back after a day if they still apply.

Alerts about your own auctions use the last trades file you added, so add it again after you play.

Your trades, gear lists and watched items are saved in one browser. To move them, use **Save a backup** on My gold and add that file in the other browser.

**Several characters:** log in to each one once with the addon on. All characters on the same game account share one file. For a second account, add its file too.

## What the addon records

- Auction house sales, purchases, expired and cancelled auctions, read from your mail. Open your mailbox before another addon empties it.
- What you list and the deposit paid.
- What you disenchant and what it gives.
- Tradeable goods in your bags, bank, mailbox and auctions.
- Vials and other followed goods bought from a vendor, and anything you sell to one.
- The gear each character is wearing.
- Your gold, followed goods in your bags and bank, and your auctions, for net worth. Open **Auctions** at the auction house now and then so it can see your listings.

Purchases are credited to whichever strategy was recommending the item when you bought it. Otherwise they count as your own pick.

## What to expect

The tracker loads older price history for its 600 busiest goods, up to 30 days by the hour, so most features work early. This arrives in batches of 150 over the first four hourly runs, starting with the goods you always follow and alchemy. Those runs take about 5 minutes each.

| Feature | With older history | Without it |
|---|---|---|
| Market labels | First run | 12 hours |
| Usual prices, deals, gaps | First run | 1 day |
| Rising items | First run | 4 days |
| Best hour, and when to list | First run | 14 full days |
| Best day of the week | If three full weeks are loaded | 3 full weeks |

## Where prices come from

- **Blizzard**: every price from the hour you start.
- **auctionhouse.tk.gg**: the history from before that. It reads the same Blizzard data. The tracker checks its prices against Blizzard's and ignores it if they don't match. Set `starter_history` to `false` in `config.json` to turn it off.
- **AH Ledger**: its live price and last 7 days appear on each item's page as a second opinion. Its terms don't allow saving its data, so nothing is stored and it isn't used in the calculations.

## How strategies are scored

Every call the tracker makes is followed, whether or not you act on it. It hits its target if the item later sells while its cheapest price is at or above the target price. If that doesn't happen in time (two to three days, or a week for Day of week), it is closed at the price then, win or lose. Price gaps are scored as if nobody bought the cheap units, so they look a little worse than they are.

On **My gold**, a strategy is *Working* after 5 or more sales if at least 55% made a profit and the return is 10% or more. *Not working* means it has lost gold overall.

## How movement is worked out

- **Likely sold**: a listing vanished with time still left and nothing cheaper remained, or part of it was bought.
- **Likely cancelled**: it vanished while a cheaper one was still there, or it came back slightly cheaper.
- **High demand**: 12 hours of stock or less, or the price is up 15% and sales are strong. **Moving**: up to 3 days of stock. **Surplus**: more than that, or no sales.
- Listings posted and sold between two checks can't be seen.

## Change the settings

Open `config.json` on GitHub and press the pencil. Prices are in copper: 1 silver = 100, 1 gold = 10000.

- `vendor_prices_copper`: vial prices. These are Classic prices, so **check them in game**.
- `auction_house_cut_percent`: 5 for faction houses.
- `deposit_percent_of_vendor_price`: 5, 20 or 60 for 2, 8 or 24 hour auctions.
- `always_follow`: goods to follow even when few are listed, by exact name.
- `max_other_goods`: how many non-alchemy goods to follow.
- `deal_discount_percent`, `min_trade_margin_percent`: how picky to be.
- `professions`: which crafts to cost.
- `item_ids`: add this if an item can't be found, for example `"item_ids": {"Death Lotus": 123456},`
- `house_id`: 110 Alliance, 113 Horde, 116 Blackwater (all PvP).

## If something goes wrong

**On GitHub** (open **Actions**, click the red run, then the red step)

| What you see | What to do |
|---|---|
| "Missing API keys" | Redo step 3. The two names must match exactly. |
| "Blizzard rejected the API keys" | A key was pasted wrongly. Copy both again from Blizzard and update them in step 3. |
| "Upload market-trader.zip to this repository first" | Redo step 5. |
| "Publish the dashboard" is red | Redo step 4, then press **Run workflow** again. |
| **Update prices** isn't in the list | The file name in step 6 is wrong. It must be `.github/workflows/hourly.yml`. |
| "Blizzard is unavailable" | Nothing is broken. It tries again by itself. |
| The last update was hours ago | GitHub can run late. Press **Run workflow**. |

**On the dashboard**
- **The page isn't found**: wait a few minutes after the first green tick, then reload.
- **Leatherworking recipes haven't loaded yet**: they are tried again every day.

**In game**
- **`/mt` does nothing**: check the folder in Part 2, step 3, and that the addon is ticked on the character screen.
- **"No prices loaded yet"**: install the addon from your dashboard, not from the project zip.
- **Update prices.bat can't download**: check that your dashboard opens in a browser.
- **A window is missing**: type `/mt reset`.
- **An error**: type `/console scriptErrors 1`, make it happen again, and send Claude a screenshot.

## Updating later

When you get a new version, upload the new `market-trader.zip` as in step 5 and press **Run workflow**. Your settings and price history are kept. If `hourly.yml` changed too, replace its text. Then download the addon from your dashboard again, replace the old `MarketTrader` folder and restart the game.

## Limits

Price history and strategies cover goods that stack, plus gear your chosen professions make. Other gear has current and recent prices only. Healing potions are followed but not costed, because Forever moved them to First Aid. All sales figures for the market are estimates; your own results come from the game's records.

## Credits

Auction data: Blizzard Battle.net API. Starter history: [auctionhouse.tk.gg](https://auctionhouse.tk.gg/). Second opinion: [Prices from AHledger](https://ahledger.com/). Item names and recipes: [Data by Umbral Market](https://umbralmarket.com/forever), refreshed daily. Unofficial and not affiliated with Blizzard.
