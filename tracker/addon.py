"""Writes the price file for the in-game addon and zips the addon with it."""
import os, re, zipfile, zlib
from datetime import datetime
from zoneinfo import ZoneInfo

NAME = "MarketTrader"
quote = lambda s: '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ").replace("|", "/") + '"'
num = lambda v: "0" if v is None else str(int(v))


def gold(c):
    g, s, k = c // 10000, c // 100 % 100, c % 100
    return " ".join(x for x in (f"{g}g" if g else "", f"{s}s" if s else "", f"{k}c" if k and g < 10 else "") if x) or "0c"


def where(l):
    """Where a recipe comes from, in a few words."""
    if not l: return ""
    text = l["from"] if l["from"] != "Unknown" else ""
    if l.get("info"): text = l["info"] if l["info"] == "Random drop" else text + ": " + l["info"]
    if l.get("cost"): text += f" ({gold(l['cost'])})"
    if l.get("auction"): text += (", or " if text else "") + f"on the auction house for {gold(l['auction'])}"
    return text


# Windows reads a running .bat from disk, so it works from a copy of itself and can then safely replace everything here.
# "auto" is the quiet way in, used by the scheduled task: it looks at a tiny file first and only downloads when there is something new.
TASK = "Market Trader prices"
BAT = r"""@echo off
rem Brings the Market Trader addon and its prices up to date. Your settings and trades are kept by the game elsewhere.
if "%~1"=="work" goto work
set "COPY=%TEMP%\MarketTraderUpdate.bat"
if "%~1"=="auto" set "COPY=%TEMP%\MarketTraderAuto.bat"
copy /y "%~f0" "%COPY%" >nul
"%COPY%" work "%~dp0." %1
:work
setlocal
set "HERE=%~2"
set "AUTO=%~3"
set "NEW=%TEMP%\MarketTraderNew%AUTO%"
set "SYS=%SystemRoot%\System32"
if not exist "%HERE%\MarketTrader.toc" goto lost
rem Keeps a copy of your trades where the dashboard can find it: Documents\Market Trader\MarketTrader.lua. Only newer copies, and nothing is uploaded.
set "DOCS=%USERPROFILE%\Documents\Market Trader"
if not exist "%DOCS%" mkdir "%DOCS%" >nul 2>&1
for /d %%A in ("%HERE%\..\..\..\WTF\Account\*") do if exist "%%A\SavedVariables\MarketTrader.lua" xcopy /d /y /q "%%A\SavedVariables\MarketTrader.lua" "%DOCS%\" >nul 2>&1
if exist "%NEW%" rmdir /s /q "%NEW%"
mkdir "%NEW%"
if not "%AUTO%"=="auto" goto fetch
"%SYS%\curl.exe" -fsSL -m 60 -o "%NEW%\stamp.txt" "{url}addon/stamp.txt?%RANDOM%%RANDOM%"
if errorlevel 1 goto offline
echo checked>"%HERE%\checked.txt"
fc /b "%HERE%\stamp.txt" "%NEW%\stamp.txt" >nul 2>&1
if not errorlevel 1 goto done
:fetch
echo Downloading...
"%SYS%\curl.exe" -fsSL -m 300 -o "%NEW%\new.zip" "{url}addon/MarketTrader.zip?%RANDOM%%RANDOM%"
if errorlevel 1 goto offline
"%SYS%\tar.exe" -xf "%NEW%\new.zip" -C "%NEW%"
if errorlevel 1 goto broken
if not exist "%NEW%\MarketTrader\MarketTrader.toc" goto broken
if not exist "%NEW%\MarketTrader\Data.lua" goto broken
set "SAME=yes"
fc /b "%HERE%\MarketTrader.toc" "%NEW%\MarketTrader\MarketTrader.toc" >nul
if errorlevel 1 set "SAME=no"
if not "%AUTO%"=="auto" goto install
if "%SAME%"=="yes" goto install
rem A new version needs the game closed, so in the background it waits for that.
"%SYS%\tasklist.exe" /nh | "%SYS%\findstr.exe" /i /b "wow" >nul
if not errorlevel 1 goto done
:install
rem Tells the addon that Windows is doing this by itself.
"%SYS%\schtasks.exe" /query /tn "{task}" >nul 2>&1
if not errorlevel 1 echo MarketTrader_Auto = true>>"%NEW%\MarketTrader\Data.lua"
xcopy "%NEW%\MarketTrader" "%HERE%" /e /y /q /i >nul
if errorlevel 1 goto failed
echo.
if "%SAME%"=="yes" echo Prices updated. Type /reload in game.
if "%SAME%"=="no" echo Prices updated, and a NEW VERSION of the addon was installed.
if "%SAME%"=="no" echo Close the game completely and start it again. A /reload is not enough this time.
goto done
:lost
echo This has to stay inside the MarketTrader addon folder. Nothing was changed.
goto done
:offline
echo Could not download the update. Check your internet connection and try again. Nothing was changed.
goto done
:broken
echo The download was damaged. Try again in a minute. Nothing was changed.
goto done
:failed
echo Could not replace the addon's files. Close the game and try again.
:done
if exist "%NEW%" rmdir /s /q "%NEW%"
if "%AUTO%"=="auto" exit /b
echo.
pause
"""

