"""Writes the price file for the in-game addon and zips the addon with it."""
import os, re, zipfile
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
BAT = r"""@echo off
rem Brings the Market Trader addon and its prices up to date. Your settings and trades are kept by the game elsewhere.
if not "%~1"=="" goto work
copy /y "%~f0" "%TEMP%\MarketTraderUpdate.bat" >nul
"%TEMP%\MarketTraderUpdate.bat" "%~dp0."
:work
setlocal
set "HERE=%~1"
set "NEW=%TEMP%\MarketTraderNew"
if not exist "%HERE%\MarketTrader.toc" goto lost
if exist "%NEW%" rmdir /s /q "%NEW%"
mkdir "%NEW%"
echo Downloading...
"%SystemRoot%\System32\curl.exe" -fsSL -o "%NEW%\new.zip" "{url}addon/MarketTrader.zip?%RANDOM%"
if errorlevel 1 goto offline
"%SystemRoot%\System32\tar.exe" -xf "%NEW%\new.zip" -C "%NEW%"
if errorlevel 1 goto broken
if not exist "%NEW%\MarketTrader\MarketTrader.toc" goto broken
if not exist "%NEW%\MarketTrader\Data.lua" goto broken
set "SAME=yes"
fc /b "%HERE%\MarketTrader.toc" "%NEW%\MarketTrader\MarketTrader.toc" >nul
if errorlevel 1 set "SAME=no"
xcopy "%NEW%\MarketTrader" "%HERE%" /e /y /q /i >nul
if errorlevel 1 goto failed
rmdir /s /q "%NEW%"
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
echo.
pause
"""


def version(source):
    with open(os.path.join(source, NAME + ".toc"), encoding="utf-8") as f: return re.search(r"## Version: (\S+)", f.read())[1]


def data_lua(s, ver=""):
    when = datetime.fromtimestamp(s["updated"], ZoneInfo(s["tz"])).strftime("%a %d %b, %H:%M")
    lines = [f"-- Made automatically. Prices from {when}.", f"MarketTrader_Data = {{version={quote(ver)},",
             (f"rules={{deal={s['rules']['deal']},margin={s['rules']['margin']},least={s['rules'].get('least', 0)},fee={s['rules']['fee']:.4f}}}," if s.get("rules") else "")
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
        if r: extra = ",{" + ",".join(f"[{p['id']}]={num(p['cost'])}" for p in r["parts"]) + "}" + (f",{r['main']}" if c["strat"] == "disenchant" else ",0") + f",{quote(c.get('prof', 'alchemy'))}" + f",{num((r.get('learn') or {}).get('skill'))},{quote(where(r.get('learn')))}"
        lines.append(f"{{{quote(c['strat'])},{c['id']},{c['buy']},{c['sell']},{c['units']},{c['profit']},{quote(c['why'])},{quote(c['risk'])}{extra}}},")
    lines += ["},", "timed={"]                                 # days, item, most to pay, about what each costs, asking price, how many, sold in time out of 100 past times, falling
    for c in s.get("timed", []): lines.append(f"{{{c['days']},{c['id']},{c['buy']},{c['cost']},{c['sell']},{c['units']},{c['hit']},{int(c['falling'])}}},")
    lines += ["},", "practice={" + ",".join(f"[{d}]={{{p['n']},{p['sold']},{p['won']},{num(p['ret'])}}}" for d, p in s.get("practice", {}).items()) + "},",
              "band={" + ",".join(f"[{i['id']}]={{{','.join(f'{v:g}' for v in i['band'])}}}" for i in s["items"] if i.get("band")) + "},"]   # sells well from, to, how many a day, how many a day at the top
    lines += ["book={"]                                  # cheapest price levels: price, units, price, units...
    for i, levels in s.get("books", {}).items():
        if levels: lines.append(f"[{i}]={{{','.join(f'{p},{q}' for p, q in levels)}}},")
    lines += ["},", "recipes={"]                                # makes, how many, profession, skill, has a cooldown, {ingredient, how many, ...}
    used = set()
    for p, n, prof, skill, slow, parts in s.get("makes", []):
        used.update([p, *(i for i, _ in parts)])
        lines.append(f"{{{p},{n},{quote(prof)},{skill},{slow},{{{','.join(f'{i},{q}' for i, q in parts)}}}}},")
    known = {i["id"] for i in s["items"]}
    lines += ["},", "vendor={" + ",".join(f"[{i}]={num(p)}" for i, p in s["vendor"].items()) + "},",
              "names={" + ",".join(f"[{i}]={quote(s['names'][i])}" for i in sorted(used - known) if i in s["names"]) + "},"]
    return "\n".join(lines + ["}", ""])


def build(source, out, summary, url):
    """out/Data.lua for quick updates and out/MarketTrader.zip for a full install."""
    os.makedirs(out, exist_ok=True)
    data = data_lua(summary, version(source))
    with open(os.path.join(out, "Data.lua"), "w", encoding="utf-8") as f: f.write(data)
    with zipfile.ZipFile(os.path.join(out, NAME + ".zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(os.listdir(source)):
            if f != "Data.lua": z.write(os.path.join(source, f), f"{NAME}/{f}")
        z.writestr(f"{NAME}/Data.lua", data)
        if url: z.writestr(f"{NAME}/Update prices.bat", BAT.format(url=url).replace("\n", "\r\n"))
