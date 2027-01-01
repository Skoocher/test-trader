# Command Centre and Market Trader: fresh install guide

For WoW Forever, EU PvP Horde. Guide written 26 December 2026, for addon version 1.40.0.

You get two things:

- **The Command Centre**, a web page that updates itself about once an hour: net worth, alerts, trades, crafting profit, gear, your auctions and what each character holds.
- **The Market Trader addon**, which shows the best trades in game, prepares your listings and records your results.

It never buys for you, and it only lists or cancels something when you click the button for it.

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
| `clock.yml` | Starts the hourly job on time. You paste it in step 8. |
| A Battle.net account | With the Battle.net Authenticator turned on. Blizzard asks for it before giving out API keys. |
| A GitHub account | Free. You can make one in step 2. |
| A computer | Use a computer for the setup. The dashboard itself works on your phone too. |

The two preview files only show you what it looks like. You don't install them.

**Setting it up again from scratch?** Use a new repository name in step 2, such as `market-trader-2`. In your old repository, open **Actions > Update prices**, then the **...** menu, and choose **Disable workflow** so you don't run two. If the old dashboard has trades in it, use **Save a backup** on **My gold** there first.

## Part 1: set up the dashboard

### Step 1. Get your Blizzard API keys
1. Go to https://develop.battle.net and log in.
2. Open **API Access**, then press **Create Client**.
3. Fill in the form:
   - **Client name**: it must be different from every other developer's in the world, and the form doesn't warn you if it's taken. Use something nobody else would, such as your character's name plus random numbers: `thrallson-ah-prices-58213`.
   - **Redirect URLs**: `https://localhost`
   - **Service URL**: tick that you don't have one.
   - **Intended use**: `Personal auction house prices`
4. Save it. If you get **500 INTERNAL_SERVER_ERROR**, change the name to something more unusual and save again.
5. Keep the page open, because you need the **Client ID** and **Client Secret** in step 3. If no secret is shown, open the client and generate one.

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

### Step 8. Add the clock
GitHub's own schedule is often hours late, so this keeps time instead.
1. Open **Settings > Environments** and press **New environment**. Name it exactly `hourly-clock` and press **Configure environment**.
2. Tick **Wait timer**, type `30`, and press **Save protection rules**.
3. On the **Code** tab, press **Add file > Create new file**. Name it exactly `.github/workflows/clock.yml`, paste in everything from `clock.yml`, and commit it.
4. Open **Actions > Hourly clock**, press **Run workflow**, then the green button. It should say **Waiting**. Leave it: from then on it starts **Update prices** about an hour after Blizzard's last prices, whatever minute that is, and then starts itself again. New prices usually reach your dashboard 8 to 10 minutes after Blizzard publishes them. Seeing two clock runs an hour is normal.

It now runs by itself, even with your computer off. Expect a few things to be empty on day one. **What to expect** below says when each part fills in.

## Part 2: install the addon

Do this on your gaming PC, after the first green tick.

1. On your dashboard, open **My gold > Add your trades** and press **Download addon**. Use this one, because it has your prices and your dashboard's address in it.
2. Close the game.
3. Open your World of Warcraft folder, then `_forever_\Interface\AddOns`. If `Interface` or `AddOns` isn't there, make it. Don't use `_retail_` or any `_classic_` folder.
4. Unzip the download there. You should end up with `AddOns\MarketTrader\MarketTrader.toc`. If you see `MarketTrader` inside another `MarketTrader`, move the inner one up.
5. Optional: double-click **Automatic updates.bat** in the `MarketTrader` folder and press **Y**. Windows then fetches new prices by itself. See **Automatic updates** below.
6. Start the game. On the character screen, open **AddOns** and check **Market Trader** is ticked. If it's marked out of date, tick **Load out of date AddOns**.

## Part 3: first time in game

1. Log in and click the gold coin icon beside the minimap, or type `/mkt`. The window should open, with the age of your prices at the top.
2. Open **Settings** in that window and set the size, text and opacity you like.
3. On **each character**, do this once:
   - open the bank
   - open the mailbox
   - open the auction house and click its **Auctions** tab
   - open each profession window, such as Tailoring, and wait for the chat message. This also reads its cooldowns.
4. Type `/reload`. This makes the game save what the addon has seen.
5. On your dashboard, open **My gold > Add your trades** and choose this file:
   `World of Warcraft\_forever_\WTF\Account\(your account)\SavedVariables\MarketTrader.lua`
6. Check **Home** shows your characters and **My stock** shows your goods and auctions.

**Optional, but worth doing now:**
- **Gear**: type a character's name and paste its best-in-slot list.
- **Any item page**: press **Watch** and set a price alert.

## Part 4: your routine

**Before you play** (skip this if automatic updates are on)
1. Double-click **Update prices.bat** in the `MarketTrader` folder. Windows may ask you to confirm the first time. It downloads the addon and its latest prices from your own dashboard and replaces the files in that folder. You can open it in Notepad to check.
2. Do what it says at the end: usually just log in, or type `/reload` if you're already playing. If it installed a new version, close the game completely and start it again.

**While you play**
`/mkt` opens on **Today**: a checklist in the order you'd do things (mail, buying, crafting, the bank, listing, cooldowns, undercut auctions, overdue investments, alerts). Each line says what's waiting and has a button that takes you there. Lines with nothing waiting are ticked off.

1. When **New prices** appears at the top of the window, press it to load them. Do this before you open the auction house, because the screen reloads.
2. Open the auction house. Market Trader opens beside it on its Sell page.
3. Click **Scan** at the top of the window to get live prices. It takes about 10 to 30 seconds.
4. Untick anything you want to keep, then click **Post** once for each ticked item.
5. Open **Trades** in `/mkt` for what to buy and resell, filtered to how long you'll hold and when you play, and **My goods > Auctions** for what has been undercut.
6. Going to the bank? Open **My goods > Bank** first and choose what to take out. It moves to your bags when you open the bank.
7. Want to craft for profit? Open **Crafting**, set how many and press **Add**. **My list** then gives each character its next step. For anything else you want to make, use **Shopping**.
8. Empty your mail with this addon on, so your sales and purchases are recorded.
9. Open **Investments** now and then. It shows what you're holding to sell, and what is due or overdue.

**After you play**
1. Type `/reload` or log out.
2. Add `MarketTrader.lua` on **My gold** again. It only adds what's new.
3. Now and then, press **Save a backup**. Your trades live only in that browser.

**Automatic updates**

Double-click **Automatic updates.bat** to turn this on or off. It tells you which it is, and checks that it really works before it says so.

- Windows looks for new prices every 5 minutes while you're logged in, with no window popping up. It only downloads when there is something new.
- The game can't load them by itself. About 75 minutes after your current prices came out, **New prices** appears at the top of the window and a green marker shows on the icon. Press the button and the screen reloads for a few seconds, then the window opens where you left it.
- The addon goes by the time, because it can't look in the folder. If nothing newer had arrived, it says so in chat and offers again a few minutes later.
- If the game is running when a new version of the addon comes out, Windows waits until you close the game before installing it.
- On a laptop, Windows only does this while it's plugged in.
- Moving your game folder? Turn it off first, and on again afterwards.

With automatic updates off, **New prices** still appears. Run **Update prices.bat** first, then press it.

**The pages.** Along the top: **Today**, **Trades**, **Crafting**, **Recipes**, **Shopping**, **My goods**, **Investments**, **Sell** and **Settings**. Some share a button, with smaller buttons under it. A shared button goes back to whichever of its pages you used last.
- **Shopping**: Shopping list, Alerts (cheap ingredients you watch, and price targets), Kits
- **My goods**: Stock, Bank, Auctions
- **Investments**: Holding, Results
- **Settings**: Settings, Export

**Keys.** In the game's **Key Bindings > AddOns > Market Trader** you can set a key to post the prepared listing, one to skip it, and one to open or close the window. A key press counts as your click, so the game allows it for posting, one listing per press.

**Commands**

| Type | To |
|---|---|
| `/mkt` | Open or close the main window (it opens on Today) |
| `/mkt sell` | Open the Sell page |
| `/mkt craft` | Open the crafting list |
| `/mkt cooldowns` | See every character's cooldowns |
| `/mkt invest` | See what you hold to sell, and what's due |
| `/mkt watch` | See your recipe watch list |
| `/mkt watch Major Healing Potion` | Add a craft to the watch list |
| `/mkt target Black Lotus 7g` | Set a price target (`/mkt target Black Lotus` clears it) |
| `/mkt kits` | Open consumable kits for your class and spec |
| `/mkt version` | Say which version the game has loaded |
| `/mkt tip` | After hovering a herb or vein: what its tooltip said and why it showed a price or not |
| `/mkt mail` | Open the Mail panel |
| `/mkt shop` | Open the shopping list |
| `/mkt daily`, `/mkt 3 days`, `/mkt weekly` | Open **Trades** filtered to that holding time |
| `/mkt bank` | Choose what to take out of the bank |
| `/mkt stock` | Open the list of who holds what |
| `/mkt settings` | Change size, text, opacity and more |
| `/mkt reset` | Bring back a lost window and reset the settings. Your trades are kept. |

# How each part works

## What it prices

- **Every crafting material for sale**: ore, bars and stone, cloth, leather and hides, herbs, gems, elementals, meat and fish, engineering parts, and anything else a profession uses.
- **All enchanting materials**: dust, essences, shards and crystals.
- **Consumables**: flasks, elixirs, potions, weapon oils and sharpening stones, food, scrolls, bandages, Juju, and so on. Everyday food, scrolls, bandages and odds and ends are included once three or more are listed.
- **Everything the professions make**, plus the 500 busiest other goods.

On **All items**, choose **All crafting materials**, **All consumables** or a single type. In game, hover over any of them for its prices. Something appears once it has been for sale at least once.

Crafting profit is worked out for every profession too. See **Crafting and disenchanting** below.

## Scanning in game

Click **Scan** at the top of either window while you're at your own faction's auction house. It updates:
- the cheapest price and amount for everything the tracker follows, and for other goods you hold
- which of your auctions are undercut, on every character
- the chances: new deals and vendor flips appear, and ones that have gone are removed. Crafting and disenchanting profit moves with the new prices.

**Rough price** means the scan has only seen an item's cheapest price and how many are listed in all. It doesn't know how many are at each price, so a big order can look better than it is. The row shows that price, how many are listed and about how many sell a day. Press **Check** to get the real amounts, and the row corrects itself for the next 15 minutes.

It doesn't update how fast things sell, usual prices or best hours. Those come from comparing prices hour by hour, so they still come from your dashboard. The scan stays in the addon, and doesn't change the dashboard.

Your scan is used until you load a newer price file with **Update prices.bat**. Click **Stop** to cancel. If you search for something while it runs, it stops and changes nothing. You can scan once a minute. A chime plays when it finishes; you can turn that off in Settings. It won't scan at a neutral auction house, because those prices would mix with your own.

## Trades

One **Trades** page holds every trade: buy now and sell within a day, 3 days or a week, plus every other kind (deals, vendor flips, crafts, disenchanting, day-of-week, daily cycle, rising prices and price gaps). The dashboard still splits them into Daily, 3 days and Weekly.

**Filters** along the top. Each button says what it controls, and hovering it says more:
- **Kind**: every kind, one kind, or one profession's crafts. Hover the button for what each kind is:
  - **Buy and hold**: buy now, sell within the time you pick (shown on the row as Hold a day, Hold 3 days or Hold a week).
  - **Deal**: listed well under its usual price; buy it and relist near the usual.
  - **Vendor flip**: a vendor pays more than it's listed for.
  - **Price gap**: a few cheap ones sit under a big gap; buy those and relist just under the next.
  - **Daily cycle**: cheaper at certain hours; buy at the low hour, sell at the high one.
  - **Day of week**: cheaper on certain days.
  - **Rising**: the price is climbing; buy before it does.
  - **Craft** and **Disenchant**: make it to sell, or make it and disenchant it.
- **Hold for**: up to a day, 3 days or a week.
- **Chance**: 60%, 70% or 80% or more. Where there is no measured chance, low risk counts as 80% and medium as 65%.
- **Crafts**: recipes you know, can learn, or any. Only there when crafts are in the list.
- **Sort**: see below.
- **Prices...**: the least and most to pay, and the least profit each and in all, over the list. **Done** closes it, and the button says how many are set.
- **Reset filters**: back to everything.
- **My playtimes** and **Fits my playtimes**: only trades you can buy and list while you're on (see **My playtimes** below).

**One row per item.** If an item can be traded more than one way (held a day or a week, or as a deal), the row shows its best way and the tooltip lists the others ("Also: Hold 3 days, 1g 20s expected a day, 91% chance").

**The best ones.** It's sorted by **expected profit a day**: the profit if it sells, allowing for the chance it doesn't (a miss costs about 15% of what you spent), over the days you hold it. The three best have a star. **Return** is that expected profit as a share of the gold you'd spend, so a small trade that pays well isn't buried under a big one; sort by **Best return on gold** to put those first. The sort menu has the other orders too.

**Each tooltip starts with the plan in one sentence**, e.g. "Buy up to 12 at 3s 10c or less now, list at 4s 05c: sells within 3 days about 86% of the time." The line under the filters names the order you picked. Goods paused for Blizzard news are counted there; hover that line for which ones and until when.