# Starts the updater without a window, so nothing pops up over the game.
QUIET = r'''' Runs "Update prices.bat" without a window. Windows starts this every 5 minutes if you turned on automatic updates.
Dim shell, here
Set shell = CreateObject("WScript.Shell")
here = Left(WScript.ScriptFullName, InStrRev(WScript.ScriptFullName, "\"))
shell.Run """" & here & "Update prices.bat"" auto", 0, False
'''

# Turns the scheduled task on or off, and checks that it really runs.
SWITCH = r"""@echo off
if "%~1"=="work" goto work
copy /y "%~f0" "%TEMP%\MarketTraderSwitch.bat" >nul
"%TEMP%\MarketTraderSwitch.bat" work "%~dp0."
:work
setlocal
set "HERE=%~f2\"
set "SYS=%SystemRoot%\System32"
title Market Trader: automatic updates
if not exist "%HERE%MarketTrader.toc" goto lost
if not exist "%HERE%Update quietly.vbs" goto lost
"%SYS%\schtasks.exe" /query /tn "{task}" >nul 2>&1
if not errorlevel 1 goto ison
echo Automatic updates are OFF.
echo.
echo Turned on, Windows looks for new prices every 5 minutes while you are logged in.
echo It works out of sight and only downloads when there is something new.
echo.
"%SYS%\choice.exe" /c YN /m "Turn them on"
if errorlevel 2 goto done
if exist "%HERE%checked.txt" del "%HERE%checked.txt"
if exist "%HERE%stamp.txt" del "%HERE%stamp.txt"
"%SYS%\schtasks.exe" /create /f /tn "{task}" /sc minute /mo 5 /tr "wscript.exe //B \"%HERE%Update quietly.vbs\"" >nul
if errorlevel 1 goto refused
"%SYS%\schtasks.exe" /run /tn "{task}" >nul
echo Checking that it works...
set /a TRIES=0
:look
if exist "%HERE%checked.txt" goto works
set /a TRIES+=1
if %TRIES% geq 30 goto silent
"%SYS%\ping.exe" -n 3 127.0.0.1 >nul
goto look
:works
echo.
echo Automatic updates are ON. In game, press "New prices" in the window when it appears.
echo To turn them off, run this file again.
goto done
:silent
"%SYS%\schtasks.exe" /delete /f /tn "{task}" >nul
echo.
echo It didn't run, so it has been turned off again. Check your internet connection and try once more.
echo "Update prices.bat" still works as before.
goto done
:refused
echo.
echo Windows didn't allow it. Nothing was changed. "Update prices.bat" still works as before.
goto done
:ison
echo Automatic updates are ON.
echo.
"%SYS%\choice.exe" /c YN /m "Turn them off"
if errorlevel 2 goto done
"%SYS%\schtasks.exe" /delete /f /tn "{task}" >nul
if errorlevel 1 goto refused
echo.
echo Automatic updates are OFF. Use "Update prices.bat" when you want new prices.
goto done
:lost
echo This has to stay inside the MarketTrader addon folder. Nothing was changed.
:done
echo.
pause
"""


