"""Reads auction house snapshots from Blizzard's official Battle.net API. Standard library only."""
import base64, calendar, email.utils, gzip, json, time, urllib.error, urllib.parse, urllib.request

AGENT = "wow-alchemy-tracker/1.0"


class ApiError(RuntimeError):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


def request(url, data=None, headers=None, tries=4, timeout=120, opener=urllib.request.urlopen, sleep=time.sleep):
    """GET/POST with retries on temporary failures. Returns (json, headers)."""
    h = {"User-Agent": AGENT, "Accept-Encoding": "gzip", **(headers or {})}
    last = None
    for attempt in range(tries):
        if attempt:
            sleep(3 * 2 ** (attempt - 1))
        try:
            with opener(urllib.request.Request(url, data=data, headers=h), timeout=timeout) as r:
                body = r.read()
                if r.headers.get("Content-Encoding") == "gzip":
                    body = gzip.decompress(body)
                return json.loads(body), r.headers
        except urllib.error.HTTPError as e:
            last = ApiError(e.code, f"HTTP {e.code} from {url.split('?')[0]}")
            if e.code not in (408, 429, 500, 502, 503, 504):
                raise last
        except (urllib.error.URLError, TimeoutError, ConnectionError, EOFError, ValueError) as e:
            last = ApiError(0, f"Could not read {url.split('?')[0]}: {e}")
    raise last


def http_time(headers):
    try:
        return calendar.timegm(time.strptime(headers.get("Last-Modified"), "%a, %d %b %Y %H:%M:%S %Z"))
    except (TypeError, ValueError):
        return None


class Blizzard:
    def __init__(self, client_id, client_secret, region):
        self.region = region
        auth = base64.b64encode(f"{client_id}:{client_secret}".encode()).decode()
        try:
            token, _ = request("https://oauth.battle.net/token", data=b"grant_type=client_credentials",
                               headers={"Authorization": "Basic " + auth})
        except ApiError as e:
            if e.status in (400, 401, 403):
                raise ApiError(e.status, "Blizzard rejected the API keys. Check BNET_CLIENT_ID and "
                                         "BNET_CLIENT_SECRET in your GitHub repository secrets.")
            raise
        self.token = token["access_token"]

    def get(self, path, allow_404=False, since=0, kind="dynamic"):
        q = urllib.parse.urlencode({"namespace": f"{kind}-forever-{self.region}", "locale": "en_GB"})
        try:
            return request(f"https://{self.region}.api.blizzard.com{path}?{q}",
                           headers={"Authorization": "Bearer " + self.token, **({"If-Modified-Since": email.utils.formatdate(since, usegmt=True)} if since else {})})
        except ApiError as e:
            if e.status == 404 and allow_404:
                return None, {}
            raise

    def item(self, item_id):
        """An item's game data (quality, level, class, binding), or None."""
        data, _ = self.get(f"/data/wow/item/{int(item_id)}", allow_404=True, kind="static")
        return data

    def item_name(self, item_id):
        """An item's name from the game data, or None if Blizzard doesn't know it."""
        data, _ = self.get(f"/data/wow/item/{int(item_id)}", allow_404=True, kind="static")
        name = (data or {}).get("name")
        if isinstance(name, dict): name = name.get("en_GB") or name.get("en_US")
        return name or None

    def snapshot(self, ruleset, house, since=0):
        """Returns (time, [raw auctions]), or (since, None) if there is nothing newer than that. Any failure other than 'not there' raises, so that a
        half-read auction house can never look like a wave of sales."""
        base = f"/data/wow/ruleset/{ruleset}/auctions/{house}"
        try: com, ch = self.get(base + "/commodities", allow_404=True, since=since)
        except ApiError as e:
            if e.status == 304: return since, None
            raise
        if since and (http_time(ch) or since + 1) <= since: return since, None
        main, mh = self.get(base, allow_404=True)
        raw = list((com or {}).get("auctions") or []) + list((main or {}).get("auctions") or [])
        if not raw:
            raise ApiError(0, f"Auction house {house} returned no listings")
        ts = http_time(ch) or http_time(mh) or int(time.time()) // 3600 * 3600
        return ts, raw
