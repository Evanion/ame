-- Plain-language explanations: hover text for columns and stat cards, and the Guide tab.
local _, ns = ...
local L = ns.L

local W = ns.Widgets
local Help = {}
ns.Help = Help

-- Hover explanations and glossary entries. A term: { title, text }, and for a long one `more`: the blocks that follow
-- the text on its glossary page (paragraphs and lists, as in an article). A tooltip reads them as one text.
local function UL(...)
  return { list = { ... } }
end

Help.TERMS = {
  name = {
    L["Item"],
    L["Click a row to open its price chart. Click the star to add it to a watchlist. The bars after the name show how much to trust the numbers: 3 green = plenty of recent scans, 2 amber = some, 1 red = few or old."],
  },
  market = {
    L["Market price"],
    L["What the item typically sells for right now."],
    more = {
      UL({
        L["From full listing data"],
        L["the average of the cheapest 15-30% of the supply on the auction house, which ignores a few cheap or absurd listings."],
      }, {
        L["From a browse summary"],
        L["only the cheapest listing is known, so it's the lowest price. Many scanners read this by default."],
      }),
    },
  },
  min = { L["Lowest"], L["The cheapest single listing seen in the latest data."] },
  avg = {
    L["Average"],
    L["The average daily market price over the chosen period (Settings > Average period, 7 days by default). Compare it with today's market price to see if the item is cheap or expensive right now."],
  },
  change7 = {
    L["7-day change"],
    L["How much the market price moved compared with 7 days of data ago. Green is up, red is down."],
  },
  vol30 = {
    L["Volatility"],
    L["How much the price jumps from day to day (the spread of daily % changes over 30 days). Low numbers mean a stable, predictable item; high numbers mean risky swings - and bigger opportunities."],
  },
  qty = {
    L["Supply"],
    L["How many are listed in the latest data. On the item page the % next to it is the weekly supply trend: falling supply often comes before rising prices."],
  },
  marketDay = {
    L["Market/day"],
    L["What the whole market's daily sales of an item would earn at this recipe's profit: profit per craft times how many sell a day."],
    more = {
      UL(
        L["It's the size of the opportunity, not your income: you'd sell a share of those, after the other sellers."],
        L["A recipe with a cooldown (a transmute) earns it only as often as the cooldown allows: the sidebar says how often."],
        L["Use it to compare recipes: a big Market/day with few sellers is the best kind."]
      ),
    },
  },
  sellRate = {
    L["Sells per day (estimate)"],
    L["How fast the item moves: units that disappeared between consecutive full scans of this auction house, per day, over the last week."],
    more = {
      L["Scans can't tell a sale from a listing that expired or was cancelled, so not everything that disappeared counts as sold:"],
      UL({
        L["Listed by you or your guild"],
        L["only the item's sell-through share counts. An item reposted every day that never sells drops to about 0."],
      }, {
        L["Listed by nobody you know"],
        L["the market's share counts: the sell-through of everything that has been listed (about 40% until there's enough of it). Treat those as estimates."],
      }, {
        L["Never more than are listed now"],
        L["nobody can buy more than that today."],
      }),
      L["A cheap item that never sells is a trap; a high number means you can sell a stack quickly. Needs a few full scans on the same day to show."],
    },
  },
  sellThrough = {
    L["Sell-through"],
    L["How much of what was listed actually sold, in units: sold / (sold + expired + cancelled)."],
    more = {
      L["It comes from real auction outcomes: your auction mail and cancels, and your guildmates' (shared automatically). Recent ones count most."],
      L["With a few outcomes it takes over from the scans for:"],
      UL(
        L["the sales rate."],
        L["what a listing nets (VENDOR, DE)."],
        L["the value of what you hold: the market price when it sells, the vendor's price when it doesn't."]
      ),
    },
  },
  syncProtocol = {
    L["Sync protocol"],
    L["How AME shares with your guild."],
    more = {
      UL({
        L["v2 (the default)"],
        L["sends each scan once to the whole guild, in small numbered pieces. A lost piece is sent again on its own, a /reload doesn't start a transfer over, and hours you missed, up to a week back, are filled in from whoever has them: the 7D chart has a point for every hour someone scanned."],
      }, {
        L["v1"],
        L["the original: each player asks for each scan separately, over the last 48 hours."],
      }),
      L["Pick v1 if sync seems to slow your game; v2 players keep sharing with you. Trusted players outside the guild always use v1."],
    },
  },
  signal = {
    L["Signal"],
    L["What to do with the item today. It compares the item with itself, and it's a hint, not financial advice."],
    more = {
      UL({
        L["BUY"],
        L["today's price is unusually low for this item: at least 1.5 standard deviations below its own 30-day average."],
      }, {
        L["SELL"],
        L["unusually high by the same measure."],
      }, {
        L["HOLD"],
        L["within its normal range: keep it if you own it, no edge to buy."],
      }, {
        L["WAIT"],
        L["cheap, but sellers are dumping: wait for the bottom."],
      }, {
        L["VENDOR"],
        L["after the AH cut and the listing deposit, the auction house pays less than a vendor would: sell it to a vendor."],
      }, {
        L["DE"],
        L["the enchanting materials it disenchants into are worth more than listing it nets (and than a vendor pays): disenchant it, or sell it to an enchanter. Worked out from the classic disenchanting rules and today's material prices."],
      }),
      L['BUY, SELL, HOLD and WAIT need 7+ days of history ("-" until then).'],
      L["When one of your characters knows a recipe that makes it into something worth more (silk cloth into silk bandages, say), the item page says so instead: make that first, then vendor or post it."],
      L["The market phase beside it reads the week's price move against supply: see Market phase."],
    },
  },
  confidence = {
    L["Confidence"],
    L["How much to trust the numbers: 3 green bars = plenty of recent scans, 2 amber = some, 1 red = few or old. More scans of the item (full scans or searches) raise it."],
  },
  vsAvg = {
    L["vs average"],
    L["Today's market price against the average over the chosen period (Settings > Average period). -20% means 20% cheaper than usual."],
  },
  age = {
    L["Data age"],
    L["How old the latest price for this item is. A row fades when the item hasn't been seen on the auction house for more than 3 days: what it shows is its last known price."],
  },
  phase = {
    L["Market phase"],
    L["The week's price move read against what supply did over the same week."],
    more = {
      UL(
        { L["Shortage"], L["the price rose while supply fell."] },
        { L["Steady demand"], L["the price rose on steady supply."] },
        { L["Sellers piling in"], L["the price rose and supply rose with it."] },
        { L["Tightening"], L["the price held while supply fell."] },
        { L["Balanced"], L["neither moved much."] },
        { L["Pressure building"], L["the price held while supply rose."] },
        { L["Sellers withdrawing"], L["the price fell and supply fell with it."] },
        { L["Weak demand"], L["the price fell on steady supply."] },
        { L["Dumping"], L["the price fell while supply rose."] }
      ),
    },
  },
  score = {
    L["Score"],
    L["An opportunity ranking from -100 to +100. Higher means the item is further below its usual price, on a stable item, with an upward trend. Around 0 means a normal price; negative means pricier than usual. Sort by it to find bargains quickly."],
  },
  arbBuy = {
    L["Buy at"],
    L["The cheapest listing at the auction house you buy from - what the first units cost you."],
  },
  arbSell = {
    L["Sells for"],
    L["The market price at the auction house you sell at: what the item typically sells for there - never more than a few times its 30-day average, so one fantasy listing doesn't make a route."],
  },
  arbNet = {
    L["Net"],
    L["Per item: what it sells for, minus the AH cut, minus the listing deposit, minus what you paid. The deposit is counted for one post of the units the route pays for (or up to 20), 60% of the vendor price for a 24-hour listing - you get it back when it sells."],
  },
  arbUnits = {
    L["Units"],
    L["How many units at the buy house still pay after the cut, of how many are listed there. The first number needs the item's listings: search it at the buy house (it then stays for 6 hours)."],
  },
  arbMargin = { L["Margin"], L["Profit as a share of what you paid. 50% means every 10g spent comes back as 15g."] },
  arbDeposit = {
    L["Deposit"],
    L["What listing one at the sell house costs up front: a share of the item's vendor price (faction AH 5/20/60% for 2/8/24 hours, goblin AH five times that), at least 1 silver. You get it back when it sells and lose it if it doesn't - so a high deposit on a slow seller is real risk."],
  },
  arbSellRate = {
    L["Sells per day at the sell house"],
    L["Estimated units sold per day where you'd sell, never more than are listed there. Compare it with how many you plan to buy: if it sells 5 a day, 100 will take weeks."],
  },
  arbDepth = {
    L["Depth"],
    L["How many units you can buy at the buy auction house before the route stops paying, and the total profit: every listing priced below what one sells for after the cut."],
    more = {
      UL(
        L["It needs the item's listings, so search the item at the buy house first (the Search button does it). It then stays for 6 hours."],
        L["Selling that many still takes time: check Sells/day."]
      ),
    },
  },
  arbAge = {
    L["Data"],
    L["How old the older of the two prices is. Fresh data on both sides makes a route trustworthy - scan both auction houses (alts on this account count) before buying."],
  },
  mxIndex = {
    L["Market index"],
    L["How prices across the whole auction house moved, as one number: 100 thirty days ago. Each day it moves by the average price change of steadily listed items - listed on most days, at least 3 at a time - so one-off and fantasy listings can't move it. Above 100: things got more expensive."],
  },
  mxCpi = {
    L["CPI"],
    L["Consumer price index: what playing costs. Only what players use up (consumables, trade goods, reagents, gems, ammo), weighted by how much gold is spent on each, like a real CPI weighs what households buy."],
    more = {
      L["The weight is sell rate times price. Sell rates need full scans a few hours apart; until there are enough, it weighs by listed value (the status line says which)."],
    },
  },
  mxValue = {
    L["Listed value"],
    L["Everything listed at the last full scan at market price. Each item's price is capped at the outlier limit (Settings, Data) times its 30-day average, so a fantasy listing can't inflate the total. Items too new to have an average can't be capped: Largest by value shows what the total leans on."],
  },
  mxTurnover = {
    L["Turnover (estimate)"],
    L["Gold changing hands per day: each item's sell rate times its price, summed. Sell rates count supply leaving the auction house between full scans, so expired and cancelled auctions count too: read it as an upper bound."],
  },
  mxAuctions = {
    L["Auctions"],
    L["Auctions listed at the last full scan, and the change over the chosen period. Only days with a full scan count: a day of searches sees too few items."],
  },
  mxBreadth = {
    L["Breadth"],
    L["How many steadily listed items rose against how many fell over the chosen period. A rising index with weak breadth means a few items are carrying it."],
  },
  pfValue = {
    L["Holdings value"],
    L["Everything your characters on this realm own, at what selling it nets at your faction's auction house."],
    more = {
      UL({
        L["Counted"],
        L["bags, bank, mailbox, guild banks and active auctions."],
      }, {
        L["Priced at"],
        L["the market price after the cut and the listing deposit (lost as often as listings fail, by the item's sell-through), or a vendor's price when that's more."],
      }, {
        L["Left out"],
        L["items you hid."],
      }, {
        L["As of"],
        L["bank items and auctions count as of the last time you opened the bank or the auction house."],
      }),
    },
  },
  pfCost = {
    L["Average cost"],
    L["What you paid per unit for the units you bought on the auction house (oldest purchases are sold first). Items you looted or crafted have no cost."],
  },
  pfUnrealized = {
    L["Unrealized profit"],
    L["For units you bought on the auction house: what they're worth now (what selling them nets) minus what you paid. It becomes real profit when you sell."],
  },
  pfProfit = {
    L["Realized profit"],
    L["From your auction sales: what you received after the AH cut, minus what you paid for those units (oldest purchases first). Sales of looted or crafted items count fully."],
  },
  pfFlow = {
    L["Sold / bought"],
    L["Gold received from auction sales (after the cut) and gold spent on auction purchases in the chosen period."],
  },
  pfDays = {
    L["Days to sell"],
    L["How long selling everything you hold would take at the item's current sell rate (estimate)."],
  },
  candles = {
    L["Candles"],
    L["Each candle covers one time slot, from 15 minutes up depending on the zoom. It opens at the previous candle's close and closes at the market price; green closed higher, red lower. The thin wick reaches down to the cheapest listing seen."],
  },
  posting = {
    L["Posting price"],
    L["What to post at so it sells within the listing time, instead of undercutting the cheapest listing by 1c."],
    more = {
      L["Buyers take the cheapest listings first, so AME counts:"],
      UL(
        L["the units ahead of you at each price."],
        L["how fast the item sells."],
        L["how often new listings undercut you."]
      ),
      L["From that it works out your chance of selling within the listing time at each price:"],
      UL({
        L["Quick"],
        L["1c under the cheapest listing: nobody is ahead of you. It only shows when it's clearly cheaper than Normal."],
      }, {
        L["Normal"],
        L["the highest price, up to the usual one, that still sells 3 times in 4. When none does, the best price for the chance, counting the deposit you lose if it doesn't sell."],
      }, {
        L["Patient"],
        L["the highest that sells half the time, up to where the price usually peaks within the listing time. How far it swings comes from your scans of the item, else its 30-day volatility."],
      }),
      L["A few cheap listings that will be bought within the hour don't pull Normal and Patient down with them; Quick still goes under them."],
      L["It learns every item's pattern from your scans (busy hours, weekdays, how hard sellers compete) and from your own posts: if items keep expiring at its prices it gets more careful for that item. With little data it borrows from similar items; the bars show how much it knows."],
    },
  },
}