def version(source):
    with open(os.path.join(source, NAME + ".toc"), encoding="utf-8") as f: return re.search(r"## Version: (\S+)", f.read())[1]


def data_lua(s, ver=""):
    when = datetime.fromtimestamp(s["updated"], ZoneInfo(s["tz"])).strftime("%a %d %b, %H:%M")
    lines = [f"-- Made automatically. Prices from {when}.", f"MarketTrader_Data = {{version={quote(ver)},",
             (f"rules={{deal={s['rules']['deal']},margin={s['rules']['margin']},least={s['rules'].get('least', 0)},fee={s['rules']['fee']:.4f},cheap={s['rules'].get('cheap', 0)},busy={s['rules'].get('busy', 0)},slow={s['rules'].get('slow', 0)}}}," if s.get("rules") else "")
             + (f"market={{{','.join(map(str, s['market']))}}}," if s.get("market") else "")
             + (f"history={{{s['seed']['done']},{s['seed']['total']}}}," if s.get("seed") and not s["seed"]["off"] else "")
             + f"ts={s['updated']},house={quote(s['house'])},cut={s['cut']},utc={int(datetime.fromtimestamp(s['updated'], ZoneInfo(s['tz'])).utcoffset().total_seconds())},demo={'true' if s['demo'] else 'false'},", "items={"]
    for i in s["items"]:
        lines.append(f"[{i['id']}]={{{quote(i['name'])},{num(i['min'])},{num(i['typical'])},{num(i['sold24'])},{num(i['qty'])},{quote(i['signal'])},{round(i.get('change72') or 0)}"
                     + (",{" + ",".join(map(str, i["timing"]["curve"])) + "}" if (i.get("timing") or {}).get("curve") else ",false") + f",{(i.get('timing') or {}).get('days', 0)},{num(s.get('pays', {}).get(i['id']))}"
                     + ("" if i.get("rate") is None else f",{i['rate']:g}") + "},")
    for i, price in s["vendor"].items():
        if not any(x["id"] == i for x in s["items"]): lines.append(f"[{i}]={{{quote(s['names'][i])},0,0,0,0,\"Vendor\"}},")
    lines += ["},", "chances={"]
    made = {c["product"]: c for c in s.get("crafts", []) if c.get("cost")}
    for c in s["chances"][:400]:
        extra, r = "", made.get(c["id"]) if c["strat"] in ("craft", "disenchant") else None
        if c["strat"] == "cycle" and c.get("group"): extra = f",nil,nil,nil,nil,nil,{quote(c['group'])},{c.get('day', 0)}"      # 164: fields 14, 15
        if r: extra = ",{" + ",".join(f"[{p['id']}]={num(p['cost'])}" for p in r["parts"]) + "}" + (f",{r['main']}" if c["strat"] == "disenchant" else ",0") + f",{quote(c.get('prof', 'alchemy'))}" + f",{num((r.get('learn') or {}).get('skill'))},{quote(where(r.get('learn')))}"
        lines.append(f"{{{quote(c['strat'])},{c['id']},{c['buy']},{c['sell']},{c['units']},{c['profit']},{quote(c['why'])},{quote(c['risk'])}{extra}}},")
    lines += ["},", "cycle={"]                                 # item: cheapest hour, dearest hour, % of days that held, first of the 3 busiest selling hours
    for i in s["items"]:
        t = i.get("timing") or {}
        g = t.get("groups") or {}
        pats = ",".join(f"{k}={{{p['buy']},{p['sell']},{p['held']},{num(p['swing'])},{p['days']}}}" for k, p in sorted(g.items()) if k != "busy" and p["held"] >= 70)
        busy = ",".join(str(b) for b in g.get("busy") or [])
        if t.get("buy") is not None or pats:      # 164: field 6, each kind of day's cheap and dear hours; field 7, how busy each weekday is
            lines.append(f"[{i['id']}]={{{num(t.get('buy'))},{num(t.get('sell'))},{num(t.get('held'))},{num(t.get('peak', t.get('sell')))},{num(t.get('peak_share'))},{{{pats}}},{{{busy}}}}},")
    lines += ["},", "slow={" + ",".join(f"[{i['id']}]={i['slow']}" for i in s["items"] if (i.get("slow") or 0) >= 100) + "},"]   # a slow day's sales, for goods that sell 100+ a day
    lines += ["timed={"]                                 # days, item, most to pay, about what each costs, asking price, how many, sold in time out of 100 past times, falling
    for c in s.get("timed", []): lines.append(f"{{{c['days']},{c['id']},{c['buy']},{c['cost']},{c['sell']},{c['units']},{c['hit']},{int(c['falling'])},{num(round(c.get('allow') or 0))},{c.get('odds', c['hit'])},{c.get('proven', 2)},{quote(c.get('why_proven') or '')}}},")
    lines += ["},", "practice={" + ",".join(f"[{d}]={{{p['n']},{p['sold']},{p['won']},{num(p['ret'])}}}" for d, p in s.get("practice", {}).items()) + "},",
              "evidence={" + ",".join(f"[{quote(k)}]={{{e['state']},{e['n']},{e['won']},{num(e['ret'])},{int(bool(e['tight']))},{int(bool(e['risky']))},{quote(e['why'])}}}" for k, e in sorted(s.get("evidence", {}).items())) + "},",
              "relist={" + ",".join(f"[{i}]={num(r)}" for i, r in sorted(s.get("relist", {}).items())) + "},",
              "weekly={" + ",".join(f"[{i}]={{{c['cheap']},{c['dear']},{num(c['swing'])},{c['weeks']},{c['held']},{c['low']},{c['high']},{c.get('proven', 2)},{quote(c.get('why') or '')},{num(c.get('there'))},{num(c.get('units'))}}}" for i, c in sorted(s.get("weekly", {}).items())) + "},",
              "dmf={" + ",".join(f"[{i}]={{{v[0]},{v[1]}}}" for i, v in sorted(s.get("dmf", {}).items())) + "},",
              "hist={" + ",".join(f"[{i}]={quote(v)}" for i, v in sorted(s.get("hist", {}).items())) + "},",
              "honest={" + ",".join(f"[{d if isinstance(d, int) or str(d).isdigit() else quote(str(d))}]={{{p['n']},{p['sold']},{p['won']},{num(p['ret'])}}}" for d, p in s.get("honest", {}).items()) + "},",
              "band={" + ",".join(f"[{i['id']}]={{{','.join(f'{v:g}' for v in i['band'])}}}" for i in s["items"] if i.get("band")) + "},"]   # sells well from, to, how many a day, how many a day at the top
    lines += ["crafts={"]                                      # item, made per craft, how many, cost each, asking price, days, profit, sold in time %, why, profession, skill, has a cooldown
    for c in s.get("workshop", []): lines.append(f"{{{c['id']},{c['makes']},{c['units']},{c['cost']},{c['sell']},{c['days']},{c['profit']},{c['hit']},{quote(c['why'])},{quote(c['prof'])},{num(c['skill'])},{int(c['slow'])},{num(round(c.get('allow') or 0))},{c.get('odds', c['hit'])}}},")
    lines += ["},", "made={" + ",".join(f"[{d}]={{{p['n']},{p['sold']},{p['won']},{num(p['ret'])}}}" for d, p in s.get("made_score", {}).items()) + "},",
              "plain={" + ",".join(f"[{i}]=true" for i in s.get("plain", ())) + "},",
              "paused={" + ",".join(f"[{i}]={p[0]}" for i, p in sorted((s.get("paused") or {}).items())) + "},",
              "news={" + ",".join([f"{{{e['ts']},{quote(e['text'][:160])},{quote(e['way'])},{e['n']},{e['change'] if e['change'] is not None else 'false'},{int(e['strong'])}}}"
                                  for e in (s.get("news") or []) if s["updated"] - e["ts"] < 14 * 86400 and (e["strong"] or e["way"] in ("demand", "need"))][:8]) + "},",
              "hold={" + ",".join(f"[{i['id']}]={{{','.join(map(str, i['hold']))}}}" for i in s["items"] if i.get("hold")) + "},"]             # worth waiting for: price, days, % of past times
    flat7 = lambda t: "{" + ",".join(map(str, t)) + "}" if t else "false"          # usually cheapest: best weekday (Monday 0), weeks, weeks it held, by weekday; best hour, days, days it held, by hour; dearest weekday, weeks it held
    lines += ["cheap={" + ",".join(f"[{i}]={{{c.get('wbest', -1)},{c.get('weeks', 0)},{c.get('whits', 0)},{flat7(c.get('week'))},{c.get('hbest', -1)},{c.get('days', 0)},{c.get('hhits', 0)},{flat7(c.get('hour'))},{c.get('wdear', -1)},{c.get('dhits', 0)}}}" for i, c in sorted((s.get("cheap") or {}).items(), key=lambda x: int(x[0]))) + "},",
              "supply={" + ",".join(f"[{i}]={t}" for i, t in sorted((s.get("supply") or {}).items(), key=lambda x: int(x[0]))) + "},",
              "reset={" + ",".join(str(int(v)) for v in (s.get("reset") or [2, 4])) + "},",           # weekly reset: weekday (Monday 0), hour in UTC
              "events={" + ",".join(f"{{{int(t)},{quote(n)}}}" for t, n in (s.get("events") or [])) + "},",                # raid openings: time, name
              # 173: the event calendar (start, end, name, kind), what paid at past events of each kind (item, events seen, paid, return %, strong),
              # announced content without a date, and test realm notes that name goods (time, text, way, items)
              "calendar={" + ",".join(f"{{{int(a)},{int(b)},{quote(n)},{quote(k)}}}" for a, b, n, k in (s.get("calendar") or [])) + "},",
              "evplans={" + ",".join(f"[{quote(k)}]={{" + ",".join(f"{{{i},{n},{w},{num(r)},{int(st)}}}" for i, n, w, r, st in ps) + "}" for k, ps in sorted((s.get("evplans") or {}).items())) + "},",
              # 212: BoE gear worth 5g or more, for price history and gearing only: cheapest now, listed, usual, the month's
              # lowest and highest, usual cheapest weekday (-1 none), weeks it held, weeks seen, sold in a week, days seen, daily prices
              "boe={" + ",".join(f"[{i}]={{{num(b['low'])},{b['n']},{b['usual']},{b['lo']},{b['hi']},{b['cheap']},{b['held']},{b['weeks']},{b['sold7']},{b['days']},{quote(b['line'])}}}"
                                 for i, b in sorted((s.get("boe") or {}).items())) + "},",
              "announced={" + ",".join(f"{{{quote(n)},{quote(k)}}}" for n, k in (s.get("announced") or [])) + "},",
              "speculative={" + ",".join(f"{{{int(e['ts'])},{quote(e['text'][:160])},{quote(e.get('way') or '')},{{{','.join(str(i) for i in e['ids'][:40])}}}}}" for e in (s.get("speculative") or [])) + "},"]
    three = lambda t: "{" + ",".join(map(str, t)) + "}"                            # batch sizes: price, then for 2, 8 and 24 hours how many sold 19 in 20, 9 in 10 and 4 in 5 times
    lines += ["lots={" + ",".join(f"[{i}]={{" + ",".join(f"{{{p},{three(a)},{three(b)},{three(c)}}}" for p, a, b, c in t) + "}" for i, t in sorted((s.get("lots") or {}).items(), key=lambda x: int(x[0]))) + "},"]
    lines += ["book={"]                                  # cheapest price levels: price, units, price, units...
    for i, levels in s.get("books", {}).items():
        if levels: lines.append(f"[{i}]={{{','.join(f'{p},{q}' for p, q in levels)}}},")
    lines += ["},", "learnbook={"]                                # where to learn a recipe: from, details, vendor price, auction price, good days, of days, weekday, good-day profit, profession, skill, recipe item
    for i, b in sorted((s.get("learnbook") or {}).items(), key=lambda x: int(x[0])):
        lines.append(f"[{i}]={{{quote(b['source'])},{quote(b['info'])},{num(b['cost'])},{num(b['auction'])},{b['days']},{b['of']},{b['weekday']},{num(b['good'])},{quote(b['prof'])},{num(b['skill'])},{quote(b['item']) if b.get('item') else 'false'}}},")
    lines += ["},", "recipes={"]                                # makes, how many, profession, skill, has a cooldown, {ingredient, how many, ...}
    used = set()
    for p, n, prof, skill, slow, parts in s.get("makes", []):
        used.update([p, *(i for i, _ in parts)])
        lines.append(f"{{{p},{n},{quote(prof)},{skill},{slow},{{{','.join(f'{i},{q}' for i, q in parts)}}}}},")
    if s.get("gather"): used.update(i for t in (*(x for v in s["gather"]["nodes"].values() for x in v[3:]), *(x for _, x in s["gather"]["skins"]), *s["gather"]["beasts"].values()) for i in t[::2])
    known = {i["id"] for i in s["items"]}
    lines += ["},", "vendor={" + ",".join(f"[{i}]={num(p)}" for i, p in s["vendor"].items()) + "},",
              "names={" + ",".join(f"[{i}]={quote(s['names'][i])}" for i in sorted(used - known) if i in s["names"]) + "},"]
    g, flat = s.get("gather"), lambda t: "{" + ",".join(str(v) if isinstance(v, int) else f"{v:g}" for v in t) + "}"
    if g:                                                        # node -> profession, skill, swings, {item, average, ...}, {the same in Zul'Gurub}
        lines += ["gather={scarce={" + ",".join(f"[{i}]=true" for i in g["scarce"]) + "},nodes={"]
        lines += [f"[{quote(n)}]={{{quote(p)},{need},{swings:g},{flat(items)}{',' + flat(zg) if zg else ''}}}," for n, (p, need, swings, items, zg) in g["nodes"].items()]
        lines += ["},skins={" + ",".join(f"{{{level},{flat(items)}}}" for level, items in g["skins"]) + "},beasts={"]
        lines += [f"[{quote(n)}]={flat(items)}," for n, items in g["beasts"].items()] + [f"}},skinnable={quote(','.join(g['skinnable']))}}},"]
    return "\n".join(lines + ["}", ""])


def build(source, out, summary, url):
    """out/Data.lua for quick updates and out/MarketTrader.zip for a full install."""
    os.makedirs(out, exist_ok=True)
    data = data_lua(summary, version(source))
    stamp = f"{version(source)} {zlib.crc32(data.encode()):x} {summary['updated']}\n"         # differs whenever anything in the zip that matters does
    with open(os.path.join(out, "Data.lua"), "w", encoding="utf-8") as f: f.write(data)
    with zipfile.ZipFile(os.path.join(out, NAME + ".zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(os.listdir(source)):
            if f != "Data.lua": z.write(os.path.join(source, f), f"{NAME}/{f}")
        z.writestr(f"{NAME}/Data.lua", data)
        z.writestr(f"{NAME}/stamp.txt", stamp)
        if url:
            for file, text in (("Update prices.bat", BAT.format(url=url, task=TASK)), ("Update quietly.vbs", QUIET), ("Automatic updates.bat", SWITCH.format(task=TASK))):
                z.writestr(f"{NAME}/{file}", text.replace("\n", "\r\n"))
    with open(os.path.join(out, "stamp.txt"), "w", encoding="utf-8", newline="") as f: f.write(stamp)