**When to buy and when to sell.** Two columns, **Buy** and **Sell**, say when, in your local time: "Now" (green), "03–05 tonight", "Tue 18–20", "within 3 days, best 20–23" or "Any time". Hover the line for why. The **Kind** column uses short names (1 day, 3 days, Week).
- **A weekday** shows only when all of these hold: it is at least 8% cheaper (for Buy) or dearer (for Sell) than the rest of the week; that held in at least 3 of the last 4 weeks (with under 4 weeks of history it doesn't count); it beats what the best hours give; you can reach it in time (Sell: within the hold time) and you're on then, if you've set playtimes; and it's worth the wait (for Buy, the saving beats what the trade makes a day while you wait).
- **Hours** show when they're at least 5% better than the day's average and that held on most days. Otherwise it says **Any time**.
- **Amber** means the best time is while you're away: it shows the nearest time you're on that still beats the day's average.
- The three figures are under **Settings**, **Thresholds**, **Timing**.

**Buy and List.** Each line has three buttons:
- **Check:** is the price still there?
- **Buy:** two clicks, as on My list. The first asks the auction house for the real total for the number in **How many**, the second (**Confirm**) buys. If the real price is over the trade's limit, nothing is bought and it says so. Daily-cycle trades warn you if it isn't their cheap hour yet. Each purchase goes under Investments with the trade's target and deadline. Gear and other goods that don't stack can't be bought from here: use the game's Browse tab.
- **List:** shows once you have some in your bags. It opens the Sell page at the trade's price and listing length; then you click **Post**. If they're in the bank, the button says **Take out** instead.

**Hover over a line for when to do it**, in three steps:
1. **Buy**: now, when you're next on, or for a daily-cycle trade, at the hour it's usually cheapest. If that hour is outside your playtimes, the cheapest hour you're on, as long as it still pays.
2. **List**: straight after, for how long, and when the listing ends. It picks 8 or 24 hours so the listing covers the busy selling hours, ending while you're on if it can.
3. **Sells**: the 3 hours with the most sales, their share of the day's sales, and how often the dear hour beat the cheap one.

Lines marked **overnight** are buy today, sell tomorrow trades. The note at the top counts them. Trades with no reliable daily pattern just say buy now and sells at any time.

**Daily cycle** is a new kind. The tracker looks for goods that are cheaper at one hour and dearer at another on at least 70% of days, by 8% or more after the cut. The dear hour must be one when it actually sells: a high asking price at a quiet hour only means the cheap ones ran out. Gains over 60% are left out as thin markets. The day-of-week check now compares each day with the days around it, so a falling price isn't mistaken for a weekly pattern.

## Thresholds

Open **Settings**, then **Thresholds**, to set what counts as good enough. Each setting has its own **Reset**, and a note when it isn't the standard.

| Group | Setting | Standard |
|---|---|---|
| Crafting | Gold an hour of crafting, at least | 20g |
| | Margin after the cut, at least | 10% |
| | Chance of selling in time, at least | 70% |
| | Cooldown crafts: chance within a day, at least | 60% |
| | Total profit, at least | 50s |
| | Value my time at, an hour (tick box) | 40g, unticked |
| Trades | Chance of selling in time, at least | 70% |
| | Profit per trade, at least | 30s |
| | Deals: under the usual price by at least | 15% |
| Sales needed | Goods under 20s: sold a day, at least | 50 |
| | Goods 20s or more: sold a day, at least | 10 |
| Listing | How sure a batch should be to sell before it expires | 90% |
| | Hold when the price is under its usual by | 10% |
| | Quick profit: margin at least | 5% |
| Gold | Most to spend on one item | 50g |
| | Gold kept back | 2g |
| | Share of your gold for one item | 25% |
| Timing | Name a weekday when it's cheaper or dearer by | 8% |
| | ...and that held in this many of the last 4 weeks | 3 |
| | Name the hours when they're better by | 5% |

The tracker sends looser suggestions too, down to a 50% chance, a 3% margin and 10s of profit. So lowering a chance or profit shows more straight away, with no wait for the next update. Sales needed and the deal discount can only be raised: the tracker has already filtered with the standard ones.

**Presets.** **Careful**, **Balanced** and **Bold** set every threshold at once (all but the value of your time). Careful asks for surer, bigger wins and puts less gold into one item; Bold takes thinner, riskier wins; Balanced is the standard. The one in use is highlighted, and you can still change any threshold after.

**Value my time.** Unticked (standard), crafting time isn't counted: buying or making an in-between ingredient is chosen on price alone. Ticked, each minute of crafting counts at your rate, so a route that saves crafting can win even if it costs a little more. The amount is kept while unticked, and it is separate from **Gold an hour of crafting, at least**. Tooltips say which is in use.

**Typing money.** Every money box (the Sell page price, the Trades filters, money thresholds and price targets) has a gold, a silver and a copper box. Tab moves from one to the next. Silver or copper over 99 carries over when you leave the box (150s becomes 1g 50s), empty boxes count as 0, and pasting "1g 20s" into any of them fills all three. For goods that only sell in whole silver, the copper box is greyed out.

The dashboard has its own **Thresholds** page for the chances, profits and margin, kept in your browser. Gold an hour is only in the game, because only the game can read cast times.

## My playtimes

In **Settings**, type the hours you usually play for each day, like `19-23`, `18:30-01:00` (past midnight is fine) or `off`. Leave them all empty to plan as if you're always on.

The playtimes button on **Trades** changes it on the fly: **On until 23:00 / 01:00 / 03:00 tonight**, **Off tomorrow**, or **Back to my usual week**. Those changes are temporary, and your usual week stays.

Playtimes decide the buy time in the tooltips, which listing length is chosen, and what **Fits my playtimes** keeps.

**Every table in the addon** works the same way:
- **Resize a column** by dragging the right edge of its heading. Each table remembers its widths, and **Reset to defaults** in Settings puts them back.
- **Spare room is shared.** In a wide window, the columns you haven't sized get up to half as much room again, and the item column takes the rest.
- **Long text wraps** onto a second line instead of being cut off. The full text is also in the tooltip when you hover over the line.

**Profit allows for expired listings.** A listing that expires loses its deposit. Each suggestion's profit takes off the deposits likely to be lost before each one sells, worked out from the price history at the batch size and listing length the Sell page will suggest. It always allows for at least one batch in five expiring. Hover over a line to see the allowance. Anything that wouldn't make a profit after that, or that a vendor would pay more for, isn't suggested.

| Column | What it means |
|---|---|
| **Buy at** | What each one costs now. Hover to see the most it's worth paying. A `~` means the price is rough: it comes from the hourly update, not a scan. Press **Check** first. |
| **Sell at** | The price to list it at. Type this in the Sell page; it may be above today's cheapest. |
| **Profit each** | After the 5% cut and the deposits you can expect to lose |
| **How many** | A box you can type in. It starts at what one seller can expect to sell in that time: at most 5% of all sales, and about 50g. |
| **Total profit** | For the number in the box. Hover to see the total cost. |
| **Kind** | Within a day, 3 days, a week, or the kind of trade |
| **A day** | Total profit divided by the days you hold it |
| **Chance** | How often it sold in time from a price this low (for a daily cycle, how often the pattern held), or the risk where nothing was measured |
| **Falling** | The price has dropped over the last three days. More risk. |

**How many.** Type any number and the line is worked out again:

- **Cost** climbs through the listings, cheapest first, so the average price goes up as you buy more.
- **Expected sale.** Only as many as usually sell in time count at the selling price. Any more count at today's price, and the line says how many may not sell in time.
- **Your gold.** It is capped at your gold less 2g: this character's in game, and all your characters' together on the dashboard. If you type more, it says how many your gold buys.
- Clear the box to go back to the suggestion. The same box is on **Crafting**.

The dashboard also shows where most sales happened in the last two weeks when you hover over a line.

**Price filters.** Type prices like `50s` or `2g`.

**How likely is it?** In a replay of 17 days up to 17 December 2026, without looking ahead:

| Holding time | Sold in time | Made a profit | Return on gold spent |
|---|---|---|---|
| Daily | 39 of 70 | 51 of 70 | 5% |
| 3 days | 270 of 354 | 288 of 354 | 7% |
| Weekly | 173 of 191 | 179 of 191 | 9% |

The history doesn't say how many were for sale at each price, so those figures are partly a guess, and the weekly ones cover little more than a week of starting points. The tracker now follows every call as practice. Once 20 have finished, the tooltips show those results instead. New items need 10 days of history before they can appear.

## The Crafting tab

**Profit a craft and an hour (1.30).** Worth making, All known and Search have **/craft** (profit each x how many one craft makes) and **/hour** (that x crafts an hour, from the cast time), at today's cheapest prices, and both sort. A `~` means the cast time is a guess until the profession window has been opened.

**Professions kept (1.31).** The game sometimes says a character has no professions while it is still loading; that used to wipe what was recorded (Miké's Alchemy, Wárr's three). Now an empty answer never overwrites, the profession window records the profession and skill each time it opens, the older skill list is used when the newer one is empty, and a character whose recipes have been seen counts as having that profession. Characters with seen recipes are in every character menu.

**Which recipes (1.30).** The menu on Worth making has **Recipes my characters know** (every character, the standard), **Recipes this character knows**, **Recipes I can learn** and **Every recipe**. A character whose profession window the addon hasn't read shows as "Zug?". Crafts for a profession none of your characters has stay out, unless you untick **Only crafts my characters have the profession for**.

**Search by the recipe's name (1.30).** Search (and **Find** on the Recipes page) also matches the recipe's own name, so "Transmute" lists every transmute, not only items with that word in them.

## Shopping list (1.37)

**Shopping > Shopping list** keeps several crafts. Type a craft, set **Make**, and press **Add to list** (**Check prices** looks up live prices for the one you're looking at first). The table has a heading row per craft (amount box, profit, **Make it** to move it to My list, **Remove**, **Watch**) and then every ingredient once, with the combined amount, its price, **Pay up to**, and **Buy** then **Confirm**. **×** takes one ingredient off (you have it elsewhere); **Clear list** empties it.

## Trades: honest practice and proven only (1.37)

The practice record used to count every suggestion as if you bought at the snapshot price and took a quarter of every sale; by that measure trades made 6-12%. It's now also judged the way a real trade goes: you pay the price an hour later if it rose, your share of sales shrinks when many listings compete, and each failed day-long listing loses its deposit. Judged that way, the same trades lost money on average, which matches what you saw. **Trades now only suggests buy-and-hold trades whose item and length have paid in that honest practice** (at least two trades, more made than lost, and not two losses in a row in the last week). Hover a trade for its record. **Settings > Selling and suggestions > Also show trades without a proven record** shows the rest. **Today** shows the honest practice score beside your own last 30 days from the Ledger.

## Buying from My list (1.33)

Each ingredient line on **My list** that's short ("Has 0, needs 15 more") has a **Buy** button: the first click asks the auction house for the price, the second (**Confirm**) buys. Vendor items say "Vendor: 4c each" and buy at an open vendor. Ingredients of a sub-craft get Buy buttons too, unless buying the sub-craft ready-made is cheaper, in which case that line says so and buys the finished item instead.

Each craft is also rechecked against your **Worth making** thresholds at today's prices, counting dearer listings once the cheapest run out. One that no longer passes turns orange ("Barely worth it now: +73c each (2%)"), says which threshold it misses, and where fewer would still pay, how many. Its Buy buttons are greyed (they still work; hover says why), as are buys the addon suggests waiting on. If a price at Confirm would push the craft under your least profit, or is more than 10% over what was expected, **Confirm** turns orange and its hover gives the numbers. Nothing comes off the list unless you remove it.

## Supply page: Durotar Supply and Logistics (1.53)

Crafting → **Supply** (222) works out the cheapest way to raise Durotar Supply and Logistics reputation, or to get the Favor for a druid relic recipe, from live prices.

- **Pick who and what:** the character it's for (with each character's last-seen standing and Favor) and a goal: Friendly, Honored, Revered, Exalted, or Mystic Mushroom, Talons of Wrath or Idol of the Dream (with a warning if that character's Enchanting is too low).
- **The plan:** the one-time quests first (Shipping Label, You're Hired!, Special Deliveries), then writs or Forged Delivery Receipts, whichever is cheaper per reputation each time, then the cheapest crates per Favor. Each crate uses its cheapest filling (options bigger than one stack are left out: the crate window takes a single stack). Writs are costed as the writ plus the item it asks for, both bought. Each writ is only planned once per character, and ones you've handed in are remembered.
- **Time:** every step has rough minutes (buying, filling, handing in, the trip, letters), and the note compares the ways (cheapest mix, writs only, receipts only) with the extra time each takes.
- **What you own comes first:** every character's bags, bank and mail. Things held for a trade or a kit are left alone unless you tick "Use held items".
- **For another character:** Buy (two clicks, as always) or "Use plan" puts the plan on the crafting steps, so whatever another character holds is queued at the mailbox to the plan's character and the rest is on the buying steps. It stops once that character has it all in their bags. Sending still needs your click.
- Standing, Favor and quests are read when you log in on a character, and when they change.

## Selling below break-even, more BoE gear, partly used items (1.52)

- **Below break-even, by kind** (219, tested on a month of losing practice trades). Short bounces (daily cycles, 1 and 3 day holds) are held and listed at break-even for 8 hours round the hours they usually get there, for up to a week (or at the price reached on half the days, for 3 days), then sold at the going price. Weekly cycles wait for their dear-day window and list at break-even there; once it has passed, they sell at the going price instead of waiting another week. Everything else sells at the going price, where waiting usually lost more. The board says which, with the loss: "Sell now at a loss" in orange, or "Hold · usually above 17s 60c around 20:00".
- **The hour you look** (219). Selling at the going price waits for its usual dearest hours when now is usually a cheap time ("Sell 20:00 · usually 6% dearer then"), and posts now at a usual or dear time.
- **The Post button** lists at that price: never a break-even price the market won't pay, except while recovering in its good hours.
- **BoE gear** (218): about half of Blizzard's item answers came back empty. They're filled from Forever's own item list, Classic's item data and names (anything on the auction house can't be bind on pickup), and asked again two weeks later. BoE gear with price history: 220 pieces became about 700.
- **Partly used items** (221): a wizard or mana oil (or anything with charges) with a charge used is never counted or posted. The Sell page says "1 Brilliant Wizard Oil partly used (4 of 5 charges), can't be listed"; it's kept for your own use and leaves its trade at what you paid. If the game still refuses, the addon says to put the used one in the bank.

**1.51.1:** price history (the graph from History and the item lists) was empty for everything except BoE gear since 1.37. The data file swaps `|` for `/` to keep it safe in game, and the reader only looked for `|`. It now reads both, and a test runs the history through the real data file.

## Your amount on the Action board (1.51)

Every Buy row on the Action board has an amount box, filled in with the recommendation. Lower it before you press Buy (it never goes above the recommendation); Buy and Confirm use your number and the row's profit follows it. It's the same amount as on the Trades and Weekly cycles pages, and it goes back to the recommendation once that buy is done or drops off the board.

## BoE prices, buy to disenchant and scarce buy-outs (1.50)

- **BoE gear, for gearing only.** The collector now keeps a month of daily prices for gear on the auction house, learns what each piece is (quality, item level, whether it binds) a few hundred a run, and counts dear listings that go before they run out as sales. For BoE pieces usually worth 5g or more, the Price check panel, the item's tooltip and the price history (Ctrl-click, History) show the usual price, the month's lowest and highest, today's cheapest against usual ("a good time to buy" or "wait if you can"), the usually cheapest weekday once at least 3 weeks show it, and roughly how many sold this week. BoEs are never traded: they stay out of Trades, the Action board, practice judging and Investments. Random endings ("of the Monkey") are counted together under the item for now.
- **Price check for things that don't stack:** the item's real name (asked from the game when needed), one row a listing with its own price, and Cost showing that listing rather than a meaningless total.
- **Buy to disenchant.** Greens and blues that bind when equipped, listed under what disenchanting them gives beside the Arcane Salvager (after the cut, with the 10% margin), held to what the dust market buys in a day. On the Action board as Buy → disenchant at the Salvager (bought on the game's Browse tab), only when your enchanter has the skill; practice-judged on the dust and essence a day later.
- **Scarce buy-outs.** Only 1 or 2 listed, at least 20% under the two-week usual price, selling at least every other day, not volatile, and within your Gold limits for one trade: buy them out and relist at the usual price. Always marked Risky; practice-judged like the rest.

## When to buy, cooldowns and window layers (1.49)

- **When to buy (Shopping list).** Under each ingredient: whether today is its cheap day, the cheap day is a day or two away (and what waiting saves on the amount), or it has just passed (buy now unless waiting saves 10% or more); a cheaper hour later today; and today's price against usual. A weekday pattern only counts when it held in at least 3 of the weeks seen; savings under 3% aren't mentioned.
- **Making it on a cooldown.** When one of your characters can make an ingredient on a cooldown (transmutes, Mooncloth and the like), its line says who, when it's ready, how long the amount would take, what that cooldown could earn making something else instead, and whether to make it, buy it, or make what the cooldown allows and buy the rest. Craft suggestions on a cooldown show only when it's ready, for one use, with that other use taken off the profit.
- **Off the screen.** The window can be dragged mostly off the screen; a strip of its title bar always stays to pull it back.
- **Behind game windows.** Market Trader now sits in the game windows' own layer: open or click a profession window, your bags or the like and it comes in front; click Market Trader to bring it back. Its hovers and menus still show above everything; panels beside the auction house and mailbox stay in front.

## Where your goods are (1.48)

**1.48.1:** the Action board was blank in 1.48 when you held goods away from your bags (the new location check ran before what it needed was set up). Fixed; a fault working out the board now says so on the board instead of leaving it empty.

- **Holdings elsewhere say where.** On the Action board, a holding that isn't in this character's bags says where it is ("On Miké (bags)", "In your mailbox") and its Post button is grey. Pressing it keeps you on the board and the note says what to do: take them from the mailbox, or log on to that character (or mail them here).
- **Every lot counts.** An item's lots are added together on the board whether or not each has a plan, so 18 bought by hand and 1 through Buy show as 19.
- **The mailbox takes out what's due.** Anything you hold whose plan says post now or within a day goes to the top of the mailbox's Take list, whatever the keep-in-the-post setting, as many as fit in your bags (the rest are flagged until you make room).

## Your goods: one row each, and when to post (1.47)

- **One row an item.** Lots of the same item are added together on the Action board (amount, average paid, profit for them all); hover lists each lot and when the plan ends.
- **When to post, not the deadline.** Weekly cycles say their window, "Post Wed eve–Thu" (18:00 the evening before the dear day until 22:00 on it), and are due in it whatever today's price; below break-even it says so and the exit plan decides. Others say the time to post, with their best hours.
- **Post now says why:** due, overdue, below break-even, or a good hour (one of its best-selling hours, with the deadline still ahead).
- **You can always post.** Every holding has a Post button; before its time the button is orange and the hover says what its plan says.
- No "New" tag on your own goods.

## Board fixes (1.46)

- **The board draws properly.** Its section headings (and the Shopping list's "Ingredients for…" heading) were handed to the game as a yes/no value instead of words, which stopped the table filling in: it looked empty until you scrolled, or showed repeated rows. Headings are words now, a row that fails to draw no longer stops the others, and the tests reject non-text the way the game does.
- **Your goods first.** Everything you hold with a plan is at the top of the Action board, by when it sells: "Post now" with the Post button when it's due, otherwise "Post Thu 23:00" and its status, with what you paid.

## Dropdowns and item tooltips (1.45)

- **Dropdowns fit their options.** Every menu is as wide as its longest option (170 at least), with left-aligned labels, and opens to the left of its button when it would run off the screen.
- **Item tooltips in the craft details.** Hovering the item icon at the top of a craft's details, or any reagent line under it, shows the game's item tooltip with Market Trader's price lines. Shift-click links it in chat; Ctrl-click opens its price history.

## Honest amounts, known recipes and the Salvager everywhere (1.44)

**Action board.** Every suggestion that passes the evidence check is on the board (no cap); you choose which fit. A booked action is dropped only for a real reason (over its limit today, its record stopped paying, or the new prices no longer make it pay), keeps the amount and price it was booked with, and says why in the Evidence column. Dropped rows sit folded at the end of each section ("15 dropped (show)"; click to open). Sold holdings just leave the board. Early now reads **Early: untested** until a live practice trade is judged, then **Early (2 of 5)**. Crafts name who makes them; when a character's recipe list hasn't been read, the row and the note say whose window to open.

**Recipes worth buying.** Crafting > Recipes shows each craft's evidence, Strong ones first. A Strong craft one of your characters can learn, whose recipe pays back within about a week of the craft's usual sales, goes on the board as **Learn** (at most two), with where to get the recipe.

**Make, then disenchant.** Disenchant suggestions need an enchanter with the skill for that item level. Make-and-disenchant is now practice-judged too: ingredients +3%, and the dust and essence at their price a day later.

**The Arcane Salvager, always.** Every disenchant value (the collector's suggestions, the Crafting page's DE+Salv column, practice judging, recipe payback) is worked out beside the Salvager: the community's 50% chance of an extra dust or essence (never a shard), or your own measured figure once you have 100 disenchants beside it. Each says which ("Salvager +50% (community figure)"), with the value without it in the detail line. The Settings tick is gone.

**Honest amounts.**
- **Failed listings:** each item's own rate, no longer capped at 3 a sale (up to 20).
- **Crowded:** with more than 3 days of sales already listed, a suggestion is for one at most, and says so; with more than a week, none.
- **Volatile:** the usual price is now the two-week middle. An item whose daily price moved by half or more within a week is marked Volatile and counted at the lower of today's and the usual price. A practice win that came from a spike (the price over half above the week before) counts for Early, never for Strong.

## Weekly cycles you can trust on the day (1.43)

- **Today's price first.** On a weekly cycle's cheap day, **Buy today** and the Buy button show only when today's cheapest (the live auction house answer when there is one, else the last price update) is within the limit. Otherwise the row says **Not cheap today**, with the price and the limit, and the Action board leaves it out. A cheap day on which it never came within the limit counts as a failed week for that cycle.
- **A limit from the profit.** The most worth paying is the lower of what still makes the 10% margin at the dear day's price and what doesn't lose if the cycle fails and it sells only at its usual price, both after the cut and the usual failed listings. Hover shows both figures.
- **Early keeps its Buy, with a warning,** at half the amount. The new **Buy** box sets how many; it can only lower the suggestion.
- **One request at a time.** Buy waits for the auction house (a search still answering, the message throttle, a purchase just cancelled) instead of sending over it, which gave "Internal auction error". Background price checks wait while a purchase is being asked for or made.
- **Plans count only when the purchase goes through.** A refused Buy click no longer makes a later hand purchase count as on plan.
- **Hand purchases:** goods the addon trades that you bought by hand in the last 7 days show on Investments as **No plan**. **Plan** attaches the item's weekly cycle or a 1, 3 or 7 day hold, for a sell date and an exit plan; it stays marked off plan.
- **Tooltips stay on screen**, on the window's free side (over the auction house rather than off the edge), allowing for the window's scale.
- **Investments, narrow window:** with the Sell by column left out, Status shows the day ("On track · Thu").

## Daily swings by kind of day, real results, exit plans and events (1.42)

**Daily cycles by kind of day.** The cheap and dear hours are now worked out separately for Monday to Thursday, Fridays and Saturdays, and Sundays (and for a single weekday when it holds on at least 80% of its days), because weekends trade differently. A daily cycle shows only on days its pattern holds (on 70% of those days), with the exact buy hour, post hour and listing length, fitted to your playtimes; each kind of day needs its own 5 judged practice trades before it counts as Strong. Hover shows how busy each weekday is for that item.

**Weekly cycles use the main price** (the price a tenth of the stock is at or under), not the single cheapest unit, and the amount is capped to how many are usually listed at that price on the cheap day.

**Real results by kind** (**Investments > By kind**): each sale is matched to the purchases it came from, oldest first, with failed listings' deposits counted, and shown by kind beside the practice return. Purchases made through a Buy button are **on plan**; anything else is **off plan** and doesn't count for or against a pattern. Two real losses in a row on plan pause that item and kind for a week; missed buys don't count against it. The note at the top is your discipline record (on plan, off plan, missed) and how your own listings sell. Sale chances are labelled as estimates; with 20 or more of your own listings, failed-listing costs are scaled by how yours actually do.

**Exit plans.** Each holding's hover gives its break-even (paid, plus the deposit for the failed listings that item usually takes, before the cut), how many relists still beat selling at the going price or to a vendor, **One listing only** when one failure would wipe out the margin, and the deposits lost on it so far. A weekly-cycle buy that's overdue is **Holding** until next week's dear day (up to 3 weeks from purchase) when that day usually pays more than selling now and more than break-even, the cycle is still proven and the price isn't falling. Suggestions warn when an item is costly to relist.

**Events and patch notes.** The Action board has a **Coming up** section: the event calendar (Darkmoon Faire, holidays, featured battlegrounds, Darkspear Islands, Hardcore), checked against the in-game calendar, and announced content with no date, marked **Speculative** (notes only, never a buy). Each past event leaves verdicts (no prices) for the goods that sell: bought in the 3 days before, sold in its first days. In the week before an event of the same kind, the goods that paid show as buys, Early until they've paid at two events. Blizzard's WoW Forever patch and test realm notes are now read alongside the hotfixes; test realm changes never pause anything, and they show in hovers of the goods they name.

**Fixes.** The data file failed to load in game since 1.40 (a practice kind written without quotes); fixed, with a test. Weekly-cycle purchases now show on Investments. Crafts on the Action board say **Make** and add the job.

## Action board (1.41)

The window now opens on the **Action board**: one table of everything to do, under three headings, **Now**, **Next 24 hours** and **This week**, sorted by time. Each row says what to do (**Buy** or **Post**), the item, how many, the price (for buys, the most to pay each), when, the profit after the cut, deposits and usual relists, and the evidence (Strong, Early, or You hold it). Buys come from the proven suggestions and the weekly cycles; posts come from what you hold, on the date its plan says. An action stays booked once it appears: if it later moves it's marked **Moved**, and if it stops paying it stays on the board for a day, greyed, with **Dropped** and the reason on hover. New actions are marked **New** for two hours. The note at the top says how many are due now, how much gold the buys would use against what you have, and how old the prices are. At the auction house, **Check prices** looks up each buy's live price once; a buy whose cheapest listing is now over its limit is greyed with the live price. **Buy** (then **Confirm**) and **Post** work as on the other pages and only on rows that are due now. **Today's steps** (the old Today page) is the second button under it.

Fewer buttons along the top: **Recipes** is now under **Crafting**, and **Account** and **Ledger** under **My goods**. One colour language throughout: green do it, orange caution, red don't, grey nothing to do; the key is at the foot of each list. On the Sell page, items you aren't posting are now grey rather than red.

## Evidence on every trade (1.40)

Every kind of suggestion (buy-and-hold, deals, trends, gaps, daily and weekly cycles, weekday buys, crafts) is now judged the honest way: you pay the price an hour later, take a fair share of sales, and lose a deposit on each failed listing, as often as that item's listings usually fail (an item twice as hard to sell as most costs twice the relists). Each judged practice trade leaves a verdict (date, item, kind, whether it paid, the return): no prices, kept a year, so proof keeps building past the 30-day limit on auction data.

Each suggestion's hover starts with its evidence: **Strong (n)** when it has paid on enough practice trades made after the pattern was found (5 for daily kinds, 2 for weekly ones) by more than the 10% margin after costs; **Early (n)** when it's paying but has too few, shown at half the amount and after the proven ones; **Not paying** when it loses, is under the margin, or lost the last two times (paused a week). **Tight** marks less than 5% over the margin; **Risky** marks one losing week. The chance shown is measured from the practice trades once there are three or more; until then the hover says it's a rough guess. Only Strong and Early show; **Also show trades without a proven record** in Settings shows the rest. Vendor flips, disenchanting and routes aren't judged this way.

## Weekly cycles (1.39)

**Trades > Weekly cycles** lists the goods whose price is lowest on one weekday and highest on another, the same way every week (for most raid consumables and their herbs: cheapest at the weekend, dearest Monday to Wednesday before the Wednesday raid reset). An item is listed when the swing is 15-60% of the week's middle price, it held in every week seen (at least three), it sells at least 300 a day and costs at least 3s. Each line says what to do now (**Buy today**, **Sell Tuesday**, or when the next buy is), the cheap and dear days with prices, the swing, the weeks it held and how many you have; hover for the plan and its honest practice record, and for herbs, a potion it makes that also cycles. **Buy** (then **Confirm**) shows on the cheap day only and puts the purchase on Investments to sell on the dear day. Only cycles that have paid in honest practice are shown, as for buy-and-hold trades; **Also show unproven ones** shows the rest. The same rule now applies to the weekday buys on the Suggestions page.

## Darkmoon Faire (1.38)

**Crafting > Decks** compares, for each of the four Darkmoon decks (Beasts, Elementals, Portals, Warlords), the cards you don't hold on any character against the finished deck, and says which is cheaper and by how much. A missing card with none listed is shown in orange and the cards way counts as incomplete. The trinkets (Blue Dragon, Maelstrom, Twisting Nether, Heroism) bind on pickup, so handing in a deck is the only way to get one. **Search** goes through the cheapest way's items and then the finished deck; hover for every card, and what the cards you hold would sell for.

The cards and decks are followed hourly like everything else (with a one-time fill of their last 30 days), so **History** and Ctrl+click work on them.

**Crafting > Tickets** works out the cheapest way to a number of Darkmoon Prize Tickets: pick a prize (Storage Box 50, Amulet or Orb 1,200) or type a number. It reads your tickets, Darkmoon Faire reputation and level, counts turn-in items you already hold, spends the low-tier turn-ins (which stop as your reputation rises) where they save the most, and fills the rest with the cheapest 20-ticket turn-ins through the listed auctions. Each line has **Buy**, **Confirm** and **Search**. It assumes 100 reputation a turn-in until your first one, then uses what it measured, and says when the Faire is in town from the calendar.

## Librams and Arcanums (1.31)

**Crafting > Turn-ins** lists the libram turn-ins: Arcanum of Rapidity, Focus and Protection, and WoW Forever's Arcanum of Binding (no stats: a Dawn Waker quest step), from Lorekeeper Lydros in Dire Maul; and the Lesser Arcanums of Constitution, Resilience, Rumination, Tenacity and Voracity from Mathredis Firestar in the Burning Steppes (30g each). Each line shows its parts with what you hold across your characters ("1/2 Large Brilliant Shard"), what's left to buy at today's prices, how many bound parts you still have to get, and what the arcanum sells for (most are bound: "bound"). Hover for every part: its price, or for parts that bind (Blood of Heroes, Skin of Shadow, Night Dragon's Breath, the Un'Goro crystals...) where and how to get them, with the mobs or objects and their chances. **Find** matches the arcanum or any part ("Rapidity", "Blood of Heroes"). **I charge (1.31.1):** Arcanums bind to you, but you can apply them to other players' gear, so type what you charge in gold and Profit becomes your price minus the parts (no auction cut; it's a trade). Without a price, Profit shows what you'd need to charge to break even. **Search** goes through the parts still to buy, one per click (**Search 2/3**), priced today or not, skipping the ones that bind; the next part; **Track** keeps it at the top with what's still to buy and get.

## Professions (1.30)

**Crafting > Professions** is a recipe browser. Pick a character (or all of them), professions (tick as many as you like; **Every profession** clears the ticks, including ones none of your characters has) and which recipes: they know, to learn, or every recipe; **Find** narrows it.
- **Left:** recipes grouped by kind (Potion, Flask, Cloth...), each heading clicks to fold, with **/craft** and **/hour** in green or red, and for gear **DE** and **DE+Salv**: the profit from disenchanting it instead of selling, without and with the Arcane Salvager. **Pays back** shows how many crafts pay for a recipe you'd have to buy.
- **Right, the recipe you pick:** its icon, who knows it (or who could learn it), what it does, each reagent with what you have against what's needed and its price from the auction house or a vendor, cost, sale price, /craft and /hour, the disenchant values, and for recipes to learn the recipe's price, where from and how many crafts pay it back.
- **A realistic idea of sales:** "Sells about 120 a day, 70 on a slow day. With 9 other sellers near the usual price, expect to sell about 10 a day at 4g without pushing it down. Pays back in about 4 days." It starts from a slow day's sales (the 10th percentile of the last 14 days), takes at most 15% of them, less when many are selling, and only near the usual price.
- **Keep on hand:** how many you want in stock. **Track** adds what's missing to My list.
- **Beside the game's profession window** the same browser opens for the character and profession you have open, with **Create** (type how many) and **Create all [n]** (as many as your bags allow). Close it with its **x**.

**Disenchanting and the Arcane Salvager (1.30).** Disenchant values use the collector's table (Classic's item-level brackets with community chances) at today's prices, after the cut, leaving out Nexus Crystals. The Salvager's tooltip gives no figure; the community's is a 50% chance of one extra dust or essence, never a shard, and that's where it starts. Tick **I have an Arcane Salvager** in Settings. Every disenchant is recorded with whether the Salvager's buff was on you, and compared with what the table says that item gives (your luck without the Salvager is measured too, so only the Salvager's part counts). After 100 disenchants beside one, your own figure takes over, e.g. "Salvager bonus: 34% (from 212 disenchants: dust 31%, essence 39%)". **Reset** goes back to 50%.

**All known (1.29)** lists every recipe any of your characters knows, priced now: who knows it, the ingredients bought at today's prices, the sale price (or a vendor's, marked **v**, when that pays more), profit each, gold an hour and roughly how many sell a day. Profitable ones come first; losses are red at the bottom, and **Hide losses** hides them. A name with **?** is a character whose profession window the addon hasn't read: open it once. **Add** puts it on My list.

**Opening the profession window (1.29).** On My list, a craft whose profession window is shut shows **Open**: clicking it casts the profession (it's the game's own button, so it isn't blocked), and the craft starts as soon as the window is ready. If it doesn't start, press **Craft**. Not in combat.

**My list by source (1.29).** Each character's crafts are grouped by where they came from: Worth making, All known, Search, Craft instead (with the goods it replaces), Kits, Cheap ingredients or Cooldowns. Each group has **Remove** for all of it, and each craft its own **Remove**, which also takes away the ingredient crafts made only for it; both ask **Sure?** first. Crafts added before 1.29 sit under "Added before this update".

**Worth making** lists crafts that should sell at a profit. Each one says what it costs to make, what to list it at and one of two things:

- **List when made** (green): it pays at today's price and normally sells within a day. If today's price is under its usual one, it says **below usual**, and the tooltip says by how much.
- **Make and hold** (yellow): the ingredients are worth buying now, but the finished item isn't at a good price. It says what price to wait for and for how long, up to 3 days or a week.

If a clearly better price usually comes within a few days, it isn't offered for listing now. Uncommon gear and things that hardly sell are left out too.

- **Cooldown crafts** (transmutes and the like) can only be made once in a while, so they get an easier bar: 60% within a day, or today's price within 3 days.
- **After a crash** the usual price catches up: when each of the last 2 days sits 25% or more under the week's middle price, those 2 days become the usual price. Prices halved after the herb hotfix in December, and this stops last week's prices making things look better than they are.
- **Gold an hour** is the profit for an hour of crafting: profit per craft over its cast time. Cast times come from your profession windows. Until one has been opened, each craft counts as 5 seconds, and the figure shows a `~`. Click the column heading to sort by it. Cooldown crafts show **cooldown** and come after the rest, because they can't be repeated. Crafts on **Trades** show it in their tooltip, and the sort menu there has **Most gold an hour (crafts)**.

Crafts follow the same rule for how many must sell a day. In the same replay, 187 of 249 sold in time and 227 made a profit. Once 20 have finished for real, it shows your own auction house's results instead.

**Making a list**
1. Set how many and press **Add**. You can do this on any character. The job goes to whoever knows the recipe.
2. Open **My list**. It's grouped by the character who crafts. Under each character come its next steps (buy, send, collect), then each craft. Under each craft are any crafts that go into it (like the Oil for a Flask), then the ingredients: how many it needs, and how many that character already has. Press **Fold** on a character to hide its part, and **Open** to show it again.
3. Press the **Sell from** button to choose who sells the finished goods, such as a bank character.

**Clear list** empties My list, after asking: every job and the kits' shopping. Anything you already bought or made stays yours. **Remove** on a single job or kit takes off just that.

If an ingredient is cheaper to make than to buy, that is added to the list as its own craft. This works across every profession, for recipes your characters know. If you hold the raw goods for an in-between step (Oily Blackmouth for Blackmouth Oil, say), making it uses goods you could sell, so their sale value counts against making it, and with **Value my time** ticked, so does the crafting. When buying the step ready-made wins, the Worth making tooltip says so, e.g. "Buy the Blackmouth Oil ready-made: making it would cost 30s less, but use goods worth 1g 10s you could sell and 2 min of crafting", and My list and Shopping follow that route. The Gold an hour column still uses market prices.

| Step | What you press | Where |
|---|---|---|
| Take ingredients from the bank | Nothing. It happens when you open the bank. | Bank |
| Buy ingredients | **Buy** to see the real price, then **Confirm** | Auction house |
| Buy vials and similar | **Buy** | The vendor's window |
| Send them to the crafter | **Send**. Up to 12 stacks per letter; it sends as many letters as needed. | Mailbox |
| Collect them | **Collect** | Mailbox |
| Craft | **Craft**, with that profession window open | Anywhere, or at a forge and so on |
| Send the goods to your seller | **Send** | Mailbox |
| List them | **List** fills in the Sell page, then you click **Post** | Auction house |

- It counts what all your characters hold and what is in the post, so it doesn't buy or send anything twice.
- **Buy** warns you if the price has gone up since it was worked out. Nothing is bought until you press **Confirm**.
- When you log in, chat tells you if that character has a step to do.
- **List** only appears when it's the right time to sell. Until then the job says **Hold** and why.
- **Remove** takes a job off the list. Anything you already bought stays yours.
- It never collects letters that ask for payment.

The game doesn't let an addon buy, post or cancel by itself, so those always need your click. Open each profession window once per crafter after installing version 1.11.0, or the **Craft** button can't find the recipe.

The **Craft** page on the dashboard shows the same list at the top.

**Favourites.** Press **Star** on any craft. Favourites come first in Worth making and Search, and **Favourites only** hides the rest.

**Search** finds any recipe by name, across all your characters. What your characters know comes first. It shows who can make it, what its ingredients cost bought new, and its auction house price. Set how many and press **Add**.
- **Recipes nobody can make are priced too**, so you can find somebody to craft them. The button says **Shop** instead of Add: it opens the shopping list for the ingredients, to buy and hand to the crafter. The tooltip says when the item isn't sold on the auction house (often because it's bound when made), and lists ingredients nobody is selling, so their cost isn't counted.
- Every craft the price file covers is known by its item number, whether or not it's ever listed. Items the price file only knew by number get their names from Blizzard, a few dozen each hour, and in game the addon uses the game's own name.

**Cheaper to buy?** When you press Add and buying it ready-made costs less than making it, it asks first:
- **Buy instead** searches for it at the auction house.
- **Craft anyway**, if it's urgent.
- **Wait** puts it on your watch list, for you, so you're told when the ingredients are cheap.

Jobs already on your list say **Cheaper to buy right now** until they're started.

**When to buy each ingredient.** Each **Buy** step says **Buy now** (under its usual price) or **Wait** (dear now, usually cheaper on a certain day or hour, or falling). A step that says Wait has a **Buy anyway** button for when you can't wait.

**Master Chef** (Legacy talent, 10% a rank to cook double). It's read from your Legacy tree; if the game won't say, set the rank in Settings. Cooking is planned at 60% of the real chance, so rank 5 plans 1.3 per cook and you usually end up with a few spare.

**Bartering** (5% off vendors) is read the same way, or ticked in Settings. Vendor prices from the price list get the discount; prices you've seen at a vendor already have it.

**Workstations.** When a profession window is open, the addon reads which station each recipe needs. My list warns about it, says how to get one (whose blueprint, from where) and what one or its blueprint costs on the auction house.

**Camp** lists the workstations your characters can make, with what one costs to make and sells for, and how many of your crafts need it. If you have a Greenhouse (or tick **I have a Greenhouse** in Settings), it also shows each seed tier: what a plant is worth against selling the seed. Yields are players' reports, planned on the low side, and the Greenhouse holds one seed for 15 minutes, once an hour.

## Recipes

The **Recipes** page lists recipes none of your characters knows yet that pay, for the professions they have, in two groups:
- **Worth making** (green): it passes your crafting thresholds at today's prices.
- **Sometimes worth making** (amber): not today, but it would have paid on 2 or more of the last 14 days at that day's prices, e.g. "5 of 14 days", with the weekday it mostly happens on in the tooltip. Its profit a craft is for a typical good day. Recipes that make under 10s a craft even on a good day aren't listed.

For each one it shows who can learn it (or the skill needed), the profit a craft, where to get it and how many crafts pay it back:
- **Vendor**: the price, and the vendor's name and zone in the tooltip. The zone comes from the game once a profession window has been opened.
- **Auction house**: the cheapest copy at the last price update. When both are there, the cheaper is marked.
- **Pays back in**: for each price, how many crafts at that profit pay for the recipe, e.g. "vendor: 4 crafts, auction house: 3 crafts".
- Drops, quests and trainers say so. Trainer fees aren't known, so trainer recipes have no payback.
- **Where to get it, in detail (1.30):** hover a recipe for the Horde and neutral trainers who teach it (zone, skill and fee), the vendors who sell it (zone, price, limited stock, and any reputation needed with your standing on this character, e.g. "Timbermaw Hold: Friendly needed · you're Neutral 1,200/3,000", green once you have it), quests that give it, and the 10 mobs most likely to drop it with the chance, level and zone. A world drop says "World drop: any mob level 45-60" first. This comes from the public Classic world database (shipped as Sources.lua); recipes new in Forever aren't in it and still say "Not known yet".

Sort by fastest payback, most profit a craft or name, and filter by profession and by "can learn now" or "need more skill". **For** picks whose recipes you see: **Everyone** (recipes none of your characters know), or one character (recipes that character doesn't know, for their professions, judged by their skill; one another character knows is marked, e.g. "Wárr knows it", in case you want a second crafter).

When few or none show, the line at the top says why, e.g. "4 alchemy recipes that pay are known by Miké already. 27 paid on only 1 day in 14. 9 make under 10s a craft." **Search** shows a recipe for sale in the auction house window.

On **Worth making** (Crafting):
- It's sorted by **Expected a day**, with a star on the three best, as on Trades. **Chance** is the real chance it sells in time.
- When today's price is higher than it has ever really sold for, it also judges listing at the highest price it has sold well at, e.g. "The price is high today (28% above usual). Listing at 12g 29s still pays 2g 40s each, and at that price it sells within 3 days about 86% of the time."
- When a better price is coming, a craft to sell today is no longer hidden: **When to sell** says **Make now, hold**, and the tooltip says when.
- **How many** shows the suggested amount in grey when nobody knows the recipe yet, so there's no box to type in. The tooltip says what it's based on, e.g. "Suggests 115: what should sell within 3 days."

## Consumable kits

**Same buff, cheapest first (1.31).** Each slot's choices also include every consumable that gives the same buff as one listed (read from the game's own text, "+20 Agility"), so WoW Forever's new items join without anyone adding them: Flank au Poivre sits with Swiftstrike Steak. Among choices with the same buff, the one you already carry enough of is picked, otherwise the cheapest per hour. **Switch** still cycles, and your pick is kept. The hover lists the same-buff choices and their prices.

Open **Shopping > Kits** (or `/mkt kits`). Choose a class and spec, a tier and the raid. Raids and battlegrounds show side by side (they take turns in a narrow window).

**What goes in a kit.** The lists come from four WoW Forever guides: RankedBoost's class pages, ConquestCapped's raid consumables guide, Icy Veins and Warcraft Tavern. They're in `Kits.lua` in the addon folder, with the sources, so you can change them. Where the guides disagree, both items are offered.
- **The raid decides the flask.** In Hyjal Summit, the Barrow Deeps and on Mount Hyjal, melee, hunters and tanks use a Natural flask: their 2% only works there. Aggression is used for crit when you're hit capped, Accuracy if you're short of hit, Swiftness for haste, and Precision for tanks. Casters and healers keep their usual flask. In Onyxia's Lair it's Flask of the Titans, Supreme Power or Distilled Wisdom, with Chromatic Resistance as an option.
- **Compared on what you'd really pay.** Options are compared on what the amount you need costs from the listings, not just the cheapest one. When two are within 5%, the one that sells more is picked.
- **Elixir pairs:** for Strength users the cheaper pair per hour is used, Mongoose with Giants or Grizzly with Greater Agility. Only one 2% crit counts, so drinking Mongoose and Grizzly together wastes one. The tooltip shows the other pair's cost.
- **Food:** the guides' food, or the cheapest per hour among foods for the same stat. The tooltip lists every option with its price; **Switch** picks the next. Teas are offered to healers and casters only.
- **Also covered:** an alcohol slot (Stamina; on for tanks, off for others), Thistle Tea for rogues and ferals (it shares the runes' cooldown, not the potions'), and Mighty Rage Potion for warriors and druids only. In Cat Form only its +60 Strength counts.
- **Durations** are read from each item's tooltip in game, as hotfixes keep changing them. The guides' figures are used only until then.

**How many.** Everything, flasks included, is how many you want to **Carry**: type it in the box (1.29 dropped Raid nights and hours each). The raid picker stays, because it decides which flask suits you. The starting amounts are:

| Kind | Carry |
|---|---|
| Flask | 2 |
| Elixirs | 5 |
| Food | 10 |
| Alcohol and firewater | 5 |
| Stones and oils | 4 |
| Potions and runes | 10 |
| Thistle Tea | 10 |

**Get** is only what's missing. It counts every character's bags, bank and mailbox, the post and your crafting list, but not auctions. Your amounts are kept per character and spec.

**Use and Skip** choose what's in the kit; the tier sets where it starts:
- **Best:** everything.
- **Next best for the gold:** no flask.
- **Budget:** the main elixir, food and the cheapest stone or oil.

The top shows what topping up costs, now and at usual prices.

**Blasted Lands buffs.** Press **Use** on the Blasted Lands line and **Switch** to choose R.O.I.D.S., Ground Scorpok Assay, Lung Juice Cocktail, Cerebral Cortex Compound or Gizzard Gum. Its parts appear under it with their prices. The buff binds when you get it, you can carry only one, and it's lost on death, so it's one set of parts per character.

**Plan it** adds what your characters can make to the crafting list. Everything else goes on **My list** as Buy steps for only what's missing, with the usual Buy now or Wait advice. Once you have the Blasted Lands parts, My list says which Bloodmage to hand them to.

## Cooldowns

Crafts with a cooldown, such as **Transmute: Arcanite** (48 hours) or **Mooncloth**, are followed on every character. The addon reads each timer from the game, so nothing is typed in by hand.

1. Open each crafter's profession window once with the addon on. It finds the crafts with a timer and reads them.
2. After that, each craft you make updates its timer, and any new craft with a cooldown is learned.

- **In game**: **Crafting > Cooldowns** lists every character's cooldowns, ready ones first, with what each is worth at today's prices. **Add** puts a ready one on that crafter's list.
- **Shared timers**: transmutes share one timer, so they show once, as the one that pays best. Hover to see the others.
- **At login**, chat tells you which cooldowns are ready on any character. The coin icon gets a small gold square while any are ready, and its tooltip names them.
- **My list** offers a ready, profitable cooldown as a step, so you don't forget it.
- **The dashboard** shows them on **Home** and **Investments**, after you add your trades file.

The Salt Shaker is followed too.

## My investments

This tab, in game and on the dashboard, lists goods you bought to resell, or made to sell, that you still hold.

| Column | What it means |
|---|---|
| **Paid** | What each cost you, oldest purchases first. A * means you corrected it. |
| **Today** | What one would fetch at today's price, after the cut |
| **Target** | The price the suggestion aimed for, and which tab suggested it |
| **Sell by** | When it should have sold |
| **Status** | **Due**: today's price reaches the target, so list it. **On track**: there is still time. **Overdue**: hover for advice. It says if it usually recovers soon, if selling now still makes a profit, or if it is time to cut your losses. |

The totals show the gold invested, what it is worth today and the profit expected at the targets.

- Purchases are recorded when you empty your mail with the addon on. Goods you bought for yourself aren't counted.
- **One letter is one purchase**, however many stacks you take out of it. Before 1.23, a letter was recorded again each time you took a stack out (65, then 45, 25 and 5 left), so big purchases looked bigger and cheaper than they were. Version 1.23 corrects those records once, at login, and says in chat how many lines it removed. `/mkt repair undo` puts them back. The game's "You won an auction for ...x65 for 14g 28s 99c" line is also read, as a check on the real total.
- **List** shows on lines that are ready (at target, overdue, or in their best selling hours now). It opens the Sell page with that item prepared.
- **Edit** corrects a purchase: how many you bought and the price you paid each. **Save**, then **Sure?**, saves it. What was recorded stays in your records as it was, and **Undo** (Edit again) puts it back. Break-even and profit use your figures straight away.
- **Remove** on a line takes it off this page, after a second click on **Sure?**. **Settings** has **Clear investment history** for all of them, which also asks first. Either way they leave this page only: your gold records and weekly report still count them. Anything you buy afterwards shows up as usual.
- Anything sold, sold to a vendor, disenchanted or no longer held on any character is taken off, oldest first.
- Crafted goods count at what their ingredients cost.
- **One paid price everywhere.** Each purchase is a lot, and each craft is a lot at that craft's cost. Sold, listed and used goods come off the oldest lot first, as on this page. When you list, the paid price is the cost of exactly the goods in that listing: what's already up for sale counts as the oldest, so the next listing takes the next oldest. Break-even and profit use it. When a listing takes from more than one lot, it shows each, e.g. "Paid 73c each for 100 2 days ago, 1s 10c each for 49 yesterday (85c on average)".
- **A letter read again isn't a second purchase (1.27).** The game sends each letter's "days left" when the mailbox opens and doesn't change it while you stay, so the addon now works out a letter's expiry from when the mailbox opened. Before, taking part of a letter a minute or more later could record it again, at the whole letter's price for what was left in it, which made the break-even far too high. At the first login on 1.27 it removes such lines once (same character, item and price paid, within 15 minutes, no more goods) and says how many in chat. `/mkt repair undo` puts them back. Two identical purchases within 15 minutes, where you took the first letter before the second arrived, may be merged: correct them with **Edit**.
- **The dashboard** reads this from your trades file and values it at the latest prices.

## Recipe watch list

Watch the recipes you want to make, and you're told when their ingredients are cheap.

**Add a recipe**, whichever is handiest:
- Press **Watch** on any craft under **Crafting > Worth making** or **Search**.
- Under **Shopping > Alerts > Cheap ingredients**, type a craft's name in **Add a craft** and press Watch.
- Type `/mkt watch Major Healing Potion` in chat.
- Or find a craft under **Shopping** and press **Watch**.

Press **Unwatch** (or **Stop watching**) to take it off.

**Each line shows**

| Column | What it means |
|---|---|
| **For** | **Profit** (new recipes start here) or **Me**. Press **Switch** to change it. |
| **Under usual** | How much less one craft's ingredients cost than usual. Green once it's more than 5%. |
| **Saves each** | Gold saved on one craft against the usual price |
| **How many** | For **Me**: how many you want to keep. It makes enough to top you up, counting what all your characters hold and what's already on My list. For **Profit**: how many to make. It starts at what usually sells in time, and is capped at your gold less 2g. |
| **Total saved** | The saving on that many |
| **Advice** | **Buy now**: it isn't expected to get much cheaper soon. **Could wait**: it is usually cheaper at a time coming soon, prices have been falling, or a Blizzard change has raised the supply. **Not yet**: under 5% off. |
| **Cheapest** | When the ingredients together are usually cheapest |

Hover over a line for the details: the price of each ingredient now and usually, when each one is usually cheapest, and how often that held over the last few weeks. If there isn't enough history, it says so rather than guessing.

**Buying.** Press **Get ready** and the craft goes onto that crafter's **My list**. It buys the ingredients on whichever character you're playing, and prepares the post to the crafter at the mailbox. Every purchase and every letter still needs your click.

**Being told.** Chat tells you at login, and when you open the auction house, which watched recipes are more than 5% under usual. At the auction house it says each one once for each price update. The dashboard shows them on **Home** and on the **Recipe watch** page, after you add your trades file.

When a watched recipe is picked on the Shopping list, each ingredient bought from the auction house also says when it's usually cheapest.

## Blizzard news

Every hour the tracker reads Blizzard's hotfix posts for WoW Forever on the forums and looks for changes that move prices.

- **More or less supply**, such as more herbs from each node or a better drop rate.
- **More demand**, such as a new raid opening or a recipe that needs more of something.

**What it does**
- **The News page** on the dashboard lists each change, the goods it affects, Blizzard's post, and how the prices have moved since. It also has an events calendar: weekly reset, raids and the Darkmoon Faire.
- **Paused goods.** For 7 days after a change, those goods and the goods made from them get no new suggestions on **Trades**, because their old price history no longer applies. The trade tabs say how many are paused.
- **In game**, chat tells you about each big change once, at login.

It looks for keywords, so it can be wrong or miss things. Check the post if a change looks odd. Turn it off with `"blizzard_news": false` in `config.json`.

**The herb change of 17 December** is already in: most herbs give twice as many from each node, and nine herbs have a 1 to 3% chance of a Black Lotus. Your own herb records from before that date are dropped, once, so they don't pull the averages down.

**Recipe changes.** "Now requires 20 Gromsblood (was 30)" means fewer are needed, so it counts as less demand for the ingredient, and prices usually fall. More than before counts as more demand. A change without the old amount is just marked as a change. News already stored is read again with these rules on every update.

## What herbs, veins and beasts are worth

Hover over a herb, an ore vein or a skinnable beast, or over its dot on the minimap from Find Herbs or Find Minerals. The tooltip shows what gathering it should bring in, after the 5% cut. Herbs, ore veins and beasts each have their own tick in Settings, which covers their minimap dots too.

Since 1.15.0 the minimap dots work in the WoW Forever client, which writes that tooltip itself. When several dots are under the mouse, each gets one line.

| Shown | What it means |
|---|---|
| **Worth about** | The average for one pick or one skin. For a vein, the total for all its swings. |
| **2 Dreamfoil**, **11% Stranglevine** | How much of each you get on average, for the whole vein if it is ore. All Scarce materials are shown, with the other best earners. |
| **Bountiful Harvest** | This Legacy talent makes Scarce materials 20% more likely per point. It reads the points this character has spent, includes them, and shows what 5 of 5 would add. |
| **Cultivate it first** | Tauren only, when Cultivation is ready: what the copy adds, and the total for both if you have the skill. Otherwise it shows the minutes left, or the level you need. |
| **Needs Herbalism 270** | Your skill is too low to gather this one |

- **Price**: the lower of the newest price and the usual one. Newest means a live check from the last 15 minutes, then your scan, then the hourly file. The tooltip shows the main find's price now and usually, how old the price is, and **/reload** when newer prices are waiting. Things that hardly sell count at what a vendor pays.
- **Beasts** only show this on characters with Skinning. It is the skin alone, not the loot.
- **It learns from you.** Every gather with the addon on is counted, and after about 30 of one kind your own results count for half. Your talent is allowed for, so it isn't counted twice.
- **Zul'Gurub** herbs are worked out separately, because only those give Bloodvine.

The starting averages for herbs, veins and the better beasts come from what players recorded in Forever. Those players may have had Bountiful Harvest, so Scarce chances can be a little high. Swings per vein and the remaining beasts come from Classic. Nobody has published what a cultivated copy gives, so it is counted as a normal pick.

## The Mail panel

It opens beside the game's mailbox, the same way the Sell page opens beside the auction house. If you folded it to a tab, it still opens when there's gold or goods worth taking.

**Gold.** First, the gold waiting in letters (sales, refunds, outbid money) and how much in all. **Take all the gold** takes it from every letter, one after another. The game's own mailbox works as normal next to it. To open it by hand instead, untick **Open the Mail panel with the mailbox** in Settings, and type `/mkt mail` when you want it.

**Take.** Only what is worth taking out now:
- ingredients for crafts on this character's list
- made goods to sell, the next batch only, once it's time to sell
- anything else in the post that is good to sell now, again only the next batch, and never something a vendor would pay more for

Each line has a **Take** button, and **Take all of these** takes the lot. Attachments come out whole, so it may take a little more than it asks for.

**Send.** Letters for crafts you've already decided on, such as the ingredients for 20 elixirs going to your alchemist, with exactly what the craft needs. Made goods go to your trading character. Press **Send...** and a box asks, e.g. "Send 40 Dreamfoil, 20 Crystal Vial to Alch for 20 Elixir of the Mongoose?". Nothing goes until you press **Send** there; **Not now** leaves it.

**Kept here.** Everything else stays in the post, such as goods bought as investments, until it's time to sell them. Letters are deleted after 30 days. When anything has under 5 days left, its line turns orange and gets a **Take** button, with a reminder to put it in the bank or send it to your trading character.

**Settings** (the button at the top of the Mail panel):
- **Trading character**: the one that lists and stores goods for sale. Made goods are sent there. It's the same as the seller on the Crafting tab.
- **A crafter for each profession**: crafts of that kind go to this character when they know the recipe. Otherwise it's whoever knows it.
- **Keep investments in the mailbox**: on by default. Turn it off to have them offered under Take instead.

## Taking goods out of the bank

1. Open **Bank** in `/mkt`, anywhere. It lists what this character's bank and the shared bank hold, with the goods to sell now first.
2. Press **Take**, type an amount, or press **Use suggestions**. Suggestions are only the next batch of each thing that's ready to sell, less what is already in your bags or listed. Goods better sold to a vendor, or not ready to sell, aren't suggested. You can also press **Take out** on the trade tabs.
3. Open your bank. What you chose moves to your bags by itself.

It tells you how many bag slots you need and warns you if you don't have enough. If your bags fill up, it takes what fits and keeps the rest chosen. Herb, ore and other special bags don't count as free space. Untick **Take them out as soon as I open the bank** to press **Take out now** yourself instead.

It can only show a bank you have opened with the addon on.

## Listing in batches (the Sell page)

Since 1.30 selling happens in the main window. Opening the auction house opens Market Trader on its **Sell** page, docked to the auction house's right side and as tall as it. Closing the auction house puts the window back where and how big it was, or closes it again if it was closed. If the window is already open on another page (buying from Shopping, say), it stays on that page beside the auction house. You can also type `/mkt sell`, or right-click the coin icon. To stop it opening by itself, untick **Open Market Trader on the Sell tab with the auction house** in Settings.

**How it works: scan once, then Post, Post, Post.**
- **Top line:** Posting N · Skipping N · Posted N · Potential sale (after the cut). On the right are **My auctions** (opens My goods > Auctions), **Scan** and **Stop**.
- **Scan** checks the live price of every item ready to post, one after another, and the bar at the bottom says "Scanning 6 / 14". Once that's done, **Post** uses those prices with no new search: one click posts the item, ticks it off and lines up the next one at once. An item is searched again only if its price is more than 5 minutes old. Clicking, sorting and scrolling never search; they only redraw.
- **Left, the queue:** one line per item, with a dot. Green means ready, red means not this time (holding, below what you paid, better sold to a vendor, already listed), a tick means posted this visit, and grey means skipped. Each line shows the name in its quality colour with any investment tag ("2 days overdue"), then **Bags** (how many you have), **Post** (the suggested batch), **Listed** (already up) and your price. Click a line to look at it. Click a grey one to bring it back. Hover for the advice. Above the queue are **Find** and **Investments first**.
- **Right, the item you're on:** its name, **Report** and **Edit**. Below that is a summary of price, deposit, duration, quantity ("18 of 212 in bags · 40 listed"), what you paid and the profit. **Edit** turns price, duration and quantity into boxes. **Why it's coloured (1.35):** a line under the item's name says what the colour means and why ("Wait: usually reaches 9s 13c within 3 days..."), and the foot of the panel has the facts: usual and current price, 3-day trend, daily sales, what you paid, the vendor price, disenchant value for gear, and who else holds some. Hover the line, the advice or the facts for the whole text.

**Keep some (1.37):** **Instead > Keep some…** asks how many to keep on this character (bags and bank) before selling any. Only what's above it is offered here, and junk selling, the bank alt and Instead's Send and Deposit leave it alone. It's the same number as **Keep on hand** on the Professions page.

**History (1.37):** the **History** button on the Sell page and the price check panel, or **Ctrl+click** on any item row, shows the item's lowest price every 2 hours for 7 days (with how many were listed) or each day for 4 weeks, the usual price band, today's cheapest, and your own buys and sales.

**Instead (1.35):** the **Instead** menu between Skip and Post sends the selected item elsewhere: one of your characters (bank alt first) or **My bank**. It leaves the posting queue (its price column shows "→ Bank") and is remembered for that item; **Keep** puts it back. Nothing moves at the auction house: a **Send** step waits for your next mailbox and a **Deposit** step for your next bank visit, each one click.

**Listing length (1.32):** buttons for **2h**, **8h** and **24h** sit beside Duration. The recommended one is green; red ones are advised against (under about a one-in-three chance to sell the lot in that time, or worse than nothing once the deposit at risk is counted). Hover any of them for the chance, the deposit and the expected return; click to list for that long. Change the price, amount or length and the note's first line says what's set now, with the suggestion beside it. **Batch**, **½** and **All** under the summary set the amount in one click (the suggested batch, half your bags, all of them); they only fill the box, and Post still posts. Then come the choice buttons (Suggested, Most profit, Quick profit, Fastest), the advice (with the investment target, what you paid for exactly these and the break-even, and any over-listing warning), **Craft instead** when it pays, and the full price ladder: every price level and how many are listed there, your own listings marked "(yours)". Click a level to price just under it. At the foot is "Never below vendor: X". **Post below the cheapest** is above it.
- **Bottom:** the status line ("Listed 46 Elixir of the Mongoose at 45s 29c"), the progress bar ("Posting 4 / 14"), and big **Skip** and **Post** buttons. Your Post and Skip keys do the same. One click (or key press), one auction: nothing is ever posted for you.
- When the window is small, the item sits under the queue, and the price ladder, then the advice, are dropped first.

**Bigger batches for busy goods (1.29).** When your price is at or under the cheapest on the auction house and the item sells 100 or more a day, it lists half of what sold in the listing time on a slow day (the one that 9 days in 10 beat), rather than the careful amount. The advice says so: "you're the cheapest, so first in line". Otherwise the careful rule stays: a quarter of past sales at your price, on the worst day in ten.

**Never below vendor value (1.29).** Suggested prices never go under what a vendor pays, after the 5% cut and the deposit lost on listings that don't sell. A price you type below that says "Sell to a vendor instead" and needs a second click of List to post.

**Investments to list now.** At the top of the queue are investments at their target, past their sell-by, or in their best selling hours now, each with a tag ("at target", "2 days overdue", "sells best now"). Overdue ones come first, then those at target, then the rest, most profit first. Those in your bags are ticked, so Post goes through them first, unless the price is below what you paid. Ones in the bank, the mailbox or on another character aren't in the queue, since only this character's bags can be posted from; the Investments page says where they are.

**Before you over-list.** If the amount would make more listed across all your characters than usually sells in the listing time, the advice says so, e.g. "That makes 400 listed across your characters (300 already), but about 120 usually sell in 24 hours."

**A reminder.** Once each visit to the auction house, chat lists any investments past their sell-by date and how long you've held them.

**Sell or craft?** For raw goods it is about to list, it checks the recipes your characters know that use them. If crafting first brings in more, by at least your **Gold an hour of crafting** for the time it takes, the row says **craft: +12g** and Now listing explains, e.g. "Worth more crafted: 20 Plaguebloom into 10 ..., 12g 40s more than selling them, about 2 min of crafting (about 370g an hour). Zug knows it." It counts the products after the cut, the other ingredients at market or vendor price, and only as many as sell in a day or so. Time is the cast time. Cooldown crafts are left out. The line always names who makes it, e.g. "Zug (you) knows it." If the addon hasn't seen that character's recipe list yet, it says so in amber, "open Zug's Tailoring window to check", and the row's tag shows **craft: +9g?**. **Craft instead**, next to Post, adds the crafts to that character's list (starting with sending the goods, if another character knows the recipe) and skips the raw goods for the session. With your time valued, crafting has to beat that too. Tick **Sell or craft: include recipes I can learn** in Settings to count recipes a character could learn; the trainer's fee isn't known, so it isn't counted.

**Choices.** The usual suggestion is filled in, with up to three other choices beside it as buttons. Each shows its price, length and chance of selling. Hover for what you'd get back and the profit, and click one to fill it in.
- **For goods you bought** (investments):
  - **Most profit:** the highest price still likely to sell, at least your Trades chance, 70% as standard.
  - **Quick profit:** the lowest price that still makes your Quick profit margin, 5% as standard under Thresholds, or just under the cheapest listing if that's higher. It uses the shortest listing that should sell.
  - **Fastest:** just under the cheapest listing, shown only when Quick profit isn't already likely to sell. A loss shows in amber.
- **For everything else:** **Higher price**, when a higher price is still likely to sell and brings in at least 3% more after the cut and the extra deposit It never goes above 1.3 times the usual price, however few are listed below it: one odd listing at 10g doesn't mean buyers pay 10g.

**When something goes wrong:**
- **Searches wait their turn.** An answer for another item is ignored. A search with no answer is asked again once. If there's still nothing, it says **No live price: this is the last update's price**.
- **A refused listing says why.** If the game refuses it (for example, not enough gold for the deposit), the panel shows the game's message and stays ready for another try.
- **No answer means back to ready.** If nothing answers within 10 seconds, it goes back to ready and says so. It also waits for the auction house to be ready before each post or search.
- **Just listed.** The bags take a moment to update after a post, so goods you've just listed aren't offered again in the meantime. If the amount typed is more than your bags still hold, it says how many are left and posts nothing. A prepared item that leaves your bags is dropped.
- **Send a report.** If a price or break-even looks wrong, click **Report** and paste what it shows.
- **A record is kept.** The last 50 listing steps are saved: searches, answers, clicks and the game's error messages. `/mkt trace` shows the last ten in chat, and your saved data file has them all.

What the labels mean:
- **List now**: the price is around or above its usual level, and no better hour is coming up soon.
- **Wait**: the price is usually at least 5% higher later in the day, or the trade tabs expect a clearly better price within a week. It tells you the hour, in UK time. If an item is too new to have its own pattern, it uses how the whole market moves and says so.
- **Hold**: the price is 10% or more under its usual level, or below what you paid. It warns you if the price is still falling, because holding can then cost you more.
- **In your bank**: a good time to sell, so take it out. Goods in the bank stay hidden until then.
- **Listed**: your batch is already up.
- **Raid nights**: consumables are listed a day or two before the weekly reset (Wednesday 04:00 UTC in Europe) or a raid opening from Blizzard's news, and held for the day just after, when demand is lower, unless the price is high anyway.
- **Sell to a vendor**: a vendor pays more for the lot than the auction house would after the 5% cut and the deposits you'd likely lose. It shows both totals. When the auction house brings only a little more (under about 5%), the line says **Vendor: safer**, since a vendor sale is instant and can't expire.

You can still click and post anything, whatever its label. Your mailbox and bank also remind you in chat what is good to list, at most once an hour.

How it fills in the listing:
- **Amount and time, cautiously.** It suggests a batch and a listing length together, e.g. "List 300 for 8 hours, deposit 75s". The batch is what would have sold within that time 9 times in 10, whenever your price was among the cheapest, counting a quarter of those sales as yours. Shorter listings come first: a longer one has to sell clearly more for each hour it is up. It never suggests a listing whose lost deposit would cost more than the sale makes. Settings can make it 4 in 5 or 19 in 20.
- If the tracker doesn't have enough history for an item, it makes a rough guess: a quarter of what sells across the market in that time. It says so.
- What is already listed is taken off the batch. Press **Edit** and type a number to change it. Post a different amount when none are listed and it remembers that for the item.
- **Price:** 1 copper below the listings that matter. See **How the price is chosen** below.
- **Floor:** it never suggests less than your break-even, counting the cut and the deposits you can expect to lose.
- **Time:** chosen with the amount, above. Longer listings cost a bigger deposit: 5%, 20% or 60% of what a vendor pays for 2, 8 or 24 hours.

**When a batch has sold.** The game says "A buyer has been found" each time one of your auctions sells, wherever you are. It doesn't say how many, so the addon estimates that from how many each buyer has usually taken. At the auction house it counts exactly. When about 80% of a batch has gone, well before it would expire:
- if the price is still good, it tells you to list the next batch, how many you have left and for how long
- if the price has dropped by more than 3%, it says **Hold** instead

You're told with a chat line, a sound and a blue mark on the coin icon. Hover over the icon to read it again; clicking the icon clears the mark. Each can be turned off in Settings.

**At the mailbox.** The first time you open it each session, once the sale letters are read, it says what sold while you were away and what's worth listing next. Letters with goods are deleted after 30 days, so it warns you when any have under 5 days left. Crafted goods sent to your seller are collected only a batch at a time, once it's time to sell them. Each attachment is a whole stack, so it may take a little more.

The labels are only as fresh as your last scan or price update, so press **Scan** at the start of a selling session. It lists goods that stack. Use the game's own Sell tab for gear.

## How the price is chosen

A few odd cheap units shouldn't drag your price down, but a big pile should. So if some units are at least 10% cheaper than the next block, it works out how long they will take to sell:

| The cheap ones will be gone in | What it does |
|---|---|
| Under 2 hours | Skips them and posts 1 copper below the next block. |
| 2 to 6 hours | Skips them only if there are few: no more than a tenth of the next block. |
| Over 6 hours | Doesn't skip them. Near the usual price, it posts 1 copper below them, at most a day's worth. If they are 10% or more under usual, it says **Hold**, and fills in a price just below them in case you want to sell anyway. |

- If nobody knows how fast an item sells, it only skips cheap units when there are few, and says so.
- If nothing stands out, it posts 1 copper below the cheapest.
- It never skips to a price more than half as much again as usual.
- If buying the cheap pile and relisting it would pay, and you have the gold, it says so. Treat that as high risk.

The panel always says why it chose a price. Tick **Post below the cheapest, however few there are** to ignore all of this. The same rule decides whether an auction counts as undercut, in game and on the dashboard.

## Shopping list

Open **Shopping** in `/mkt`.

1. Type part of a name and press **Pick**. Crafts you know come first.
2. Type how many to make.
3. Each ingredient says **Auction house**, **Buy from a vendor**, **Make it yourself** or **You have enough**, whichever is cheapest. If making one is cheaper, its own ingredients join the list.

- It takes off what all your characters hold, and says who has it. Goods on auction don't count, but ones you just bought and are still in the post do.
- Tick **Buy the full amount, whatever I hold** to ignore all of that.
- The cost is for the whole amount, working up from the cheapest listing. **Pay up to** is the dearest price you need.
- At the auction house, press **Check prices** for live prices, and **Search** to look an item up in the game's own window. You do the buying.
- Vendor prices come from Classic until you open that vendor with the addon on. After that it uses the real price.

## Price check (Shopping and Investments)

Beside the Shopping page is a **Price check** for things you buy for yourself, and beside Investments a **Buy to resell** pane for investments. On a narrower window it sits under the list; on a small one, a **Price check** (or **Buy to resell**) button at the bottom of the page swaps to it, and **Back to the list** swaps back.

1. **Type a name.** Suggestions come up as you type, from every item in the price file and anything your characters have held or traded. Click one, or press Enter for the best match. At the auction house, a name that isn't in either is looked up live, and you pick from what's for sale.
2. **The market now.** The next 10 price levels, cheapest first: the price each, how many at that price, the running total, what the running total costs, and how far it is from the usual price (green under, amber over). Above them: the usual price, about how many sell a day, how many you hold, and when the prices are from. At the auction house they're live (press **Check** to ask again); elsewhere they're from your last scan or the hourly prices, with their age.
3. **Click a level** to fill in everything up to it: How many becomes the running total, and Most each becomes that level's price. Or type them. The line under **Buy** says what that would cost, the average each and the dearest price reached.
4. **Buy**, then **Confirm**: two clicks, as on the Trades page. If the real price is over your Most each, nothing is bought.

- **For you (Shopping):** these buys are marked as your own and never go on Investments.
- **To resell (Investments):** each buy goes on Investments with a price to sell at and a sell-by. If the Trades page suggests the item, its target and hold time are filled in (and named). Otherwise the target starts at the usual price and you pick **1 day**, **3 days** or **7 days**. The line under Buy also shows the profit at that price after the cut.
- Gear and other goods that don't stack show their prices, but buy them on the game's Browse tab.
- Trades keeps its own **Buy** buttons, which also record investments. Daily-cycle trades bought there now show on Investments too.

## Tables (1.29)

- **Sort by any heading:** click a heading; click again to reverse (an arrow shows which way). Numbers sort biggest first, names A to Z. Each table remembers its order.
- **Column widths:** drag the edge of a heading. Each table remembers its widths.
- **Put back:** Settings, **Put every table's columns and sorting back to normal**.
- **Clearer rows:** stripes on every other row (**Row stripes** slider in Settings), thin lines between columns (**Lines between table columns**), and rows coloured by state with a mark on the left edge: green act now, amber wait or check, red a loss.
- **Numbers by meaning:** profit green with +, loss red with -, chance from grey to green, today's price green over what you paid and red under.
- **Shorter words:** headings are short (Buy, Sell, Each, Qty, Profit, Exp/day, Ret, Odds, /craft, /hour) and page notes are one line of figures; the explanations are in the tooltips.
- **Scrolling** only redraws the rows: the lists are kept from the last full redraw, so the mouse wheel doesn't lag.
- **Tooltips beside the window (1.36):** Market Trader's tooltips open just outside its window (right, or left when there's no room or the auction house is there), level with what you're hovering, so they never cover its menus. **Settings > Tooltips and hover > Tooltips open** offers beside the cursor or a fixed spot (**Move tooltip** to place it), and **Only show Market Trader tooltips while Alt is held**. An open dropdown menu always sits above any tooltip.
- **Button hovers (1.34):** table buttons say what they'll do when you hover them: Buy and Confirm with the amounts, Search with the next part, Track, Remove, Add.
- **Compact rows (1.32):** table rows are shorter, so more fit on a page. **Settings > Tables > Comfortable table rows** puts back the taller ones.
- **Searches you can see (1.32):** a page that remembers its Find words shows them in the box when it opens, and an empty list says "Nothing matches ..." with **Clear search**.
- **Tables fill the window (1.31):** a taller window shows more rows, including after it docks beside the auction house.
- **The real item tooltip (1.31):** hovering an item in any table shows the game's own tooltip first, with the addon's lines under "Market Trader". Over something crafted, hold **Ctrl** for the recipe that teaches it.
- **Every list is a table (1.30):** My goods (Stock, Bank, Auctions), Today, Crafting > My list and Cooldowns are one-line rows with headings now, the explanation in the hover. My list keeps its groups (each character, then where each craft came from) as heading lines. A table's column lines go with it, so another view's lines never show through.

## Windows and settings

- **Icon**: a gold coin that starts beside the minimap. Click it to open or close the window, or right-click for the Sell page. Drag it anywhere on the screen and it stays there. Hover over it for the age of your prices and how many auctions are undercut. A green marker means new prices are ready.
- **Move**: drag a window anywhere. Let go near the left or right of the screen, or beside the auction house window, and it snaps into place. At the auction house the main window docks beside it by itself. To undo a snap, drag the window away.
- **Resize**: drag the bottom corner. A taller window shows more rows, and a narrow one stacks the text.
- **Scroll**: long lists scroll with the mouse wheel, three rows at a time, or by dragging the bar on their right. The line at the bottom says which rows you're seeing.
- **Collapse**: press **-** to shrink a window to a small tab at the edge. Click the tab to open it again, or drag it up, down or to the other side. The number on **MT** is how many auctions are undercut. A collapsed window stays collapsed next time you play.
- **Close**: press **x** or Escape.
- **Back**: sends the window behind the game's own windows (bags, auction house, mailbox, character sheet). Click anywhere on it to bring it forward again. Tick **Keep Market Trader behind game windows** in Settings to make that the standard: the windows come forward while you use them and go back when you click somewhere else.
- **Tooltips**: show the first three lines. Hold **Shift** for the rest, or tick **Always show full tooltips** in Settings.
- **Colours**: title bars, borders, scroll bars and the chosen buttons take the logged-in character's class colour, darkened so the text stays easy to read.

**Settings in boxes (1.30).** Each group sits in its own framed box with a heading and a line on what it's for. **General**: Windows and look, Tables, Selling and suggestions, Sold alerts and messages, Tooltips and hover, This character and account (Master Chef, Bartering, Greenhouse, your **bank alt**, the **Arcane Salvager**), My playtimes, and Clean up. **Thresholds**: Presets, then Crafting: what counts as worth making; Crafting: cooldowns and your time; Buying: Trades and deals; How busy an item must be; Selling and listing; Gold limits; and Weekday and hour timing. Every box shows its unit (%, a day, of 4 weeks) and its standard value when you've changed it, with **Reset** beside it.

Open **Settings** in `/mkt`, or type `/mkt settings`, to change:
- the size of the main window and the text size
- background opacity, and how far windows fade while your mouse is elsewhere
- locking windows in place, snapping, and opening the Sell page with the auction house
- fitting chances to the gold you are carrying: no more than a quarter of it goes into one thing, and anything you can't afford one of is hidden
- hiding the windows in combat, item tooltips, chat messages and the chime
- how sure a batch should be to sell before it expires: 80%, 85%, 90% or 95%
- the chat line, sound and icon mark when a batch has sold
- showing the icon, and locking it in place
- what herbs, ore veins and beasts are worth when you hover over them, each with its own tick
- keeping the windows behind game windows, and full tooltips

Settings are shared by the characters on your account. If a window goes missing, type `/mkt reset`. That also puts the settings back to normal, but keeps your trades.

## The Ledger (1.30)

**Ledger** at the top of `/mkt` has two views. Only the addon's own records are used, kept on your computer.
- **Account:** everything the account is worth now: each character's gold (as last seen), goods at today's cheapest price (or a vendor's when higher), auctions up and goods in the mail, with how much it moved today, this week and this month. A bar for each day shows the account's value over 14, 30 or 90 days (from the hourly snapshots, with goods at today's prices); hover a bar for that day's split.
- **Transactions:** every sale, purchase, expiry, cancellation, posting, vendor sale and buy, craft, disenchant and letter you mailed, newest first: when, type, item, amount, each, total, fees (deposit and cut), profit against what you paid (oldest purchases first, as on the Sell page), character and where it came from (Deal, Craft, Price check and so on). Filter by period (today, yesterday, 7 days, 30 days, this month, all, or from one date to another as 2026-12-01), type (pick several), character, item, source, profit or losses only, and a smallest amount. The line on top totals what's shown, e.g. "212 rows · 180 sales · 1,084g in · 63g fees · +402g profit · 38 expired". **Copy as CSV** puts the rows in a box to copy.

## Selling junk to a vendor (1.30)

At any vendor, a button under the vendor's window offers **Sell 23 to vendor · 4g 12s**: everything on this character that's grey, has no auction price, or is worth more to a vendor than on the auction house after the cut and a deposit. It never offers My list or kit goods, investments, quest items, keys or pet carriers. Hover it for the list. The arrow beside it opens the list with ticks: untick anything to keep it (remembered). It sells only when you click, a stack at a time, and the vendor's buyback tab can undo a mistake. Untick **Show the sell-junk button at vendors** in Settings to hide it.

## A bank alt for overflow (1.30)

Pick a **Bank alt** in Settings (This character and account). My goods > Stock then shows what to send there in a **Bank alt** column: slow sellers (more than 3 days of your own selling, at about 15% of a day's sales), investments waiting for their price, and anything you mark **Send** (the button cycles Send, Keep, Auto). Your sell queue, My list and kit goods stay with you. The mailbox prepares the letters, one click per letter as for any other letter.

## Your auctions and stock

Open **My stock** on the dashboard, or **My goods** (Stock, Bank, Auctions) in `/mkt`.

- **My auctions** lists every character's auctions with undercut ones first, how many cheaper units are ahead of yours, and whether to leave it or relist.
- **Who holds what** lists your tradeable goods by character: bags, bank, mailbox and on auction. You can search it or pick one character. In game, **Stock** is a table you can sort and search by item or character: Item, Total, Bags, Bank, Mail, Listed, Each (today's cheapest, or a vendor's price marked **v** when higher), Value, Who, and Bank alt. The note says e.g. "212 items · worth 1,834g". Also in game, hovering over an item shows who holds it.
- **Auctions** in game is a table too: Item, Qty, Who, Yours, Cheapest, Under you (how many are listed cheaper), Value and a short verdict: **Cheapest**, **Leave · 161 cheaper** or **Relist**, coloured green, amber or red.

Each character's list is as fresh as your last visit on it. The game only shows your auctions to the character that posted them, so the addon can't see a sale on another character until you log in to it. Auctions recorded more than a day ago are hidden, because they have probably ended.

When you open your auctions at the auction house, the addon says in chat how many are undercut. The prices it compares are from your last scan or price update. For the character you are on there are two buttons:
- **Check** gets the live price.
- **Cancel** appears on undercut auctions. One click cancels one auction. The goods go straight to your mailbox. The Mail panel lists them first to collect, and the Sell page lines up their relist first.

**Leave it or cancel?** Each undercut auction says which is better. Hover over it, or its Cancel button, for the figures:
- **Leave it:** the chance it all sells in the time left. That depends on how many are listed cheaper than yours, and how fast it sells (counting three quarters of sales, because new sellers keep arriving). It also shows what you'd get back.
- **Cancel and relist** just under the others, for the length the Sell page would choose: the chance, what you'd get back, and the new deposit.
- **The deposit:** cancelling loses the one you paid. An expired listing loses it too, so the real cost of cancelling is the chance it would still have sold, plus the new deposit.
- It says **Cancel and relist** only when that's expected to bring in more than the new deposit. It never suggests relisting under what you paid.

It never cancels or relists by itself. An auction isn't called undercut if the cheaper ones should be gone soon.

## Crafting and disenchanting

The **Craft** page covers all nine crafts: alchemy, blacksmithing, leatherworking, tailoring, engineering, enchanting, cooking, first aid and mining (smelting). It uses the cheapest way to get each ingredient: buy it, make it yourself, or get it from a vendor. So a robe may say to weave the bolts and a helm to smelt the bars.

**You only see crafts for professions your characters have.** The addon reads each character's professions when you log in to it, so log in to each crafter once. On the dashboard, open **My professions** on the Craft page to see or change the list. In game, untick **Only crafts my characters have the profession for** in Settings to see everything.

**Recipe filters.** Open each profession window once per crafter. The addon notes which recipes that character knows, and where the game says the others come from. Do it again after learning something new. On the Craft page you can then filter by:
- **Character**
- **Recipes**: I know it, I can learn it now, I need more skill, or not checked yet
- **Where it comes from**: a trainer, vendor, drop, quest, reputation, or on the auction house now

If the recipe itself is for sale on the auction house, it shows the price and how many crafts would pay it back. In game, use the recipes drop-down on **Trades**: **Recipes I know**, **Recipes I can learn** or **Every recipe**.

Once a profession window has been read, Trade, Plan, Home and Trades leave out recipes nobody knows. Before that, sources come from Forever's recipe list and Classic, so some new Forever recipes say the source isn't known. Enchants put straight onto gear aren't included, because they can't be sold.

Crafts that don't pay are hidden until you press **Show**. Anything with a long cooldown, such as Mooncloth, is marked and limited to one.

For gear it works out both ways to earn from it and shows the better one:

- **Craft**: sell it whole, if it really sells. Gear sells slowly, so it needs at least 2 sales a week.
- **Disenchant**: make it, disenchant it and sell the dust, essences and shards, if that pays more or the gear rarely sells.

Disenchant values are averages. One item may give less than it cost, so judge it over ten or more. The chances come from players' recorded results, not from Blizzard.

It leaves out anything that depends on luck:
- Results rarer than 15%, such as the odd shard, count as nothing.
- Nexus Crystals are never counted, and epics are never suggested for disenchanting.
- It is only suggested if making ten would turn a profit about nine times in ten.

 You need Enchanting on one of your characters, with enough skill for the item's level. Gear that binds when crafted can't be sent to another character, so the crafter must also be the enchanter for those.

Recipes that give the same dust share one limit, so a plan doesn't flood the dust market. The addon records what you disenchant, so **My gold** shows your real profit from it.

## Gear lists

On the **Gear** page, type a character's name and paste a best-in-slot list. A table copied from a guide works, and so does one item per line. Each item is marked:
- **Buy it** or **Get it crafted**, whichever is cheaper now.
- **Wait** if it is 25% or more above its usual price (after three days of data).
- **Not for sale** if it isn't listed and no known recipe makes it, such as boss drops.
- **Wearing it** once the addon has seen it on that character.

Crafting costs cover ingredients only. Thread, dye and flux use Classic vendor prices.

## Price targets

Under **Shopping > Alerts > Price targets**, type an item and the most you'd pay, then **Set**. Or type `/mkt target Black Lotus 7g`. When the price gets there:
- a line in chat,
- a red mark on the coin icon until you've seen it (clicking the icon opens your targets),
- a line on the item's tooltip,
- the item at the top of Price targets with a **Search** button that shows it in the auction house window, ready for you to buy,
- an alert on the dashboard's Home page, once you've added your trades file.

Prices come from the hourly file, a scan, or a live check, whichever is newest.

## Weekly report

On Sundays the dashboard's Home page says your weekly report is ready; **Weekly report** in the menu opens it any day. It shows the week's trading profit against the week before, sales, best and worst items, which strategies worked, investments, price targets reached, and the week ahead: the reset, raid openings, and the best things to buy or make and hold for a week.

## Alerts

The **Home** page shows price targets you set, undercut auctions, goods ready to sell, goods losing value, gear within your limit and the best new chances. Open any item and press **Watch** to follow it. **Turn on pop-ups** works while the page is open in a browser tab. Dismissed alerts come back after a day if they still apply.

Alerts about your own auctions use the last trades file you added, so add it again after you play.

**Adding your trades without copying anything.** With automatic updates on, Windows keeps a copy of the addon's file at `Documents\Market Trader\MarketTrader.lua` after you log out. On **My gold**, press **Choose my trades file** once and pick it. After that the button says **Load my latest trades** and reads the same file again with one click (Chrome and Edge; other browsers ask you to choose it each time). Nothing is uploaded.

Your trades, gear lists and watched items are saved in one browser. To move them, use **Save a backup** on My gold and add that file in the other browser.

**Several characters:** log in to each one once with the addon on. All characters on the same game account share one file. For a second account, add its file too.

## What the addon records

- Auction house sales, purchases, expired and cancelled auctions, read from your mail. Open your mailbox before another addon empties it.
- What you list and the deposit paid.
- What you disenchant and what it gives.
- Which professions each character has, the recipes it knows, and where the others come from.
- Tradeable goods in your bags, bank, mailbox and auctions.
- Vials and other followed goods bought from a vendor, and anything you sell to one.
- The gear each character is wearing.
- Your gold, followed goods in your bags and bank, and your auctions, for net worth. Open **Auctions** at the auction house now and then so it can see your listings.

- Profession cooldowns on each character.
- Your price targets, favourites, kit choices, Master Chef and Bartering ranks, which workstation each recipe needs, and what each consumable does.

**Keeping the file small.** At each login, records over 90 days old are folded into monthly totals: money in and out, sales, and expired or cancelled listings. **Investments > Results** shows those months under **Earlier months**. Purchases you still hold as investments, and each character's newest gear, are kept as they are. The dashboard's My gold only sees the last 90 days in detail from then on.

**When you log in**, one chat line sums up what happened since this character was last on: sales read from the mail, listings that ended, investments past their sell-by date, and how old the prices are.

Purchases are credited to whichever strategy was recommending the item when you bought it. Otherwise they count as your own pick. If you typed an amount on a suggestion, its target price and sell-by date are kept for **My investments**.

## What to expect

The tracker loads older price history for everything it follows, up to 28 days by the hour, so most features work early. On top of that, one daily download fills in day-by-day prices and rough sales figures for everything else, so most items have a usual price from the first run. The hourly history arrives in batches of up to 250 an hour, so allow most of a day for all of it. It starts with the goods you always follow and the busiest crafting materials and consumables. Those runs take up to 10 minutes each. The dashboard shows how far it has got, and so does the addon when you log in.

**"Too new to know its usual price"** means an item is still waiting for that history, or has less than a day of prices. Load a newer price file later and it clears.

| Feature | With older history | Without it |
|---|---|---|
| Market labels | First run | 12 hours |
| Usual prices, deals, gaps | First run | 1 day |
| Rising items | First run | 4 days |
| Best hour, and when to list | First run | 14 full days |
| Best day of the week | If three full weeks are loaded | 3 full weeks |

## Where prices come from

- **Blizzard**: every price from the hour you start.
- **auctionhouse.tk.gg**: the history from before that, and any hours your tracker missed since. It reads the same Blizzard data. The tracker checks its prices against Blizzard's and ignores it if they don't match. Set `starter_history` to `false` in `config.json` to turn it off.
- **Umbral Market**: once a day, daily prices for every item, and roughly how many sell in a day. Both only fill in where the tracker can't judge for itself yet.
- **AH Ledger**: its live price and last 7 days appear on each item's page as a second opinion. Its terms don't allow saving its data, so nothing is stored and it isn't used in the calculations.

**Nothing from the auction house is kept longer than 30 days.** Blizzard's terms for its API require that, so there is no setting for it. Your own trades aren't affected. They are kept for as long as you like.

## How sure the chances are

Every chance ("sells within 3 days about 86% of the time") is checked against what really happened. Once a day the tracker goes back 8, 11 and 14 days, works out the chance it would have given then for a sample of about 300 busy goods, and sees what really sold in the days after. That gives a table from the chance it worked out to how often things really sold, separately for a day, 3 days and a week. Every chance shown is corrected by that table, and then pulled a little lower so the best-looking picks don't promise more than they keep. Every suggestion it makes is followed too, and once enough have run their course they're added in.

Before this, the chances were far too low: a 45% chance to sell within a day really sold 81% of the time, and 66% within a week really sold 92% of the time. So your 70% settings were really asking for about 90%, and good crafts and trades were hidden. Now 70% means about 7 times in 10.

## How strategies are scored

Every call the tracker makes is followed, whether or not you act on it. It hits its target if the item later sells while its cheapest price is at or above the target price. If that doesn't happen in time (two to three days, or a week for Day of week), it is closed at the price then, win or lose. Scores cover the last four weeks. Price gaps are scored as if nobody bought the cheap units, so they look a little worse than they are.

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
- `follow_all_materials`: `true` follows every crafting material and consumable. `false` goes back to the busiest goods only.
- `max_other_goods`: how many other goods to follow on top.
- `deal_discount_percent`, `min_trade_margin_percent`: how picky to be.
- `min_chance_profit_copper`: chances worth less than this in total are left out. 5000 is 50 silver.
- `min_timed_profit_copper`, `max_timed_spend_copper`: the least profit and the most to spend on one item in the Daily, 3 days and Weekly tabs. 3000 and 500000 are 30 silver and 50 gold. Add these lines yourself if you want to change them.
- `cheap_item_copper`, `min_sales_per_day_cheap`, `min_sales_per_day`: goods under the first price (2000, which is 20s) must sell more than the second number a day (100). Dearer goods must sell at least the third (10). Add these lines yourself too.
- `blizzard_news`: `true` reads Blizzard's hotfix posts every hour. `false` turns it off. Add this line yourself if you want to change it.
- `crafting`: `"all"`, or a list such as `["alchemy", "tailoring"]`. A shorter list makes the dashboard quicker.
- `item_ids`: add this if an item can't be found, for example `"item_ids": {"Death Lotus": 123456},`
- `house_id`: 110 Alliance, 113 Horde, 116 Blackwater (all PvP).
- `compare_with_house_id`: `0` (the setting now) means no **Other house** trades. Set it to `116` to compare with Blackwater again: buy there and sell at your own house. You have to collect the goods there in person, and the gap can close while you travel.

## If something goes wrong

**Which version am I on?** It's in the main window's title, next to "Market Trader", at the bottom of Settings, and in the coin icon's tooltip. Or type `/mkt version`.

**A break-even or price looks wrong.** Click **Report** in the Sell page (or type `/mkt report` and the item's name), press Ctrl+A then Ctrl+C in the box, and send it to Claude.

**A herb or vein shows no price.** Hover over it, then type `/mkt tip`. It says what the tooltip said, whether it matched a herb or vein in the price file, and any error.

**On Blizzard's site**
- **500 INTERNAL_SERVER_ERROR when you save the client**: the name is usually taken already. Change it and try again.
- **"TOU Acceptance Required"**: log out of the developer site, log in again, and accept the terms if it shows them. Then retry.

**On GitHub** (open **Actions**, click the red run, then the red step)

| What you see | What to do |
|---|---|
| "Missing API keys" | Redo step 3. The two names must match exactly. |
| "Blizzard rejected the API keys" | A key was pasted wrongly. Copy both again from Blizzard and update them in step 3. |
| "Upload market-trader.zip to this repository first" | Redo step 5. |
| "Publish the dashboard" is red | Redo step 4, then press **Run workflow** again. |
| **Update prices** isn't in the list | The file name in step 6 is wrong. It must be `.github/workflows/hourly.yml`. |
| "Blizzard is unavailable" | Nothing is broken. It tries again by itself. |
| The last update was hours ago | Open **Hourly clock**. One run should say **Waiting**. If none does, press **Run workflow** there. |
| "The hourly-clock environment needs a wait timer" | Redo step 8, parts 1 and 2, then run **Hourly clock** again. |

**On the dashboard**
- **The page isn't found**: wait a few minutes after the first green tick, then reload.
- **"Recipes haven't loaded yet"**: they are tried again every day.

**In game**
- **"You are not in a party"**: you typed `/mt`, which the game uses for "main tank". Type `/mkt`.
- **`/mkt` does nothing**: check the folder in Part 2, step 3, and that the addon is ticked on the character screen.
- **"No prices loaded yet"**: install the addon from your dashboard, not from the project zip.
- **Update prices.bat can't download**: check that your dashboard opens in a browser.
- **New prices keeps saying nothing newer has arrived**: check the age of the prices on your dashboard. If those are new, double-click **Automatic updates.bat** to see whether it's on.
- **The icon is missing**: type `/mkt reset`, or tick **Show the Market Trader icon** in Settings.
- **A window is missing**: type `/mkt reset`.
- **Scan is greyed out**: open the auction house first.
- **The scan doesn't answer**: the auction house is busy. Try again in a minute. Your last prices are kept.
- **Cancel says the game hasn't listed your auctions yet**: open the auction house's own **Auctions** tab once, then try again.
- **It says to close the game completely**: a new version was installed while you were playing. `/reload` isn't enough for that.
- **An error**: type `/console scriptErrors 1`, make it happen again, and send Claude a screenshot.

## Updating later

When you get a new version:
1. If you were also given a new `hourly.yml` or `clock.yml`: on the **Code** tab, open the `.github` folder, then `workflows`. Press **Add file > Upload files**, drag them in and press **Commit changes**. They replace the old ones.
2. Go back to the main page of the repository and upload the new `market-trader.zip` as in step 5. Then open **Actions > Update prices** and press **Run workflow**.
3. After the green tick, double-click **Update prices.bat** in your `MarketTrader` folder. It installs the new addon as well.
4. Close the game completely and start it again.

Your settings, trades and price history are kept. **Coming from version 1.8.0 or older?** That bat file can only fetch prices. So this once, download the addon from **My gold > Add your trades**, and replace the old `MarketTrader` folder with it.

## Limits

Price history and strategies cover goods that stack, plus gear that professions make. Other gear has current and recent prices only. Healing potions are followed but not costed, because Forever moved them to First Aid. All sales figures for the market are estimates; your own results come from the game's records.

## Credits

Auction data: Blizzard Battle.net API. Starter history: [auctionhouse.tk.gg](https://auctionhouse.tk.gg/). Second opinion: [Prices from AHledger](https://ahledger.com/). Item names, recipes and daily prices: [Data by Umbral Market](https://umbralmarket.com/forever), refreshed daily. Gathering averages: [Farmboy](https://farmboy.evyl.net), from players' records on Wowhead, and [cMaNGOS classic-db](https://github.com/cmangos/classic-db) (GPL-3.0). Unofficial and not affiliated with Blizzard.