-- a term's whole explanation as one text, for a tooltip: its text, then what its glossary page adds (a list entry
-- reads "Term: text")
function Help.TermText(term)
  local parts = { term[2] }
  for _, b in ipairs(term.more or {}) do
    if type(b) == "string" then
      parts[#parts + 1] = b
    elseif b.list then
      for _, item in ipairs(b.list) do
        parts[#parts + 1] = type(item) == "table" and (item[1] .. ": " .. item[2]) or item
      end
    end
  end
  return table.concat(parts, " ")
end

-- a term's glossary page: its text, then the blocks of `more`
function Help.TermBody(term)
  local body = { term[2] }
  for _, b in ipairs(term.more or {}) do
    body[#body + 1] = b
  end
  return body
end

-- show a term's explanation on hover. key: a term, or function(frame) -> term for a reused frame whose term changes
-- (a card's pooled rows); no term, no tooltip
function Help.Explain(frame, key)
  local dynamic = type(key) == "function"
  if not dynamic and not Help.TERMS[key] then
    return
  end
  local function keyOf(self)
    if dynamic then
      return key(self)
    end
    return key
  end
  W.Tooltip(frame, function(tip, self)
    local term = Help.TERMS[keyOf(self) or ""]
    if not term then
      return false
    end
    W.TipText(tip, term[1], Help.TermText(term))
    tip:AddLine(W.Dim(L["Right-click: open it in the Guide's glossary"]))
  end, "ANCHOR_TOP")
  -- right-click: the term's glossary entry on the Guide tab
  frame:HookScript("OnMouseUp", function(self, button)
    local k = keyOf(self)
    if button == "RightButton" and Help.TERMS[k or ""] then
      ns.App:Go("guide", { article = k })
    end
  end)
end

-- the glossary at the end of the Guide: every explained term, in this order
Help.GLOSSARY = {
  "mxIndex",
  "mxCpi",
  "mxValue",
  "mxTurnover",
  "mxAuctions",
  "mxBreadth",
  "market",
  "min",
  "avg",
  "vsAvg",
  "change7",
  "vol30",
  "qty",
  "sellRate",
  "sellThrough",
  "syncProtocol",
  "signal",
  "score",
  "phase",
  "age",
  "name",
  "confidence",
  "posting",
  "marketDay",
  "candles",
  "arbBuy",
  "arbSell",
  "arbNet",
  "arbUnits",
  "arbMargin",
  "arbDeposit",
  "arbDepth",
  "arbSellRate",
  "arbAge",
  "pfValue",
  "pfCost",
  "pfUnrealized",
  "pfProfit",
  "pfFlow",
  "pfDays",
}

-- The Guide's articles, grouped like a documentation site. Each article: key, title, label (optional: a shorter
-- name in the sidebar, e.g. "Market" under "Tabs"; the title otherwise), body (blocks). The glossary group is
-- built from Help.TERMS (Help.GLOSSARY order), so every hover explanation has its own page.
--
-- An article's body is a list of blocks: a string is a paragraph, { h = text } a section heading,
-- { list = { entry, ... } } a bullet list (an entry is its text, or { term, text }: the term stands out), and
-- { example = name } one of AME's own elements drawn live (Help.EXAMPLES), so the text sits next to the thing it
-- talks about. An article is for scanning: a paragraph says one thing in a sentence or two, and what reads as a
-- series (columns, buttons, choices, steps, cases) is a list whose terms are the words on screen.
local H = function(text)
  return { h = text }
end
local EX = function(name)
  return { example = name }
end

function Help.Articles()
  local groups = {
    {
      L["Getting started"],
      {
        {
          key = "start",
          title = L["Getting started"],
          body = {
            L["AME records the auction house while you use it and turns it into price history, charts, signals and posting prices. There's nothing to set up: open the auction house and run a full scan."],
            H(L["Running a full scan"]),
            UL({
              L["Your scanning addon"],
              L["any scan it runs is recorded (Auctionator and others)."],
            }, {
              L["Full scan"],
              L["the button in AME's title bar while the auction house is open. On the game's own auction house window it sits by the close button, when no scanning addon is loaded."],
            }, {
              "/ame scan",
              L["the same scan, from chat."],
            }),
            L["The game allows one full scan every 15 minutes. After one, the button counts down to the next (Rescan in 12:34): your scan is already recorded."],
            L["Until there are prices, Home shows three steps to get going: scan the auction house, record your professions, and visit your bank so Portfolio counts what you hold there. Prices your guild shares stand in for the first."],
            H(L["After your first scan"]),
            UL({
              L["Right away"],
              L["browse the Market tab and see posting prices."],
            }, {
              L["With a scan a day"],
              L["signals, trends and sell rates fill in: they need history."],
            }, {
              L["After a week"],
              L["they mean the most."],
            }),
            H(L["Opening AME"]),
            UL({
              "/ame",
              L["opens the window."],
            }, {
              L["The minimap button"],
              L["left-click opens the window, right-click Settings. Hover it for the last full scan and the top buy signals. When something waits on you it carries a count, and a click opens the notifications."],
            }, {
              L["At the auction house"],
              L["AME's window opens in place of the game's (see At the auction house)."],
            }, {
              L["With a profession"],
              L["AME's Crafting tab opens in place of the game's window (see Profession window)."],
            }),
          },
        },
        {
          key = "tooltips",
          title = L["Item tooltips"],
          body = {
            L["Every item tooltip in the game gets AME's block. Turn it off, or change the average it compares with, under Settings, Tooltips & charts."],
            H(L["What it shows"]),
            UL({
              L["Source"],
              L["which auction house the prices come from and how fresh they are."],
            }, {
              L["Market price"],
              L["per item and, when you own more than one, for all of yours on the right, with what a vendor pays for them all."],
            }, {
              L["Disenchant"],
              L["for gear, what disenchanting it is worth: its materials at what selling them nets, as the DE signal counts them."],
            }, {
              L["Yours"],
              L["how many you have and where (bags, bank, mailbox, guild banks), how many you have up for sale, and what the ones in your bags and bank are worth at the market price. Handy for knowing when you've farmed enough."],
            }, {
              L["Against its average"],
              L["how it trades against its average, how many sell a day, and its sell-through when real outcomes exist."],
            }, {
              L["Signal"],
              L["with its reason: what price and supply are doing, or for DE and VENDOR how much disenchanting or a vendor beats listing it."],
            }),
            L["Prices are your own faction's auction house. When the goblin auction house pays clearly more, even after its bigger cut, a line says so."],
            H(L["Hold Shift for more"]),
            UL({
              L["Disenchants into"],
              L["each result with its chance and value."],
            }, {
              L["Yours"],
              L["per character and guild bank, with your average cost."],
            }, {
              L["Auction houses"],
              L["every auction house you have prices for and what a listing there nets after its cut and deposit. For the goblin auction house also how much it sells a day and how fresh its prices are."],
            }, {
              L["Price"],
              L["the lowest listing, the average, the week's change, and what to post at (the Normal price) with how soon it should sell, its chance to, and for gear the deposit it risks."],
            }, {
              L["Data"],
              L["how much data it rests on, the supply trend, volatility and the score."],
            }, {
              L["Who can make it"],
              L["for a craftable item: your characters, your guild and trusted players."],
            }),
            L["On another auction house's line, alt there marks the other faction's when one of your characters on this market is of it; each counts once it has logged in."],
            L["Always show details keeps all of it open without Shift."],
            H(L["Good to know"]),
            UL(
              L["Guild banks count as AME last saw them: open the guild bank once (each tab) to count it."],
              L["On a small screen with a large UI scale, tooltips leave out the freshness, holdings and context lines on their own."]
            ),
            H(L["Crates and writs"]),
            UL({
              L["A Waylaid Crate"],
              L["lists its bundles with what each costs to fill and what that comes to for each Merchant's Favor, the cheapest first."],
            }, {
              L["A Craftsman's Writ"],
              L["shows the item it asks for, the cheapest way to get it and what that comes to for each point of reputation."],
            }),
            L["When you don't hold the crate or writ, a line under them adds its own price. No Shift needed."],
            H(L["Recipes"]),
            L["A recipe's tooltip (pattern, plans, formula...) also shows what it makes at today's market price, and what one craft earns after the reagents and the auction house's cut and deposit. Red means it loses money."],
            L["Source says where the recipe comes from: which vendor sells it, where and for how much, or what drops it. AME learns this as you and your guild play, from merchants you open and recipes you loot, and shares it. Until someone has seen it, it shows the game's own source text."],
            L["It prices as the Crafting tab and the profession window do:"],
            UL(
              L["each reagent bought at market, from a vendor or crafted by a recipe you know, whichever is cheapest."],
              L["an item searched in the last hour at its cheapest listing."]
            ),
            L["Only the Crafting tab also counts the reagents you hold."],
          },
        },
        {
          key = "data",
          title = L["Where the data comes from"],
          body = {
            L["AME listens to the game's own auction house APIs, so every scan and search you run is recorded. Nothing extra is scanned."],
            UL({
              L["From any window"],
              L["the default auction house window or any scanning addon. It works well with addons like Auctionator."],
            }, {
              L["Kept apart"],
              L["history is kept per market (realm or Forever ruleset) and auction house."],
            }, {
              L["Shared"],
              L["guild members running AME share their full scans automatically."],
            }, {
              L["Searches of several pages"],
              L["a search whose results fill several pages (the classic auction house window, Auctionator on Forever) is recorded once its last page is in. One you leave after the first pages isn't: its cheapest listings alone would set the market price too low."],
            }),
            H(L["Quick scans and full scans"]),
            UL({
              L["A quick scan"],
              L["reads only each item's cheapest listing. Auctionator's Full Scan button runs one by default. AME then sets the market price from how far above the cheapest that item usually sells."],
            }, {
              L["A detailed scan"],
              L["reads every listing, and is what AME learns that from: /ame scan (or the Full scan button without a scanning addon), Auctionator's replicate full scan, and your searches."],
            }),
            L["Run a detailed scan now and then and quick scans stay accurate; candles keep their wicks."],
            L["AME's own full scan (the Full scan button, /ame scan) is detailed by default: every listing, once per 15 minutes. Settings, Data can make it fast instead: each item's cheapest listing, any time."],
            H(L["Other auction houses"]),
            L["The button in the title bar picks which auction house you're looking at: yours, the other faction's or the goblin AH. Each keeps its own history; scan there (any character on this account counts) to fill it."],
            H(L["Regions"]),
            L["Characters in more than one region (US and EU, say) each see their own region's data. AME switches when you log in."],
            UL(
              { L["Kept per region"], L["prices and history, your ledger, your characters and their professions."] },
              { L["Shared"], L["settings, watchlists and shopping lists."] }
            ),
            H(L["Importing from Auctionator"]),
            L["If Auctionator is installed, AME imports its recent daily prices for days it has no data for, once, when you open the auction house - your faction's only. The Import button under Settings, Data does it again."],
            H(L["Random-suffix gear"]),
            L['Gear with a random suffix ("of the Monkey", "of Magic") is tracked per suffix, since each sells at its own price. Charts, tooltips and your portfolio use the suffix of the item in hand.'],
            H(L["What really sells"]),
            L["Scans see listings disappear, but not why: sold, expired or cancelled look the same. So AME also counts real outcomes, and shares them with your guild:"],
            UL(L["sales and expired items, from your auction mail."], L["auctions you cancel."]),
            L["That sell-through corrects the sales rate, the VENDOR and DE signals and your portfolio's value for every item someone has listed."],
            H(L["How long history is kept"]),
            UL(
              { L["2 days"], L["every scan (the 2D chart)."] },
              { L["7 days"], L["a point per hour (the 7D chart)."] },
              { L["60 days"], L["a point per day."] },
              { L["A year"], L["a point per week."] },
              { L["Your ledger"], L["90 days."] }
            ),
            H(L["Backing up your history"]),
            L["AME keeps everything in two files in your game folder, under WTF, Account, your account's name, SavedVariables. Every character on the account shares them."],
            UL(
              { "AzerothMercantileExchange.lua", L["settings, ledger, lists, alerts."] },
              { "AzerothMercantileExchange_History.lua", L["every auction house's price history."] }
            ),
            L["The game writes them when you log out or /reload, so copy both with the game closed to back them up, and put them back the same way to restore."],
          },
        },
        {
          key = "window",
          title = L["The window"],
          body = {
            H(L["The title bar"]),
            UL({
              L["The arrows"],
              L["go back and forward through the screens you opened, as in a browser."],
            }, {
              L["The auction house button"],
              L["says which auction house you're looking at. When you have prices for more than one it picks between them: yours, the other faction's or the goblin AH."],
            }, {
              L["The tabs"],
              L["Home, Market, Item, Crafting, Guild, Portfolio and Guide."],
            }, {
              L["The cog"],
              L["opens Settings; click it again to go back."],
            }, {
              L["The bell"],
              L["opens the notifications, with a count of the ones you haven't seen."],
            }),
            L["At the auction house the title bar also has the Full scan button, and a row of Buy, Sell and Auctions hangs under the window."],
            H(L["Moving and resizing"]),
            UL({
              L["Move"],
              L["drag the window."],
            }, {
              L["Resize"],
              L["drag the bottom-right corner."],
            }, {
              L["Scale"],
              L["under Settings, General: AME's size, without touching the rest of your UI."],
            }, {
              L["Esc"],
              L["closes it."],
            }),
            L["AME remembers the size and where you put it. At the auction house it grows taller for the visit. It opens on Home each time you log in."],
            H(L["Beside the game's auction house window"]),
            UL({
              L["Docked"],
              L["when there's room, AME sits against the game's window (Settings, Window) and goes back to its own place afterwards."],
            }, {
              L["The Item page follows"],
              L["search for an item there, or put one in its sell slot, and the Item page shows that item."],
            }),
            H(L["Narrow windows"]),
            L["Under 900 wide the title folds to AME and the screens switch to a compact layout: narrower sidebars, and on Market the modes and categories as dropdowns."],
            H(L["The status row"]),
            L["The row at the bottom describes what you're looking at on the left. On the right: a scan's progress, what AME is working on in the background, your version, and Update available when someone you share with runs a newer one."],
            H(L["Colours and fonts"]),
            UL({
              L["Colours"],
              L["the accent follows the auction house you're looking at, or stays Horde red, Alliance blue or Goblin gold."],
            }, {
              L["Colour-blind friendly palette"],
              L["blue and orange in place of green and red."],
            }, {
              L["Text font, Heading font, Bar texture"],
              L["AME's own, or any from your other addons' media packs (LibSharedMedia)."],
            }),
          },
        },
      },
    },
    {
      L["Tabs"],
      {
        {
          key = "tabHome",
          title = L["Home"],
          body = {
            L["Home is where AME opens: what needs you now, and what's worth doing today."],
            UL({
              L["Net worth"],
              L["your gold and what you hold, with the week's change once there's a week of history."],
            }, {
              L["On the auction house"],
              L["what you have listed, and how many auctions are undercut."],
            }, {
              L["Profit, 7 days"],
              L["from your sales and purchases."],
            }, {
              L["Market"],
              L["whether prices got dearer or cheaper this week."],
            }),
            H(L["To do now"]),
            L["On the left, what waits on you. At the auction house, what you came there to do comes first."],
            UL({
              L["ALERT"],
              L["a price alert that fired in the last day. Open shows the item."],
            }, {
              L["COOLDOWN"],
              L["a profession cooldown that is ready, with what it makes today. Queue puts it on the craft queue."],
            }, {
              L["REQUEST"],
              L["a craft someone asked of you. Answer opens it."],
            }, {
              L["AUCTIONS"],
              L["some of your auctions are undercut. Review opens them, at the auction house."],
            }, {
              L["BAGS"],
              L["your bags hold items worth posting. Sell opens them, at the auction house."],
            }, {
              L["SCAN"],
              L["your prices are over three hours old. Until a fresh scan, Worth doing today is greyed: its numbers may be stale."],
            }),
            H(L["Worth doing today"]),
            L["On the right, up to three of each kind:"],
            UL({
              L["CRAFT"],
              L["a recipe that earns, which one of your characters can make now."],
            }, {
              L["BUY"],
              L["an item on your watchlists at least 10% under its usual price."],
            }, {
              L["STOCK UP"],
              L["a consumable you use up, while it's cheap (see below)."],
            }, {
              L["REFINE"],
              L["a stack you hold that is worth more crafted into something else."],
            }, {
              L["CARRY"],
              L["an item that sells for more at another auction house."],
            }, {
              L["LEARN"],
              L["a recipe for sale that one of your characters could learn, with how soon it pays back."],
            }),
            H(L["Your gold"]),
            L["Your gold draws the gold all your characters on this realm hold together. AME notes each character's gold whenever it changes, so the line grows as you play:"],
            UL(
              { "1D", L["a point an hour, after your first hours."] },
              { "2D", L["once a day is in."] },
              { "7D", L["a point a day, after two days."] },
              { "30D", L["after a week."] }
            ),
            L["Pick a range above the line; the longest is shown until you do. Hover the line for a point's total. A character counts at its last known gold for the times AME didn't see it."],
            H(L["Waiting in your mail"]),
            L["Beside it, what waits in each character's mailbox - gold from sales and items - as the mailbox was last opened, the one whose first mail runs out soonest first. Mail runs out after 30 days."],
            H(L["Stock up"]),
            L["Stock up rows are the consumables you use up yourself (potions, elixirs, flasks, food, scrolls, bandages, reagents and ammo) while they sell at least 10% under their usual price, the 30-day average."],
            UL({
              L["How many"],
              L["about a week of your use, less what your characters already have (bags, bank, mailbox and guild banks), and no more than is listed or your gold buys."],
            }, {
              L["On the right"],
              L["what that saves against the usual price."],
            }, {
              L["Buy"],
              L["at the auction house: opens the item with that amount in its buy card."],
            }, {
              L["To a list"],
              L["away from it: puts it on the Stock up shopping list with the usual price as its top price, so Search all buys it on your next visit."],
            }),
            H(L["How AME learns what you use"]),
            L["From your own play since you installed it. Each character learns on its own, and Home adds up your characters on this realm."],
            UL({
              L["Used"],
              L["an item that leaves your bags, except at a vendor, the bank, the mailbox, the auction house, a trade, a profession window or a quest giver, or when you delete it."],
            }, {
              L["Shown"],
              L["once you've used at least 4 of it on 2 different days in the last 4 weeks."],
            }, {
              L["Its first week"],
              L["what you used is spread over the whole week."],
            }),
          },
        },
        {
          key = "tabMarket",
          title = L["Market"],
          body = {
            L["The Market tab is the auction house's prices, four ways. It reopens on the one you used last."],
            UL(
              { L["Overview"], L["the whole auction house at a glance (see Market overview)."] },
              { L["Auctions"], L["every item with history, to filter and sort."] },
              { L["Arbitrage"], L["what sells for more at another auction house (see Arbitrage)."] },
              { L["Lists"], L["your shopping lists, your watchlists and the guild's (see Shopping lists)."] }
            ),
            H(L["Finding items"]),
            L["On Auctions:"],
            UL({
              L["The sidebar"],
              L["All items, a watchlist, your alerts, or a category: click one to open its subcategories. Armor opens to Cloth, Leather, Mail and Plate, and each of those to its slots (Head, Chest, Hands...)."],
            }, {
              L["Search"],
              L["by name. Double-click the box to clear the search and every filter."],
            }, {
              L["Quality"],
              L["Common and better unless you change it."],
            }, {
              L["Signal"],
              L["only the items with the signal you pick."],
            }, {
              L["min g, max g"],
              L["a price range, in gold."],
            }, {
              L["Filters"],
              L["required level and item level (ranges like 20-30, 40 or 40-), and Usable by you."],
            }),
            EX("signalFilter"),
            L["Usable by you keeps items your character's level allows and, for weapons, armour and recipes, whose tooltip shows nothing in red: a weapon or armour type you can't use, a skill you lack, a recipe you know."],
            L["Active filters show as chips under the toolbar: click one to remove it, or Clear all. A watchlist shows every item on it, whatever the filters say; the name search still narrows it."],
            H(L["Views and columns"]),
            UL({
              L["Views"],
              L["saves the filters you use often and brings them back in one click."],
            }, {
              L["Columns"],
              L["picks which columns show; the button says how many are hidden."],
            }, {
              L["A column header"],
              L["click it to sort, again to reverse. Hover it for what the column means."],
            }),
            H(L["A row"]),
            UL({
              L["Click"],
              L["opens the item."],
            }, {
              L["The star"],
              L["puts it on a watchlist."],
            }, {
              L["Right-click"],
              L["its menu: watchlists, a shopping list, who can make it, an alert, a link in chat, or hiding it."],
            }, {
              L["Shift-click"],
              L["with a chat box open, puts its link in chat, as from your bags: every item name in AME is a link."],
            }),
            H(L["Faded rows"]),
            L["A faded row is an item nobody has seen on the auction house for more than three days."],
            UL(
              L["Its price, signal and score are from the last time it was listed, not from today."],
              L["A full scan doesn't brighten it unless the item is listed again: an item that sold out keeps its last known price."],
              L["Open the item to see how old it is: the chart ends at its last price."]
            ),
            H(L["At the auction house"]),
            L["The search box searches the auction house itself, with the same filters and the category picked in the sidebar. Filters adds Exact name there. See At the auction house for buying."],
            H(L["Hiding items"]),
            L["Items you never trade can be hidden: drinks you buy from a vendor, for example."],
            UL({
              L["To hide"],
              L["Hide from lists, in an item's right-click menu or on its page."],
            }, {
              L["What changes"],
              L["hidden items leave the Market, Arbitrage and Portfolio lists and their totals, on every auction house and character. Portfolio says how many it left out."],
            }, {
              L["What doesn't"],
              L["AME keeps recording their prices, your ledger keeps every sale and purchase, and their tooltips still work."],
            }, {
              L["To unhide"],
              L["Hidden, in the Auctions sidebar, lists them: Unhide is in their menu and on their page. Settings, Tooltips & charts has Unhide all."],
            }),
            H(L["On a narrow window"]),
            L["The modes and the category list become dropdowns, More holds the price range, Filters, Views and Columns, and Supply and Score are hidden."],
          },
        },
        {
          key = "marketOverview",
          title = L["Market overview"],
          label = L["Overview"],
          body = {
            L["Market, Overview is the whole auction house at a glance, like a stock exchange's indexes: is the market getting dearer or cheaper, how much is listed, and where the gold is."],
            L["It needs market statistics, which are off until Show the Market overview is switched on in Settings. Market data takes a little longer to update while it's on."],
            H(L["The cards"]),
            UL({
              L["AME price index"],
              L["starts at 100 thirty days ago and follows every steadily listed item."],
            }, {
              L["Listed value"],
              L["everything listed at the last full scan, at market price."],
            }, {
              L["Turnover (estimate)"],
              L["gold changing hands a day: supply leaving the auction house times its price."],
            }, {
              L["Auctions"],
              L["how many are listed, of how many items."],
            }, {
              L["Breadth"],
              L["the share of items that rose, with how many read Buy and Sell."],
            }),
            L["Each card's change is over the period picked under Change over: 1 day, 7 days or 30 days. Hover a card for how it's worked out. The chart under them draws the last 30 days of the price index, the listed value or the auctions."],
            H(L["Fair numbers"]),
            UL(
              L["Only items listed at least 3 at a time on most days count for the indexes, risers and fallers, so one item reposted every day can't move them."],
              L["Listed value caps each price at the outlier limit (Settings, Data) times its 30-day average."],
              L["Totals come only from days with a full scan."]
            ),
            H(L["Categories and movers"]),
            UL({
              L["Categories"],
              L["each item class's share of the listed value: click one to open it on Auctions."],
            }, {
              L["Biggest risers, Biggest fallers"],
              L["steadily listed items that trade (their gold sold per day in the top half of their category) and of a quality worth trading. They need sell rates, so full scans a few hours apart. Click one to open it."],
            }, {
              L["Largest by value"],
              L["the items the total leans on most: how many are listed, the price each is counted at and what they come to. When a price was capped at the outlier limit, it says what the listings came to before (capped from ...)."],
            }),
            L["A quality worth trading, for risers and fallers:"],
            UL({
              L["White or better"],
              L["consumables, trade goods, reagents, gems, ammo and recipes."],
            }, {
              L["Blue or better"],
              L["weapons and armour."],
            }, {
              L["Green or better"],
              L["the rest."],
            }),
            L["A narrow window shows one column: widen it for breadth, risers and fallers, and the largest items."],
          },
        },
        {
          key = "tabArbitrage",
          title = L["Arbitrage"],
          body = {
            L["Market, Arbitrage lists items you can buy at one auction house and sell at another for a profit after the cut: your faction's and the goblin AH, for example."],
            L["Each auction house keeps its own history, so scan both (alts on this account count). Hover the columns for details."],
            H(L["A route, broken down"]),
            EX("route"),
            L["Click a route for what it pays after the cut and the deposit, and how fresh each side's price is."],
            UL({
              L["Units"],
              L["how many at the buy house still pay. It needs the item's listings: search it at the buy house."],
            }, {
              L["Sells/day"],
              L["how fast it sells where you'd sell. If it sells 5 a day, 100 will take weeks."],
            }, {
              L["Data age"],
              L["the older of the two prices. Fresh data on both sides makes a route trustworthy."],
            }),
            L["Routes paying over 2000% are gold transfers between factions, not trades: they're hidden and counted."],
            H(L["The toolbar"]),
            UL({
              L["Buy at, Sell at"],
              L["the two auction houses. Swap turns the route around."],
            }, {
              L["min profit g, min margin %"],
              L["leave out routes that pay less."],
            }, {
              L["Data up to"],
              L["leaves out routes whose prices are older."],
            }, {
              L["Columns"],
              L["picks which columns show."],
            }),
            H(L["Acting on a route"]),
            UL({
              L["Search"],
              L["at the buy auction house: searches the item there, with Buy beside it."],
            }, {
              L["Add to a shopping list"],
              L["for your next visit there."],
            }, {
              L["Open item"],
              L["its page, with its chart."],
            }),
          },
        },
        {
          key = "shopping",
          title = L["Shopping lists"],
          body = {
            L["A shopping list is for buying toward something (the reagents for a robe you're about to craft) while a watchlist is for items you keep an eye on for good. Both are under Market, Lists, with the lists your guild shares."],
            H(L["Making a list"]),
            UL({
              L["+ New shopping list"],
              L["in the Lists sidebar."],
            }, {
              L["Add to a shopping list"],
              L["on an item's page, in its right-click menu, and on most cards that name an item."],
            }, {
              L["Add a recipe's reagents"],
              L["with your profession window open on the recipe: it asks how many you'll craft."],
            }, {
              L["From the craft queue"],
              L["Missing to a list keeps the Craft queue list at what the queue still needs."],
            }),
            H(L["What's left to buy"]),
            L["Pick a list in the sidebar. It counts down by itself as you buy or gather; the sidebar shows how many items are still short, and done once everything is covered."],
            UL({
              L["Need"],
              L["how many the list asks for."],
            }, {
              L["Have"],
              L["what your characters on this market hold: bags, bank, mailbox and guild banks."],
            }, {
              L["To buy"],
              L["what's still missing."],
            }, {
              L["Top price"],
              L["the most you'd pay for one. A star marks a price at or under it."],
            }, {
              L["Cost"],
              L["what the rest costs at market price; at the auction house, at the listings found."],
            }),
            L["Right-click an item to change the quantity, set a top price or remove it. Right-click a list in the sidebar to add a recipe's reagents, rename it, share it with your guild or delete it."],
            H(L["Buying at the auction house"]),
            L["At the auction house a list searches itself as it opens; Search all searches again."],
            UL({
              L["The bar above the list"],
              L["buys down the list, one item after another: Buy asks the game for the price, Confirm buys it."],
            }, {
              L["Skip"],
              L["passes over the item it shows."],
            }, {
              L["Only at or under my top price"],
              L["while ticked, anything dearer than your top price is skipped."],
            }, {
              L["From a vendor"],
              L["what a vendor sells (vials, thread) is left off and counted in the heading: AME's panel beside the merchant buys it."],
            }),
            H(L["The guild's lists"]),
            L["From the guild, in the sidebar, has the lists your guildmates share: right-click one to copy it into your own. See Guild for sharing yours."],
          },
        },
        {
          key = "tabItem",
          title = L["Item"],
          body = {
            L["The Item tab is everything about one item, and everything you can do with it."],
            H(L["Opening an item"]),
            UL(
              L["Click its row, or its name, anywhere in AME."],
              L["Type its name in the search box at the top right: Enter opens the best match. A pasted link works too."],
              L["Shift-click it in your bags or in chat, with no chat box open."]
            ),
            H(L["The buttons under its name"]),
            UL({
              L["Search the AH"],
              L["at the auction house: searches it again."],
            }, {
              L["Sell"],
              L["at the auction house, when it's in your bags: opens it on Sell."],
            }, {
              L["Add to a shopping list"],
              L["one of it, on the list you pick."],
            }, {
              L["Watch"],
              L["puts it on a watchlist, or takes it off."],
            }, {
              L["Set an alert"],
              L["for a price or a signal (see Watchlists and alerts)."],
            }, {
              L["Who can make it"],
              L["opens Guild, Crafters on it."],
            }, {
              L["Hide from lists"],
              L["for items you never trade."],
            }),
            H(L["The verdict"]),
            EX("verdict"),
            L["On the right, the call and why, in plain words: the price against its average, what supply is doing, how fast it sells and how much data it rests on. Above it are today's numbers, and what to post at: Quick, Normal and Patient, with what you net."],
            H(L["The chart"]),
            EX("legend"),
            UL({
              L["2D, 7D, 30D ..."],
              L["the range. 2D and 7D draw every scan; longer ranges a point a day."],
            }, {
              L["The legend"],
              L["click a line to hide it or show it again."],
            }, {
              L["Scroll, drag, double-click"],
              L["zoom, pan and reset."],
            }, {
              L["Hover"],
              L["reads every line at that point in time."],
            }),
            L["Your own buys and sales show as dots. A dashed line marks what a vendor pays when that's near the prices: where selling to a vendor can beat the auction house."],
            H(L["The averages"]),
            UL({
              L["MA 20"],
              L["the moving average of the last 20 time slots, so its span follows the zoom: about 20 hours on 2D, 60 hours on 7D, 20 days on 30D."],
            }, {
              L["7-day average"],
              L["a fixed reference line."],
            }),
            L["The verdict compares the price with the average period set in Settings (7 days unless you change it), and signals with the 30-day average."],
            H(L["Reading candles"]),
            L["Each candle sums up one time slot in four prices:"],
            EX("candleAnatomy"),
            UL({
              L["Green, red"],
              L["the price closed higher than it opened, or lower."],
            }, {
              L["The body"],
              L["the move. AME's candles open where the previous one closed, so they join up without gaps."],
            }, {
              L["The lower wick"],
              L["the cheapest listing anyone posted. It's often long: a cheap copy or two shows up long before the market price follows."],
            }, {
              L["A time slot"],
              L["an hour on 2D, 3 hours on 7D, a day or more on longer ranges, and smaller as you zoom in."],
            }),
            L["A few shapes worth knowing:"],
            EX("candlePatterns"),
            L["Read candles together with the supply bars underneath: a price move on rising supply means sellers are piling in; on falling supply, it's buyers clearing the shelf. The verdict does that reading for you."],
            H(L["Under the chart"]),
            UL({
              L["Your position"],
              L["how many you hold and where, and for what you bought on the auction house your average cost and unrealized profit."],
            }, {
              L["Other auction houses"],
              L["its price at each, and how much more or less a listing there nets after the cut."],
            }, {
              L["Crafting"],
              L["who of yours makes it with the profit per craft, and the recipes it's used in with theirs: the ones your characters know first, then the most profitable. Show opens Crafting searched for the item."],
            }),
            H(L["On a narrow window"]),
            L["The chart keeps its place and the rest folds: Details opens the price, the posting prices and the verdict. The buttons and the cards under the chart need a wider window."],
          },
        },
        {
          key = "ah",
          title = L["At the auction house"],
          body = {
            L["With the auction house open, AME's window is the auction house. The tabs stay the same, and a row of Buy, Sell and Auctions hangs under the window."],
            H(L["Buying"]),
            L["On Market, the search box searches the auction house itself. Click a row for its listings, cheapest first, on the right."],
            UL({
              L["Buy"],
              L["asks the game for the price of the quantity in the box."],
            }, {
              L["Confirm"],
              L["buys it. The game wants a click for each purchase."],
            }, {
              L["Confirm anyway"],
              L["the game's price came back higher than the listings shown, by more than Settings, Selling allows (5% unless you change it)."],
            }, {
              L["Cancel"],
              L["backs out. So does picking another item."],
            }),
            L["Gear is bought one listing at a time. A shopping list buys from a bar of its own: see Shopping lists."],
            H(L["Selling"]),
            L["Sell lists what's in your bags, the most worth first, with a tip for each."],
            UL({
              L["Sell"],
              L["pick Quick, Normal or Patient by how fast you want it sold, or Market, then Post. Post moves on to the next item, so a bag takes a click an item."],
            }, {
              L["Craft"],
              L["a recipe of yours makes something worth more: Queue puts the crafts on your craft queue."],
            }, {
              L["DE"],
              L["its materials are worth more: Disenchant, a click an item, or Find one in your guild."],
            }, {
              L["Vendor"],
              L["a vendor pays more. AME's panel beside any merchant sells these in one go."],
            }),
            L["On the post card:"],
            UL({
              L["Quantity, Price each, Duration"],
              L["yours to change. Typing a price overrides the pick."],
            }, {
              L["On sale now"],
              L["click a listing to price just under it."],
            }, {
              L["Deposit, You net"],
              L["what posting costs up front, and what you get after the cut."],
            }, {
              L["Skip"],
              L["leaves the item for later."],
            }, {
              L["Sell it as it is"],
              L["on a tipped item: posts it anyway."],
            }),
            H(L["Your auctions"]),
            L["Auctions shows each of your auctions against what's on sale now."],
            UL({
              L["Standing"],
              L["lowest, the only one, undercut and by how much, or not checked yet."],
            }, {
              L["Check prices"],
              L["searches every item you have listed. Until then, standing is from the last full scan."],
            }, {
              L["Undercut only"],
              L["keeps the ones to act on."],
            }, {
              L["If you repost"],
              L["what posting it again at Normal would net, with the new deposit."],
            }, {
              L["Cancel"],
              L["takes one auction back: it returns by mail, and its deposit is lost."],
            }),
            L["A sold auction stays at the top until its gold arrives. Another character's auctions are faded: cancel them there."],
            H(L["The game's own window"]),
            L["Use the game's AH, at the right end of Buy, Sell and Auctions, swaps to the game's auction house window, with Auctionator in it when you have that installed. Its Open in AME button swaps back, and AME opens the auction house the way you last left it."],
            UL({
              L["At the auction house"],
              L["under Settings, General: which of the two opens."],
            }, {
              L["With the game's window: open AME beside it"],
              L["keeps AME open next to the game's window."],
            }, {
              L["Search the auction house for the item on screen"],
              L["untick it and Sell and the Item tab wait for you to search."],
            }),
          },
        },
        {
          key = "crafting",
          title = L["Crafting"],
          label = L["Crafting"],
          body = {
            L["The Crafting tab lists every recipe your characters know, with what each earns at today's prices and what stands in the way of making it. It needs prices: scan the auction house once."],
            H(L["Finding a recipe"]),
            UL({
              L["The sidebar"],
              L["All professions is one list across your characters, sorted by profit. Pick a profession, under its character, for its recipes in the game's own sections."],
            }, {
              L["Search"],
              L["finds a recipe by its name, what it makes or a reagent."],
            }, {
              L["All"],
              L["every recipe one of your characters knows."],
            }, {
              L["Ready now"],
              L["what you can make at least one of right now: nothing missing, not on a cooldown."],
            }, {
              L["Missing something"],
              L["what you could make if one thing were not missing: a reagent, or a tool."],
            }, {
              L["Queued"],
              L["the craft queue (see The craft queue)."],
            }, {
              L["To learn"],
              L["recipes for sale that one of your characters could learn (see Recipes to learn)."],
            }),
            L["With a profession picked, Collapse all and Expand all fold its sections, and Filter keeps the recipes with a skill-up or the game's favourites. Sections, filters and search stay as you left them."],
            H(L["The list"]),
            UL({
              L["Skill"],
              L["the skill-up arrows: two for orange, one for yellow or green, none for grey."],
            }, {
              L["Crafter"],
              L["on All professions: the character who can make it now, or the first who knows it."],
            }, {
              L["Profit"],
              L["per craft, after the auction house's cut. A dash means the item or a reagent has no price yet."],
            }, {
              L["Ready"],
              L["how many you could make now, or what stands in the way."],
            }, {
              L["Queued"],
              L["how many crafts are on the queue."],
            }, {
              L["Queue"],
              L["on All professions, on a row that earns: puts one craft on the queue."],
            }),
            L["Click a column to sort by it. A faded row is one you could make now, at a loss."],
            H(L["What Ready says"]),
            UL({
              L["ready ×3"],
              L["you can make three now from what your characters hold. With loses money, each one costs more than it sells for."],
            }, {
              L["missing 4 of an item"],
              L["one reagent is short by that many."],
            }, {
              L["missing reagents"],
              L["more than one is short."],
            }, {
              L["missing a tool"],
              L["none of your characters has the tool it requires."],
            }, {
              L["not nearby"],
              L["it needs a place (an anvil, a forge) you aren't at."],
            }, {
              L["on cooldown"],
              L["nobody of yours who knows it can make it yet; it says how long is left."],
            }),
            H(L["A recipe"]),
            L["Click a recipe for what it needs and what it earns, on the right."],
            UL({
              L["Tools"],
              L["when it requires a tool or a place: whether you have it or are near it, and for a tool where to get one (who makes it, who sells it, the auction house) with its price."],
            }, {
              L["Reagents"],
              L["Need, Have and what the rest costs To buy, for as many as the Make box says."],
            }, {
              L["Selling it"],
              L["the reagents per craft, what it sells for after the cut, the profit per craft, and how many sell a day."],
            }, {
              L["Raw or refined"],
              L["on Ready now, when you hold enough of a reagent: what selling that reagent raw nets against crafting with it and selling the result."],
            }),
            H(L["Making it"]),
            UL({
              L["Make"],
              L["how many."],
            }, {
              L["Create"],
              L["makes them now. With the profession's window closed, the first click opens it and the second crafts: the game opens a profession for an addon only on a click."],
            }, {
              L["Create all"],
              L["makes as many as the reagents allow, while that profession is open."],
            }, {
              L["Queue"],
              L["lines them up on the craft queue for later, on any character."],
            }, {
              L["Sell it raw"],
              L["at the auction house, on Ready now: takes the reagent to Sell instead."],
            }),
            H(L["How profit is worked out"]),
            L["Profit is what a craft sells for, less what its reagents cost."],
            UL({
              L["Sells for"],
              L["what listing it nets after the auction house's cut and the deposit, or a vendor's price when that's more."],
            }, {
              L["A reagent"],
              L["the cheapest of: the market price, a vendor, or crafting it with a recipe you know."],
            }, {
              L["A reagent you hold"],
              L["what selling it would net: using your own stock still costs what you give up."],
            }),
            H(L["Cooldowns"]),
            L["A recipe on a cooldown (a transmute, Mooncloth) that none of your characters who know it can make yet says on cooldown under Ready, and Ready now leaves it out. Its card says when it's ready, and Create waits until the character you're on can make it again."],
            H(L["Legacy perks"]),
            L["Perks in the Professions Legacy Tree count for the character that has them. Log in on a character once for AME to see its perks."],
            UL({
              L["Master Chef"],
              L["its extra results raise what a cooking recipe makes, so its profit and what Leveling gets back: a craft makes 1.3 on average at 3/5."],
            }, {
              L["Bartering"],
              L["lowers what vendor reagents cost the character you're on."],
            }, {
              L["Working Overtime"],
              L["adds its chance to every yellow and green skill-up in Leveling."],
            }, {
              L["Performance Bonus"],
              L["its chance of double Merchant's Favor counts on Crates and writs."],
            }),
          },
        },
        {
          key = "craftQueue",
          title = L["The craft queue"],
          label = L["Craft queue"],
          body = {
            L["The queue is what you mean to craft, worked out into steps. Queue on a recipe, on Home or on a leveling path adds to it; Crafting, Queued shows it. It's kept per account: each character sees its own steps when you log in there."],
            H(L["The steps"]),
            L["Parts come first: queue gauntlets and the bars they need are made ahead of them, when one of your characters can make them."],
            UL({
              L["Who"],
              L["the character who crafts the step. A part says which step it is for."],
            }, {
              L["Profit"],
              L["for the crafts queued. On a part: what making it saves over buying it, or the other way round."],
            }, {
              L["Buy"],
              L["on a part: buys it instead of making it. Click its material on the right to make it again."],
            }, {
              L["✕"],
              L["takes a queued craft off the queue."],
            }),
            H(L["Where materials come from"]),
            L["Each material is looked for in this order, and Source says where each count comes from:"],
            UL(
              L["this character's bags, then its bank and mail."],
              L["your other characters."],
              L["a guild bank."],
              L["a vendor, when one sells it."],
              L["a step of the queue that makes it."],
              L["the auction house, for the rest."]
            ),
            H(L["To do"]),
            L["To do puts it in order:"],
            UL(
              L["what to buy, on the auction house or from a vendor."],
              L["what to take from the bank, the mailbox or a guild bank, and what another character should mail over."],
              L["what to craft, and on which character."]
            ),
            H(L["The buttons"]),
            UL({
              L["Craft next"],
              L["crafts the next step this character can make right now, skipping steps it can't. When the step is in another of its professions, the click opens that one: click again to craft."],
            }, {
              L["Buy missing"],
              L["at the auction house: puts what's still to buy on the Craft queue shopping list and opens it, ready to buy."],
            }, {
              L["Missing to a list"],
              L["away from it: the same list, for your next visit. It follows the queue from then on."],
            }, {
              L["Clear"],
              L["empties the queue."],
            }),
            L["Under the other Crafting lists, the Queued strip shows what's queued and what's left to buy: click it for the queue."],
          },
        },
        {
          key = "toLearn",
          title = L["Recipes to learn"],
          label = L["To learn"],
          body = {
            L["Crafting, To learn lists recipes that one of your characters could learn and none knows yet: recipe items seen on the auction house in the last two days, and ones a vendor sells. The ones a character has the skill for come first, then the quickest to pay back."],
            UL({
              L["For"],
              L["the character who could learn it. A faded row needs more skill than any of yours has."],
            }, {
              L["Profit"],
              L["per craft, after the cut."],
            }, {
              L["Where from"],
              L["its price on the auction house and how soon it pays back, or the vendor who sells it and where."],
            }, {
              L["Buy"],
              L["searches the auction house for it; away from the auction house it opens the item."],
            }, {
              L["List"],
              L["for a vendor's recipe: puts it on a shopping list."],
            }),
            H(L["Is it worth it"]),
            L["Click a recipe for the sum:"],
            UL({
              L["The recipe"],
              L["what it costs now, and what it usually costs."],
            }, {
              L["Pays back, at best"],
              L["the recipe's price against what the market takes a day at the profit per craft. At best: if you sold all of it; with other sellers it takes longer."],
            }, {
              L["Guild crafters"],
              L["how many in your guild already make it. Nobody means learning it fills a gap."],
            }),
          },
        },
        {
          key = "yourProfessions",
          title = L["Your professions and leveling"],
          label = L["Professions, Leveling"],
          body = {
            H(L["Recording your professions"]),
            L["AME learns a character's recipes from its profession windows, so each profession has to be opened once on each character."],
            UL({
              L["Record"],
              L["on Professions (a button on the Crafting toolbar), while the character you're on has professions AME hasn't read. Each click opens the next one for a moment, out of sight, and closes it again."],
            }, {
              L["Opening a profession yourself"],
              L["records it too."],
            }, {
              L["Other characters"],
              L["log in there and do the same."],
            }),
            H(L["Your professions"]),
            L["Every character on this market with its professions: skill, recipes known and cooldowns. A faded row isn't recorded yet."],
            UL({
              L["Click a row"],
              L["for its card and its Best earners: the recipes that earn the most, with their Market/day."],
            }, {
              L["Its top earners"],
              L["opens that profession's recipes on Crafting."],
            }, {
              L["Leveling"],
              L["plans leveling it."],
            }, {
              L["Your crafts"],
              L["opens what you make for others, on the Guild tab."],
            }),
            H(L["Leveling"]),
            L["The cheapest way to raise a profession from where a character is to the skill you pick, recalculated from today's prices. Pick the character and profession, the skill to reach, and a goal:"],
            UL({
              L["Cheapest"],
              L["counts only what you spend."],
            }, {
              L["Best recovery"],
              L["subtracts what the results sell for: only as many as the market takes in about three days. The rest go to a vendor, are disenchanted (when one of your characters has Enchanting) or are kept for a later step."],
            }, {
              L["Fewest crafts"],
              L["saves time."],
            }, {
              L["My materials"],
              L["uses what the character holds first."],
            }),
            L["For every skill point AME picks the recipe with the lowest expected cost: how many crafts a point takes (one while a recipe is orange, more as it turns yellow and green) times what a craft costs, less what its result gets back. Recipes on a cooldown are never used."],
            H(L["The steps"]),
            UL({
              L["Cost, Results get back, Net, Crafts"],
              L["the cards above the steps: the whole path."],
            }, {
              L["Results"],
              L["what happens to what a step makes: sell, vendor, disenchant or keep."],
            }, {
              L["learn"],
              L["a step whose recipe isn't known yet: its price on the auction house, or a trainer. The game data has no training level for most trainer recipes, so those say the level is estimated."],
            }, {
              L["Train"],
              L["where the path reaches the skill cap: visit your trainer for the next rank."],
            }, {
              L["Click a step"],
              L["for its reagents and a bar of the recipe's skill colours: the step shaded white, and a white line where your skill is now."],
            }, {
              L["Queue the steps"],
              L["puts the whole path's crafts on the craft queue."],
            }, {
              L["Mats, recipes to a list"],
              L["puts what the path buys on a shopping list: the reagents, less what earlier steps make, and the recipes."],
            }),
            H(L["At the auction house"]),
            L["A bar over the steps buys what the path needs, the recipes and the reagents, less what your characters hold. What a vendor sells is left off: the vendor panel buys it at a merchant."],
            UL({
              L["Search all"],
              L["looks each one up."],
            }, {
              L["Confirm"],
              L["buys the next one and moves on; Skip leaves it."],
            }),
          },
        },
        {
          key = "crates",
          title = L["Crates and writs"],
          body = {
            L["Waylaid Crates and Craftsman's Writs have a page of their own: Crates and writs on the Crafting toolbar, with a Crates | Writs switch. It lists the ones your characters hold and the ones seen for sale, cheapest first."],
            H(L["Crates"]),
            L["A crate takes any one of its bundles and pays Merchant's Favor. Click a crate for every bundle side by side."],
            UL({
              L["To fill"],
              L["the cheapest bundle at today's prices. What you already hold of it counts at what selling it would net, the rest at the cheapest way to get it."],
            }, {
              L["A favor"],
              L["that bundle, plus the crate's own price when you don't hold one, for each favor the crate pays."],
            }, {
              L["Performance Bonus"],
              L["with this Legacy perk the page also shows the cost at the favor a crate pays on average, counting its chance of paying double."],
            }),
            H(L["Writs"]),
            L["A writ starts a quest that asks for the writ and the item it names, and pays reputation with your side's trade faction."],
            UL({
              L["It asks for"],
              L["one of the item, or what one craft makes when that is more: 200 Crafted Solid Shot."],
            }, {
              L["It pays"],
              L["75 reputation for a Journeyman writ, 125 for Expert, 200 for Artisan."],
            }, {
              L["From"],
              L["the cheapest way to get the item: the auction house, a vendor, or made by one of your characters who knows the recipe."],
            }, {
              L["A rep"],
              L["the item, plus the writ's own price when you don't hold one, for each point of reputation."],
            }),
            H(L["The buttons on a row"]),
            UL({
              L["Buy"],
              L["searches the auction house for a crate or writ you don't hold."],
            }, {
              L["Queue"],
              L["puts the craft that makes a writ's item on the craft queue."],
            }, {
              L["List, Add to a shopping list"],
              L["put what is still missing on a shopping list."],
            }),
            L["A faded row has no price to work from: no bundle is for sale, or the writ's item isn't and none of your characters can make it."],
            H(L["Where the numbers come from"]),
            L["The game doesn't say what a crate pays or which bundles it takes except as text, so AME carries its own list of crates, bundles and writs. The favor per crate is what players have reported (5 to 20 for gathered goods, 10 to 40 for crafted ones, by tier), and every writ is counted as asking for what one craft of its item makes."],
          },
        },
        {
          key = "professions",
          title = L["Profession window"],
          body = {
            L["Open a profession and AME's Crafting tab opens on it, in place of the game's window: the same recipes in the same sections, with Create, what each earns, and your queue. Someone else's recipes (a profession link in chat, a guildmate's, a crafting NPC's) always open in the game's own window."],
            H(L["Keeping the game's window"]),
            UL({
              L["Use the game's window"],
              L["on the Crafting toolbar: swaps to the game's profession window, with AME's frame beside it."],
            }, {
              L["Open in AME"],
              L["on that frame: swaps back."],
            }, {
              L["Opening a profession"],
              L["under Settings, General: which of the two opens. AME remembers the one you used last."],
            }),
            H(L["AME's frame beside the game's window"]),
            L["For the recipe picked in the game's window:"],
            UL({
              L["Cost to craft, Sells for, Profit"],
              L["after the auction house's cut, reagents at market, with how many sell a day and the market signal."],
            }, {
              L["Make, Queue"],
              L["how many, and onto the craft queue. The line under it is the batch's profit and what's still to buy."],
            }, {
              L["Reagents to a list"],
              L["puts its reagents on a shopping list."],
            }, {
              L["Search the AH"],
              L["at the auction house: looks up the item and its reagents."],
            }),
            L["Under it is the craft queue, with Craft next, as on Crafting, Queued. Each recipe in the game's own list also gets its profit at the right edge: hover it for the breakdown, and no price means the item or a reagent has none yet."],
            H(L["Your professions in the game"]),
            L["Your professions in the game, last in the Crafting sidebar, opens the game's own list of your professions."],
          },
        },
        {
          key = "guild",
          title = L["Guild"],
          body = {
            L["The Guild tab is what you and the players you share with do for each other: who can make what, craft requests, shared lists and shared prices. Only players who run AME show up here."],
            UL(
              { L["Crafters"], L["who can make an item or an enchant."] },
              { L["Guildmates"], L["whose recipes you have, and asking the others for theirs."] },
              { L["Requests"], L["crafts asked of you, and the ones you asked for (see Craft requests)."] },
              { L["Your crafts"], L["what you make for others (see Craft requests)."] },
              { L["Guild lists"], L["watchlists and shopping lists your guild shares."] },
              { L["Sharing prices"], L["who you swap scans with (see Sharing prices)."] }
            ),
            H(L["Crafters"]),
            L["Crafters opens on every profession your guild has shared, with how many have it."],
            UL({
              L["Pick a profession"],
              L["in the table or the sidebar, for the recipes its crafters know."],
            }, {
              L["Search"],
              L["an item or an enchant to see what makes it: one row per recipe, with how many can make it."],
            }, {
              L["Click a recipe"],
              L["for everyone who can make it: your own characters first, then who is online. Under them, the recipe item that teaches it and its price on the auction house."],
            }, {
              L["Ask"],
              L["on a crafter's row opens a craft request to them."],
            }, {
              L["Cooldown"],
              L["on a recipe with a cooldown (a transmute): ready, or how long that crafter still waits. It's what their AME last shared, and empty for a crafter whose AME doesn't share cooldowns."],
            }),
            L["Who can make it on an item's page opens Crafters on that item. A crafter not heard from in 30 days drops off."],
            H(L["Guildmates"]),
            L["Guildmates lists every character whose recipes you have (yours, your guild's, trusted players') with their professions and when they were heard, and the players running AME whose recipes haven't arrived."],
            L["Ask, on an online player's row, asks for theirs:"],
            UL(
              L["their AME shows them who asks, and sends their recipes when they click Send. That works even with their recipe sharing off, to you alone."],
              L["a profession of theirs AME hasn't read yet is read on that click first."],
              L["one ask a player every 10 minutes; in combat their AME waits until after."]
            ),
            H(L["Guild lists"]),
            L["Guild lists shows the watchlists and shopping lists your guild shares, and your own shared ones."],
            UL({
              L["Share one of mine"],
              L["picks one of your lists to share. Stop sharing on its row takes it back."],
            }, {
              L["Copy"],
              L["makes the list yours, to count your own bags against it. A copy stops following the owner's changes; the shared list keeps following them."],
            }, {
              L["Search the AH"],
              L["at the auction house: searches the list as it is."],
            }),
            L["Lists travel with guild sharing: they need Share full scans with my guild on, and reach your guild only."],
          },
        },
        {
          key = "requests",
          title = L["Craft requests"],
          body = {
            L["A craft request asks a crafter to make something for you, with the reagents you bring, what you pay for the rest and a tip agreed up front. AME keeps track of where each one stands; the trade itself is yours to do."],
            H(L["Asking"]),
            L["On Guild, Crafters, find the recipe and click Ask on a crafter's row. The request opens filled in:"],
            UL({
              L["Make"],
              L["how many."],
            }, {
              L["Tick what you bring"],
              L["each reagent you hold is ticked, with how many. Untick one and the crafter supplies it. A soulbound reagent is always the crafter's."],
            }, {
              L["For the mats"],
              L["what you pay for the reagents the crafter supplies: the market price, until one of you changes it."],
            }, {
              L["Tip"],
              L["suggested at a tenth of what the craft adds: what the result sells for, less all its reagents at market. Click the suggestion to go back to it."],
            }, {
              L["Message"],
              L["written from the figures until you edit it."],
            }, {
              L["What I lack, to a list"],
              L["puts the reagents you said you'd bring but don't hold on a shopping list."],
            }),
            L["Send request sends it to the crafter's AME, and as a whisper too, so a crafter without AME still sees it."],
            H(L["Answering"]),
            L["A request to one of your characters shows on Home, in the notifications and under Guild, Requests, Asked of you. Answer opens it:"],
            UL({
              L["Accept as asked"],
              L["agrees, and puts the craft on your craft queue."],
            }, {
              L["Send your answer"],
              L["after you change the price for your mats or the tip: it goes back for them to approve. Nothing is queued until you both agree."],
            }, {
              L["Decline"],
              L["ends it."],
            }, {
              L["Whisper"],
              L["opens a chat to them with the item linked."],
            }),
            L["When an answer comes back to you, Review shows what changed: Accept it, Change it to answer back, or Withdraw."],
            H(L["Where a request stands"]),
            UL({
              L["new"],
              L["sent, waiting for the crafter."],
            }, {
              L["answered"],
              L["one side changed the terms; the other approves, changes them back or ends it."],
            }, {
              L["accepted"],
              L["agreed, and on the crafter's queue. Made it tells the asker it's ready."],
            }, {
              L["crafted"],
              L["ready: trade it over, with the tip. Handed over closes the request."],
            }, {
              L["handed over"],
              L["done."],
            }, {
              L["declined, withdrawn"],
              L["ended by the crafter, or by the asker."],
            }),
            L["Ended requests clear after a week; Remove forgets one at once. What it's worth, beside a request, shows what the result sells for, the mats at market, what the craft adds and the tip."],
            H(L["Your crafts"]),
            L["Guild, Your crafts is what your characters make for others."],
            UL({
              L["Taking orders"],
              L["tick the professions you take orders for: the table and the advert keep to them."],
            }, {
              L["Asked"],
              L["how many requests you've had for a craft."],
            }, {
              L["Tell people"],
              L["an advert for chat, with links to what's most asked for. To guild chat and To trade chat put it in your chat box; you press Enter."],
            }, {
              L["This month"],
              L["requests to you, how many were done, and the tips."],
            }),
          },
        },
        {
          key = "tabSync",
          title = L["Sharing prices"],
          label = L["Sharing"],
          body = {
            L["Players running AME share their full scans, so everyone's prices stay fresh. Sharing prices is on the Guild tab."],
            UL({
              L["Your guild"],
              L["shares automatically: Share full scans with my guild."],
            }, {
              L["Trusted players"],
              L["friends outside your guild, or your own characters on another account."],
            }, {
              L["Every 10 minutes"],
              L["AME announces what it has, and what's missing is sent."],
            }, {
              L["In dungeons, raids, battlegrounds and arenas"],
              L["sharing pauses: nothing is sent or asked for until you're out."],
            }),
            L["The cards at the top show how fresh each auction house's data is and who scanned it."],
            H(L["Trusted players"]),
            UL({
              L["Ask to share"],
              L["type a character's name: they get a request to approve."],
            }, {
              L["Approve"],
              L["on a player who asks to share with you."],
            }, {
              L["Decline"],
              L["says no to a request; they can ask again."],
            }, {
              L["Block"],
              L["ignores their scans from then on."],
            }, {
              L["Remove"],
              L["stops sharing with them."],
            }),
            L["A trusted player has to be online for scans to pass between you."],
            H(L["Sync activity"]),
            L["Sync activity shows when the next announce is due, and what's being sent and received right now with how far along it is."],
            UL({
              L["Sync now"],
              L["does it right away: it sends what you have and asks the others to send theirs, so scans you're missing start arriving within a minute or two. Once a minute at most."],
            }, {
              L["waiting"],
              L["the sender is sending other data first. A full day of prices can take half an hour."],
            }, {
              L["stalled"],
              L["nothing from the sender lately: offline, or they reloaded. AME asks again by itself."],
            }),
            H(L["Missing here"]),
            L["What the players you share with have that you don't, per player and auction house:"],
            UL({
              L["Their scan"],
              L["when their newer full scan was taken."],
            }, {
              L["Hours, Days"],
              L["how much of the past you lack."],
            }, {
              L["Size, Takes"],
              L["how big it is and how long it takes to arrive. Sizes are learned from what was sent before, so they're estimates until a transfer starts."],
            }, {
              L["State"],
              L["whether it's on its way."],
            }),
            L["Players send at the same time, so catching up takes as long as the slowest of them."],
            H(L["Sync protocol"]),
            UL({
              L["v2 (the default)"],
              L["every scan goes to the whole guild at once, and hours you missed in the last week are filled in from whoever has them. It's paced at about one message a second, so a full scan takes several minutes to arrive, in the background."],
            }, {
              L["v1"],
              L["lighter: each scan is asked for on its own, over the last 48 hours. Pick it if sync seems to slow your game; you still get scans. Trusted players outside the guild always use it."],
            }),
            H(L["What else is shared"]),
            UL({
              L["Recipes"],
              L["what your characters can craft, with their cooldowns: Share what my characters can craft."],
            }, {
              L["Sell-through"],
              L["per item, how many units sold, expired or were cancelled, and what that taught the posting prices. No prices, gold or buyers."],
            }, {
              L["Lists"],
              L["the watchlists and shopping lists you chose to share, with your guild."],
            }, {
              L["Your version"],
              L["when someone has a newer AME than yours, AME says so once and the window's footer shows it until you update."],
            }),
            H(L["Keeping data honest"]),
            UL({
              L["Rejected scans"],
              L["a scan that disagrees wildly with your own prices is turned down."],
            }, {
              L["Block"],
              L["on a player's row: everything from them is ignored. The Blocked card unblocks."],
            }, {
              L["Guild officers"],
              L["block a player for the whole guild with a line in the guild info: AME block: Name, Name (any line, several allowed)."],
            }),
          },
        },
        {
          key = "tabPortfolio",
          title = L["Portfolio"],
          body = {
            L["Portfolio is what all your characters hold and what your trading earned, valued at your faction's auction house."],
            H(L["The cards"]),
            UL({
              L["Holdings value"],
              L["everything you hold, at what selling it nets."],
            }, {
              L["Listed on the AH now"],
              L["your auctions, and how many are undercut."],
            }, {
              L["Unrealized profit"],
              L["what you bought on the auction house and still hold: its worth now, less what you paid."],
            }, {
              L["Realized profit"],
              L["from your sales, less what those units cost you."],
            }, {
              L["Sold / bought"],
              L["gold in from sales and out on purchases."],
            }),
            H(L["The views"]),
            UL({
              L["Positions"],
              L["what you hold and where, with cost and unrealized profit for what you bought, the signal and how long it would take to sell."],
            }, {
              L["Ledger"],
              L["your auction sales and purchases, from auction mail."],
            }, {
              L["Auctions"],
              L["what's listed right now on every character (see At the auction house)."],
            }, {
              L["Customers, Suppliers"],
              L["who you trade with most. Only when your auction mail names the other player: on some clients the auction house keeps them anonymous."],
            }, {
              L["Sell"],
              L["at the auction house: posting what's in your bags."],
            }),
            H(L["Whose, and since when"]),
            UL({
              L["All characters, This character"],
              L["whose holdings and trades count. All characters is everyone on this market."],
            }, {
              L["Since reset, 7 days, 30 days, All"],
              L["the period for the ledger, the customers and suppliers and the two profit cards."],
            }),
            H(L["How sales get recorded"]),
            UL({
              L["When a buyer is found"],
              L["the sale shows in the ledger at once, as awaiting mail."],
            }, {
              L["About an hour later"],
              L["the game mails the gold. Until then Auctions shows it as sold, with what you get after the cut and when the mail comes."],
            }, {
              L["When the mail arrives"],
              L["the sale is settled with the exact amount: open your mailbox to catch it."],
            }, {
              L["A sale AME didn't hear about"],
              L["in a dungeon, or while you were offline: it's picked up from the auction house's list of your auctions the next time you're there."],
            }),
            H(L["Export"]),
            L["Export CSV copies the view you're looking at: as a spreadsheet, to paste into Excel or Google Sheets, or as CSV."],
            L["Hidden items are left out of Positions and its totals; the status row says how many."],
            H(L["Trading for a guild bank"]),
            L["A guild's banker can keep the guild's trades apart from their own. Tick Keep a guild bank's trades apart from mine under Settings, General."],
            UL({
              L["For"],
              L["a switch in the title bar. While it says your guild, what you buy and the auctions you post are the guild's; a sale follows its auction."],
            }, {
              L["The guild bank"],
              L["items you take out are the guild's, so selling them counts for it whatever the switch says. Gold and items you put in or take out are listed in its Ledger."],
            }, {
              L["The account picker"],
              L["on Portfolio: Everything, Me, or the guild. The guild's view counts its bank and what you carry for it."],
            }, {
              L["Guild's gold with you"],
              L["how much of its gold you hold. A minus means you laid out your own."],
            }, {
              L["Listing deposits"],
              L["a guild auction's deposit is paid from the guild's gold when you post, and comes back with the sale's mail. One that expires or is cancelled is the guild's loss."],
            }, {
              L["Report"],
              L["the guild's figures as text to copy."],
            }, {
              L["Move"],
              L["right-click a sale or purchase in the Ledger to put it on the other account."],
            }, {
              L["Assign"],
              L["right-click an item in Positions to mark what you already hold as the guild's: all of it, or a number you type. Selling it then counts for the guild."],
            }),
          },
        },
      },
    },
    {
      L["Topics"],
      {
        {
          key = "selling",
          title = L["Selling: posting prices"],
          body = {
            H(L["The prices AME offers"]),
            EX("sellBar"),
            L["Wherever you post (Sell, the Item tab, the bar under the game's own sell window) AME offers the same prices. Click one to use it; you still click Post."],
            H(L["How the price is worked out"]),
            Help.TERMS.posting[2],
            Help.TERMS.posting.more[1],
            Help.TERMS.posting.more[2],
            Help.TERMS.posting.more[3],
            Help.TERMS.posting.more[4],
            L["Market is the item's market price, as it is."],
            H(L["It learns from your sales"]),
            L["AME remembers each listing you post and how fast it sold, or that it expired, and adjusts its estimates for that item."],
            UL(
              L["Items you sell often get advice of their own; others borrow from similar items."],
              L["If items keep expiring at its prices, it gets more careful for that item."],
              L["It learns every item's pattern from your scans too: busy hours, weekdays, how hard sellers compete."],
              L["The confidence bars show how much it knows."]
            ),
            H(L["What counts everywhere"]),
            L["Under Settings, Selling:"],
            UL({
              L["Faction AH cut, Goblin AH cut"],
              L["what each auction house keeps of a sale."],
            }, {
              L["Listing length"],
              L["how long you usually list for: it sets the deposit and what Quick, Normal and Patient aim at."],
            }),
            L["They count wherever money is worked out: deposits, VENDOR calls, posting prices and arbitrage."],
          },
        },
        {
          key = "numbers",
          title = L["Reading the numbers"],
          body = {
            L["Signals and score compare an item with its own history, so they need a week or more of data to mean anything. None of this is advice: markets can stay weird for a while."],
            UL(
              L["Items that are cheap AND stable (low volatility) score highest."],
              L["Supply falling while the price is flat is often a good early sign."],
              L["A cheap item that never sells is a trap: check Sells/day."]
            ),
            H(L["Signals"]),
            EX("signals"),
            H(L["How much to trust a number"]),
            EX("confidence"),
            H(L["Market phases"]),
            Help.TERMS.phase[2],
            Help.TERMS.phase.more[1],
          },
        },
        {
          key = "watch",
          title = L["Watchlists and alerts"],
          body = {
            H(L["Watchlists"]),
            UL({
              L["The star"],
              L["on a Market row puts the item on a watchlist; Watch on its page does the same."],
            }, {
              L["+ New list"],
              L["in the Market sidebar makes another."],
            }, {
              L["In the sidebar"],
              L["pick a watchlist to see only its items."],
            }, {
              L["Sharing"],
              L["Guild, Guild lists shares one with your guild, and shows theirs."],
            }),
            H(L["Alerts"]),
            L["Set an alert, on an item's page, offers:"],
            UL({
              L["Below a price"],
              L["the lowest listing now, or 10% under its average."],
            }, {
              L["Above a price"],
              L["20% over its average."],
            }, {
              L["On a buy or sell signal"],
              L["when the signal turns to BUY or SELL."],
            }),
            L["Market, Auctions has Your alerts in its sidebar: every alert with when it last fired."],
            H(L["When an alert fires"]),
            UL({
              L["Checked"],
              L["after every scan, after prices arrive from the players you share with, and at login."],
            }, {
              L["Shown"],
              L["on screen, in chat, on Home and in the notifications, with a sound."],
            }, {
              L["Once"],
              L["when its price is reached, and again only after the price has moved back past it."],
            }),
            H(L["Notifications"]),
            L["The bell in the title bar keeps what happened, newest first, with a count of the ones you haven't seen:"],
            UL({
              L["ALERT"],
              L["a price alert that fired."],
            }, {
              L["REQUEST"],
              L["a craft request: asked of you, answered, agreed or ended."],
            }, {
              L["SHARING"],
              L["a player asking to share prices with you."],
            }, {
              L["UPDATE"],
              L["someone you share with runs a newer AME."],
            }),
            L["Click one to open what it's about; Clear all empties the list."],
            H(L["Toasts"]),
            L["A small note at the top right of your screen says what a click just did, or what just happened."],
            UL({
              L["ADDED"],
              L["what went on a shopping list, and what was left out: a crate you already hold isn't added."],
            }, {
              L["QUEUED"],
              L["what went on the craft queue."],
            }, {
              L["SOLD, EXPIRED"],
              L["an auction of yours sold, or ran out."],
            }, {
              L["Alerts and craft requests"],
              L["stay until you open or close them."],
            }),
            L["The link on a toast opens where it went; the x closes it. The others fade after a few seconds, and wait while the mouse is over them."],
            UL({
              L["Moving them"],
              L["the game's Edit Mode shows the box AME toasts: drag it, and pick whether the stack grows up or down."],
            }, {
              L["Turning them off"],
              L["Settings, General, Notifications has a tick for what you do and one for what happens."],
            }, {
              L["Hide the game's chat line when an auction sells or expires"],
              L["the toast and the bell say it instead."],
            }),
            H(L["Sounds and the minimap button"]),
            L["Under Settings, General, Notifications:"],
            UL({
              L["Sound"],
              L["which sound, and for what: a price alert, a craft request, an auction that sells."],
            }, {
              L["Mark the minimap button"],
              L["shows a count on the minimap button and the data broker while something waits. A click then opens the notifications."],
            }, {
              L["Tell me in my chat window when a full scan is read"],
              L["the chat lines about scans."],
            }),
            L['Using an info bar addon (Titan Panel, ChocolateBar, Bazooka and others that read LibDataBroker)? Add its "Notifications" entry: it shows how many you haven\'t seen, and the newest on hover.'],
          },
        },
        {
          key = "vendor",
          title = L["At a vendor"],
          body = {
            L["At a merchant, AME adds a panel beside the merchant window when there's something for it to do."],
            H(L["For your lists"]),
            L["When the vendor sells something your shopping lists still need (thread, vials, flux...):"],
            UL({
              L["Need, Buys, Cost"],
              L["how many you need, what that buys in the vendor's stacks, and the cost."],
            }, {
              L["Buy"],
              L["takes one row."],
            }, {
              L["Buy all"],
              L["everything, as far as your gold goes."],
            }),
            L["The rows count down as the items reach your bags."],
            H(L["Sell to this vendor"]),
            L["When your bags hold something a vendor is the best buyer for:"],
            UL({
              L["Vendor"],
              L["an item a vendor pays more for than the auction house would net."],
            }, {
              L["Junk"],
              L["grey items. Untick Junk too to keep them out."],
            }, {
              L["Sell"],
              L["sells them, twelve bag slots a click: what the vendor's buyback can give back if you sold one by mistake."],
            }, {
              L["Right-click a row"],
              L["keeps that item: AME won't offer it again."],
            }),
          },
        },
        {
          key = "session",
          title = L["Session tracker"],
          body = {
            L["/ame session opens a small frame that counts what a farming session brings in. Type it again to close it."],
            UL({
              L["Gathered and looted"],
              L["what reached your bags, at the better of what the auction house nets and a vendor pays, plus the gold you picked up."],
            }, {
              L["An hour"],
              L["the same, per hour."],
            }, {
              L["Bags now"],
              L["what your bags are worth, and how many slots are free."],
            }, {
              L["The best finds"],
              L["the three worth the most."],
            }, {
              L["New session"],
              L["starts over. A session also starts over after half an hour away."],
            }),
            L["What changes hands at a vendor, the bank, the mailbox, the auction house, a trade or a profession window isn't counted, and neither are soulbound items. The frame hides in combat."],
          },
        },
        {
          key = "tabSettings",
          title = L["Settings"],
          body = {
            L["The cog in the title bar opens Settings. They're saved per account."],
            UL({
              L["General"],
              L["the window (scale, colours, fonts, what opens at the auction house and with a profession), notifications and sounds, and other addons."],
            }, {
              L["Tooltips & charts"],
              L["item tooltips and the average they compare with, a modifier click that charts an item, and hidden items."],
            }, {
              L["Selling"],
              L["the auction house cuts, the listing length, and the warning when a purchase costs more than the listings showed."],
            }, {
              L["Data"],
              L["what AME's own full scan reads, importing from Auctionator, rebuilding market data, the self-test, and how outrageous prices are ignored."],
            }, {
              L["Sharing"],
              L["opens Guild, Sharing prices."],
            }),
            H(L["Full scans"]),
            UL({
              L["Detailed: every listing"],
              L["the most accurate, once per 15 minutes."],
            }, {
              L["Fast: cheapest per item"],
              L["any time; the market price comes from how far above the cheapest each item usually sells."],
            }),
            H(L["Ignore outrageous prices"]),
            L["A listing this many times off the item's usual price is left out of its market price and of the market's totals, so one fantasy listing can't move them."],
          },
        },
        {
          key = "otherAddons",
          title = L["Other addons"],
          body = {
            H(L["Auctionator and other scanners"]),
            UL(
              L["Any scan or search they run is recorded: AME listens to the game, not to the addon."],
              L["Auctionator's recent daily prices are imported once, for days AME has nothing of (see Where the data comes from)."],
              L["With a scanning addon loaded, AME leaves its Full scan button off the game's auction house window."]
            ),
            H(L["Baganator"]),
            L["With Baganator, AME adds three icon corners and a sort. Place the corners in Baganator's settings, under Icons."],
            UL({
              L["AME: signal"],
              L["the item's market signal: BUY, SELL, VENDOR or DE, and HOLD and WAIT if you ask for them."],
            }, {
              L["AME: tip"],
              L["what to do with it, as Sell's Tip says: Arb, DE or Vend, and Sell if you ask for it."],
            }, {
              L["AME: value"],
              L["what it's worth, in the coin's colour: the whole stack, or one item."],
            }, {
              L["AME: worth"],
              L["the sort: the most valuable stacks first, in your bags and in your bank."],
            }),
            L["The tip only marks a slot: what's junk is Baganator's own. Settings, General, Other addons says what the corners show, or turns it all off."],
            H(L["Launchers"]),
            L["AME's launcher works with the minimap button, info bar addons that read LibDataBroker, and the game's addon menu by the minimap: left-click opens the window, right-click the settings."],
            H(L["For addon authors"]),
            L["AzerothMercantileExchange.API.v1 gives other addons and WeakAuras AME's numbers for an item at your faction's auction house. An item is an ID or a link; prices are in copper. Core/API.lua describes each."],
            UL(
              { "GetMarketPrice, GetWorth, GetSignal", L["one number or word for an item."] },
              { "GetItemInfo", L["everything AME knows about it, as a table."] },
              { "GetPostingPrice", L["the Quick, Normal and Patient prices."] },
              { "RegisterForUpdates, UnregisterForUpdates", L["to hear when new prices are in."] },
              {
                "SetShoppingList, AddToShoppingList",
                L["fill a shopping list by name, such as a gear planner's missing items. It counts down like your own."],
              },
              { "OpenShoppingList", L["open AME at that list."] },
              { "IsReady, GetVersion", L["whether prices are loaded, and which API this is."] }
            ),
          },
        },
        {
          key = "commands",
          title = L["Commands"],
          body = {
            UL(
              { "/ame", L["open or close the window."] },
              { "/ame <item link>", L["chart an item."] },
              { "/ame item <item link>", L["its history in chat."] },
              { "/ame scan", L["a full scan of the open auction house: detailed or fast, as Settings, Data says."] },
              { "/ame who <item>", L["who in your guild, or of your characters, can make it."] },
              { "/ame session", L["the session tracker."] },
              { "/ame status", L["data and sharing status, in chat."] },
              { "/ame config", L["settings."] },
              { "/ame sync", L["sharing."] },
              { "/ame backfill", L["import Auctionator's history now."] },
              { "/ame selftest", L["check everything is working."] },
              { "/ame help", L["the commands, in chat."] }
            ),
            H(L["In combat and in instances"]),
            L["In combat, and in dungeons, raids, battlegrounds, arenas and scenarios, AME keeps its work small:"],
            UL({
              L["Prices you have"],
              L["the tooltip and the window show them as usual. After logging in there, AME reads them in small steps."],
            }, {
              L["New data"],
              L["storing scans, data from your guild and rebuilding market data wait until you're out. What you ask for in the window still runs."],
            }),
            H(L["Testing and troubleshooting"]),
            UL({
              "/amedev on",
              L["starts measuring what AME costs (and every fight, quietly), until /amedev off. Helping test AME, or is it slowing your game? Play a while with it on."],
            }, {
              "/amedev send",
              L["sends what was measured to AME's developer, in the background."],
            }, {
              "/amedev sync",
              L["not getting prices from your guild? It shows what decides it here: whether sharing is on, the market AME thinks you're on, who it has heard from, and why anything that came in was turned down. /amedev send sends that too."],
            }, {
              "/amedev help",
              L["lists the rest."],
            }),
          },
        },
      },
    },
  }
  local glossary = {}
  for _, key in ipairs(Help.GLOSSARY) do
    local term = Help.TERMS[key]
    if term then
      glossary[#glossary + 1] = { key = key, title = term[1], body = Help.TermBody(term) }
    end
  end
  groups[#groups + 1] = { L["Glossary"], glossary }
  return groups
end

-- Slash commands in article text become links: coloured like code, and a click puts the command in the chat box
-- (the player presses Enter; addons can't run slash commands for them). Commands aren't translated, so they're
-- found in any language's text: "/ame", or "/ame" and one of its words.
Help.CODE_COLOR = "8fd0ff"
local SUBCOMMANDS = {
  session = true,
  sharing = true,
  old = true,
  new = true,
  status = true,
  config = true,
  selftest = true,
  backfill = true,
  help = true,
  item = true,
  sync = true,
  scan = true,
  who = true,
}
function Help.CommandLink(cmd)
  return ("|Hamecmd:%s|h|cff%s%s|r|h"):format(cmd, Help.CODE_COLOR, cmd)
end
-- the tester's command, /amedev, links whole with one of its words
local DEV_SUBCOMMANDS = { on = true, off = true, send = true, sync = true, help = true }
function Help.LinkCommands(text)
  return (
    text:gsub("/ame(%a*)( ?)(%a*)", function(tail, space, word)
      local cmd = "/ame" .. tail
      if tail ~= "" and tail ~= "dev" then
        return cmd .. space .. word -- some other word that starts the same
      end
      local known = tail == "dev" and DEV_SUBCOMMANDS or SUBCOMMANDS
      if space == " " and known[word:lower()] then
        return Help.CommandLink(cmd .. " " .. word)
      end
      return Help.CommandLink(cmd) .. space .. word
    end)
  )
end
-- the command in a link (nil for other links)
function Help.LinkedCommand(link)
  return type(link) == "string" and link:match("^amecmd:(.+)$") or nil
end
-- put a command in the chat box, ready to send
function Help.PrefillChat(cmd)
  if ChatFrame_OpenChat then
    ChatFrame_OpenChat(cmd)
  end
end

-- the text of a block (for search)
function Help.BlockText(b)
  if type(b) == "string" then
    return b
  end
  if b.list then
    local parts = {}
    for i, item in ipairs(b.list) do
      parts[i] = type(item) == "table" and (item[1] .. " " .. item[2]) or item
    end
    return table.concat(parts, " ")
  end
  return b.h or ""
end

---------------------------------------------------------------------------------------------------------------------
-- examples: AME's own elements, drawn in an article. Each builder makes a frame in `parent` and returns it with
-- its height set (width: the article's width).

local function row(parent, y, left, right, leftW)
  local a = W.Text(parent, "GameFontHighlightSmall")
  a:SetPoint("TOPLEFT", 10, y)
  a:SetWidth(leftW or 120)
  a:SetText(left)
  local b = W.Text(parent, "GameFontHighlightSmall")
  b:SetPoint("TOPLEFT", 10 + (leftW or 120) + 8, y)
  b:SetPoint("RIGHT", parent, "RIGHT", -10, 0)
  b:SetWordWrap(true)
  b:SetText(right)
  return a, b
end

local function panel(parent, height)
  local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
  W.Skin(f, W.COLORS.panel)
  f:SetHeight(height)
  return f
end

-- a label / value line like the sidebar cards
local function pair(parent, y, label, value)
  local a = W.Text(parent, "GameFontDisableSmall")
  a:SetPoint("TOPLEFT", 10, y)
  a:SetText(label)
  local b = W.Text(parent, "GameFontHighlightSmall", "RIGHT")
  b:SetPoint("TOPRIGHT", -10, y)
  b:SetText(value)
end

-- Candles drawn the way the Item chart draws them (a 1 px wick from low to high, a body from open to close; green
-- closed higher, red lower), from made-up prices, into box (x, y from the top-left of f, w by h).
--   data: { { open, high, low, close }, ... }; lo, hi: the price range the box spans (default: the data's).
-- Returns yOf(price) and xOf(i) for annotations.
local function drawCandles(f, x, y, w, h, data, lo, hi, maxBody)
  if not lo then
    lo, hi = math.huge, -math.huge
    for _, c in ipairs(data) do
      lo, hi = math.min(lo, c[3]), math.max(hi, c[2])
    end
    local pad = (hi - lo) * 0.08
    lo, hi = lo - pad, hi + pad
  end
  local function yOf(p)
    return y + (hi - p) / (hi - lo) * h
  end
  local slot = w / #data
  local bw = math.max(3, math.min(maxBody or 12, math.floor(slot * 0.6)))
  local function xOf(i)
    return math.floor(x + (i - 0.5) * slot)
  end
  for i, c in ipairs(data) do
    local col = c[4] >= c[1] and W.COLORS.up or W.COLORS.down
    local wick = f:CreateTexture(nil, "ARTWORK")
    wick:SetColorTexture(col[1], col[2], col[3], 0.8)
    wick:SetSize(1, math.max(1, yOf(c[3]) - yOf(c[2])))
    wick:SetPoint("TOP", f, "TOPLEFT", xOf(i) + 0.5, -yOf(c[2]))
    local body = f:CreateTexture(nil, "OVERLAY")
    body:SetColorTexture(col[1], col[2], col[3], 1)
    body:SetSize(bw, math.max(1, yOf(math.min(c[1], c[4])) - yOf(math.max(c[1], c[4]))))
    body:SetPoint("TOP", f, "TOPLEFT", xOf(i) + 0.5, -yOf(math.max(c[1], c[4])))
  end
  return yOf, xOf, bw
end

-- candles from closing prices, the way AME builds them: each opens where the last one closed. Optional per-candle
-- extras: lows[i] / highs[i] (how far the wick reaches beyond the body).
local function chain(closes, lows, highs)
  local out, prev = {}, closes[1]
  for i, c in ipairs(closes) do
    local o = i == 1 and c - 2 or prev
    out[i] = {
      o,
      math.max(o, c) + ((highs and highs[i]) or 2),
      math.min(o, c) - ((lows and lows[i]) or 3),
      c,
    }
    prev = c
  end
  return out
end

Help.EXAMPLES = {
  -- one green and one red candle, the green one's four prices labelled
  candleAnatomy = function(parent)
    local f = panel(parent, 176)
    local data = { { 100, 141, 70, 128 }, { 128, 133, 98, 112 } }
    local yOf, xOf, bw = drawCandles(f, 16, 14, 110, 140, data, 62, 146, 18)
    local labels = {
      { 141, L["High: the highest price seen"] },
      { 128, L["Close: the market price at the end"] },
      { 100, L["Open: where the previous candle closed"] },
      { 70, L["Low: the cheapest listing seen (the wick)"] },
    }
    for _, l in ipairs(labels) do
      local y = math.floor(yOf(l[1]))
      local line = f:CreateTexture(nil, "ARTWORK")
      W.Fill(line, W.COLORS.border)
      line:SetHeight(1)
      line:SetPoint("TOPLEFT", f, "TOPLEFT", xOf(1) + bw / 2 + 3, -y)
      line:SetPoint("RIGHT", f, "TOPLEFT", 150, 0)
      local t = W.Text(f, "GameFontHighlightSmall")
      t:SetPoint("LEFT", f, "TOPLEFT", 156, -y)
      t:SetPoint("RIGHT", f, "RIGHT", -10, 0)
      t:SetText(l[2])
    end
    for i, word in ipairs({ W.Color("good", L["Up"]), W.Color("bad", L["Down"]) }) do
      local t = W.Text(f, "GameFontDisableSmall", "CENTER")
      t:SetPoint("TOP", f, "TOPLEFT", xOf(i), -158)
      t:SetText(word)
    end
    return f
  end,
  -- five shapes worth knowing, each a small chart beside what it means
  candlePatterns = function(parent)
    local patterns = {
      {
        chain({ 100, 104, 103, 109, 114, 120, 126, 131 }),
        L["Climbing: green candles, each closing higher. Buyers take listings faster than sellers replace them."],
      },
      {
        chain({ 100, 101, 99, 100, 102, 101, 100, 101 }, { 3, 24, 4, 28, 3, 22, 4, 26 }),
        L["Long lower wicks, steady bodies: someone keeps listing far below the market, and those sell before the price moves. Cheap copies are worth watching for."],
      },
      {
        chain({ 100, 102, 101, 103, 102, 104, 103, 104 }, nil, { 2, 2, 2, 34, 2, 2, 2, 2 }),
        L["A tall upper wick: the price jumped once - often a scan with nothing cheap up - and didn't hold. Don't price off the spike."],
      },
      {
        chain({ 100, 103, 106, 108, 110, 93, 86, 84 }),
        L["A big red candle after a climb: sellers piled in and undercut each other. Check the supply bars below the candles before buying into it."],
      },
      {
        chain({ 100, 101, 100, 101, 100, 100, 101, 100 }, { 1, 1, 1, 1, 1, 1, 1, 1 }, { 1, 1, 1, 1, 1, 1, 1, 1 }),
        L["Small bodies, short wicks: a quiet, steady market. Its market price is a safe guide."],
      },
    }
    local ROW = 62
    local f = panel(parent, #patterns * ROW + 8)
    for k, p in ipairs(patterns) do
      local top = 8 + (k - 1) * ROW
      local box = f:CreateTexture(nil, "BACKGROUND", nil, 1)
      W.Fill(box, W.COLORS.chart.bg)
      box:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -top)
      box:SetSize(140, ROW - 8)
      drawCandles(f, 14, top + 4, 132, ROW - 16, p[1])
      local t = W.Text(f, "GameFontHighlightSmall")
      t:SetPoint("TOPLEFT", f, "TOPLEFT", 162, -top - 4)
      t:SetPoint("RIGHT", f, "RIGHT", -10, 0)
      t:SetWordWrap(true)
      t:SetText(p[2])
    end
    return f
  end,
  signals = function(parent)
    local f = panel(parent, 6 * 22 + 12)
    local rows = {
      { "buy", L["Unusually cheap for this item, given how much its price usually moves"] },
      { "hold", L["Within its usual range"] },
      { "sell", L["Unusually expensive for this item, given how much its price usually moves"] },
      { "wait", L["Cheap, but sellers are dumping: wait for the bottom"] },
      { "vendor", L["A vendor pays more than the auction house nets after the cut and the deposit"] },
      { "disenchant", L["Its enchanting materials are worth more than it sells for: disenchant it"] },
    }
    for k, r in ipairs(rows) do
      row(f, -8 - (k - 1) * 22, W.SignalGlyph(r[1]), W.Dim(r[2]), 90)
    end
    return f
  end,
  confidence = function(parent)
    local f = panel(parent, 3 * 22 + 12)
    local rows = {
      { "high", L["plenty of recent scans"] },
      { "medium", L["some recent scans"] },
      { "low", L["few or old scans: treat with care"] },
    }
    for k, r in ipairs(rows) do
      row(f, -8 - (k - 1) * 22, W.Confidence(r[1]), W.Dim(r[2]), 40)
    end
    return f
  end,
  sellBar = function(parent)
    local f = panel(parent, 50)
    -- as the bar draws itself (SellAssist): the accent line on top, the price large, the confidence by the buttons
    local edge = f:CreateTexture(nil, "OVERLAY")
    edge:SetHeight(2)
    edge:SetPoint("TOPLEFT", 1, -1)
    edge:SetPoint("TOPRIGHT", -1, -1)
    W.Fill(edge, W.COLORS.accent)
    local title = W.Text(f, "GameFontHighlightLarge")
    title:SetPoint("TOPLEFT", 12, -8)
    title:SetText(L["Post at %s"]:format(W.Money(18700)))
    local unit = W.Text(f, "GameFontDisableSmall")
    unit:SetPoint("BOTTOMLEFT", title, "BOTTOMRIGHT", 6, 1)
    unit:SetText(L["per unit"])
    local info = W.Text(f, "GameFontDisableSmall")
    info:SetPoint("BOTTOMLEFT", 12, 8)
    info:SetPoint("RIGHT", -10, 0)
    info:SetWordWrap(false)
    info:SetText(
      L["Just under %d listed at %s"]:format(20, W.Money(19100))
        .. "  ·  "
        .. L["sells in %s"]:format(W.Hours(5))
        .. "  ·  "
        .. L["you net %s after the %d%% cut"]:format(W.Money(17765), 5)
    )
    local prev
    for i, b in ipairs({
      { L["Market %s"]:format(W.Money(16400)) },
      { L["Patient %s"]:format(W.Money(20900)) },
      { L["Normal %s"]:format(W.Money(18700)), true },
      { L["Quick %s"]:format(W.Money(13800)) },
    }) do
      local btn = W.Button(f, b[1], 80, 22)
      btn:SetWidth(math.ceil(btn.label:GetStringWidth() or 60) + 20)
      if i == 1 then
        W.Primary(btn) -- Market, the bar's main action
      end
      btn:SetSelected(b[2] or false)
      if prev then
        btn:SetPoint("RIGHT", prev, "LEFT", -6, 0)
      else
        btn:SetPoint("TOPRIGHT", -10, -5)
      end
      prev = btn
    end
    local conf = W.Text(f, "GameFontDisableSmall")
    conf:SetPoint("RIGHT", prev, "LEFT", -12, 0)
    conf:SetText(L["Confidence"] .. " " .. W.Confidence("high"))
    return f
  end,
  verdict = function(parent)
    local f = panel(parent, 96)
    pair(f, -8, L["Verdict"], W.SignalGlyph("sell"))
    local head = W.Text(f, "GameFontHighlight")
    head:SetPoint("TOPLEFT", 10, -28)
    head:SetText(L["Pricier than usual"])
    local why = W.Text(f, "GameFontHighlightSmall")
    why:SetPoint("TOPLEFT", 10, -48)
    why:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    why:SetWordWrap(true)
    why:SetText(
      L["%d%% above its %d-day average (%s)"]:format(56, 7, W.Money(61300))
        .. L["; it usually moves ~%d%% a day"]:format(8)
        .. ". "
        .. L["Good time to post."]
    )
    return f
  end,
  legend = function(parent)
    local c = W.COLORS.chart -- the chart's own colours
    local rows = {
      { W.COLORS.up, L["Up"], 8, 8 },
      { W.COLORS.down, L["Down"], 8, 8 },
      { c.average, L["7-day average"], 12, 3 },
      { c.fast, L["MA %d (%s)"]:format(20, L["%d days"]:format(5)), 12, 3 },
      { c.supply, L["Supply"], 8, 8 },
      { c.bought, L["You bought"], 8, 8 },
      { c.sold, L["You sold"], 8, 8 },
    }
    local f = panel(parent, #rows * 16 + 12)
    for k, r in ipairs(rows) do
      local sw = f:CreateTexture(nil, "OVERLAY")
      sw:SetSize(r[3], r[4])
      sw:SetPoint("LEFT", f, "TOPLEFT", 12, -14 - (k - 1) * 16)
      sw:SetColorTexture(r[1][1], r[1][2], r[1][3], 1)
      local t = W.Text(f, "GameFontHighlightSmall")
      t:SetPoint("LEFT", f, "TOPLEFT", 30, -14 - (k - 1) * 16)
      t:SetText(r[2])
    end
    return f
  end,
  route = function(parent)
    local f = panel(parent, 5 * 18 + 22)
    pair(f, -8, L["Buy at the %s"]:format(L["Horde AH"]), W.Money(57500))
    pair(f, -26, L["Sells at the %s"]:format(L["Goblin AH"]), W.Money(78500))
    pair(f, -44, L["%d%% cut"]:format(15), W.Color("bad", "- " .. W.Plain(W.Money(11775))))
    pair(f, -62, L["Deposit if unsold"], W.Money(10000))
    pair(f, -86, L["You net"], W.Color("good", "+" .. W.Plain(W.Money(-0 + 9225))))
    return f
  end,
  -- the toolbar's signal button as it reads with Buy picked
  signalFilter = function(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetHeight(24)
    local btn = W.Button(f, W.SignalGlyph("buy") .. (W.ARROW_DOWN or " v"), 80, 24)
    btn:SetPoint("LEFT", 0, 0)
    return f
  end,
}
