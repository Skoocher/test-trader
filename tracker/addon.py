"""Writes the price file for the in-game addon and zips the addon with it."""
import os, shutil, zipfile
from datetime import datetime
from zoneinfo import ZoneInfo

NAME = "MarketTrader"
quote = lambda s: '"' + str(s).replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ").replace("|", "/") + '"'
num = lambda v: "0" if v is None else str(int(v))

BAT = r"""@echo off
rem Downloads the latest prices for the Market Trader addon. Then type /reload in game.
cd /d "%~dp0"
curl -fsSL -o Data.new "{url}addon/Data.lua"
if errorlevel 1 (
  del Data.new 2>nul
  echo Could not download the prices. Check your internet connection and try again.
) else (
  move /y Data.new Data.lua >nul
  echo Prices updated. Type /reload in game.
)
pause
"""


def data_lua(s):
    when = datetime.fromtimestamp(s["updated"], ZoneInfo(s["tz"])).strftime("%a %d %b, %H:%M")
    lines = [f"-- Made automatically. Prices from {when}.", "MarketTrader_Data = {",
             f"ts={s['updated']},house={quote(s['house'])},cut={s['cut']},utc={int(datetime.fromtimestamp(s['updated'], ZoneInfo(s['tz'])).utcoffset().total_seconds())},demo={'true' if s['demo'] else 'false'},", "items={"]
    for i in s["items"]:
        lines.append(f"[{i['id']}]={{{quote(i['name'])},{num(i['min'])},{num(i['typical'])},{num(i['sold24'])},{num(i['qty'])},{quote(i['signal'])},{round(i.get('change72') or 0)}"
                     + (",{" + ",".join(map(str, i["timing"]["curve"])) + "}" if (i.get("timing") or {}).get("curve") else "") + "},")
    for i, price in s["vendor"].items():
        if not any(x["id"] == i for x in s["items"]): lines.append(f"[{i}]={{{quote(s['names'][i])},0,0,0,0,\"Vendor\"}},")
    lines += ["},", "chances={"]
    for c in s["chances"][:150]:
        lines.append(f"{{{quote(c['strat'])},{c['id']},{c['buy']},{c['sell']},{c['units']},{c['profit']},{quote(c['why'])},{quote(c['risk'])}}},")
    return "\n".join(lines + ["},", "}", ""])


def build(source, out, summary, url):
    """out/Data.lua for quick updates and out/MarketTrader.zip for a full install."""
    os.makedirs(out, exist_ok=True)
    data = data_lua(summary)
    with open(os.path.join(out, "Data.lua"), "w", encoding="utf-8") as f: f.write(data)
    with zipfile.ZipFile(os.path.join(out, NAME + ".zip"), "w", zipfile.ZIP_DEFLATED) as z:
        for f in sorted(os.listdir(source)):
            if f != "Data.lua": z.write(os.path.join(source, f), f"{NAME}/{f}")
        z.writestr(f"{NAME}/Data.lua", data)
        if url: z.writestr(f"{NAME}/Update prices.bat", BAT.format(url=url).replace("\n", "\r\n"))
