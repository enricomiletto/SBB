#!/usr/bin/env python3
"""
Fetch vehicle-based formations for every train passing through Zürich Oerlikon,
from the opentransportdata.swiss Formation API, honouring a 50-requests/minute
rate limit.

Token comes from the OTD_TOKEN environment variable (a GitHub Actions secret) —
never hard-coded. Stdlib only, no pip installs.

Outputs (in OUT_DIR):
  trains.json    carriage database for all trains that returned data
                 (schema matches the BeaconCarriage app's bundled trains.json)
  summary.json   run stats: attempted / ok / failed, with failure codes
"""
import os, sys, re, csv, json, time, urllib.request, urllib.error
from collections import deque
from datetime import datetime
from zoneinfo import ZoneInfo

TOKEN = os.environ.get("OTD_TOKEN")
if not TOKEN:
    sys.exit("OTD_TOKEN is not set. Add it as a GitHub Actions secret and pass it in env.")

EVU        = os.environ.get("EVU", "SBBP")
LIST_FILE  = os.environ.get("TRAIN_LIST", "crawler/trains_oerlikon.csv")
OUT_DIR    = os.environ.get("OUT_DIR", "crawler/out")
BASE       = "https://api.opentransportdata.swiss/formation/v2/formations_vehicle_based"

RATE_MAX    = 50      # max requests ...
RATE_WINDOW = 60.0    # ... per this many seconds
MARGIN      = 1.0     # safety padding (s) so we stay comfortably under the limit

op_date = datetime.now(ZoneInfo("Europe/Zurich")).strftime("%Y-%m-%d")

# --- rolling-window rate limiter: never more than RATE_MAX in any RATE_WINDOW ---
_req_times: deque[float] = deque()
def throttle():
    now = time.monotonic()
    while _req_times and now - _req_times[0] > RATE_WINDOW:
        _req_times.popleft()
    if len(_req_times) >= RATE_MAX:
        wait = RATE_WINDOW - (now - _req_times[0]) + MARGIN
        if wait > 0:
            time.sleep(wait)
    _req_times.append(time.monotonic())

def fetch(train: str):
    url = f"{BASE}?evu={EVU}&operationDate={op_date}&trainNumber={train}"
    req = urllib.request.Request(url, headers={
        "Authorization": f"Bearer {TOKEN}", "Accept": "application/json"})
    throttle()
    try:
        with urllib.request.urlopen(req, timeout=45) as r:
            return r.status, json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        body = e.read().decode("utf-8", "replace")
        if e.code == 429:            # rate-limited: back off a full window and let caller continue
            time.sleep(RATE_WINDOW)
        return e.code, {"error": body[:200]}
    except Exception as e:
        return 0, {"error": str(e)[:200]}

def main():
    trains = list(csv.DictReader(open(LIST_FILE, encoding="utf-8")))
    carriages = []
    summary = {"operationDate": op_date, "evu": EVU,
               "attempted": 0, "ok": 0, "failed": 0, "failures": {}}

    for i, row in enumerate(trains, 1):
        t = (row.get("train_number") or "").strip()
        if not t:
            continue
        summary["attempted"] += 1
        code, data = fetch(t)
        if code == 200 and "formations" in data:
            summary["ok"] += 1
            for form in data.get("formations", []):
                for v in form.get("formationVehicles", []):
                    vi = v.get("vehicleIdentifier") or {}
                    evn = vi.get("evn") or vi.get("parentEvn") or ""
                    carriages.append({
                        "evnDigits": re.sub(r"\D", "", evn),
                        "evn": evn,
                        "type": vi.get("typeCodeName", ""),
                        "position": v.get("position"),
                        "train": int(t),
                        "line": row.get("line", ""),
                        "destination": row.get("destination", ""),
                    })
        else:
            summary["failed"] += 1
            k = str(code)
            summary["failures"][k] = summary["failures"].get(k, 0) + 1
        if i % 50 == 0:
            print(f"  {i}/{len(trains)} done  (ok={summary['ok']} failed={summary['failed']})",
                  flush=True)

    os.makedirs(OUT_DIR, exist_ok=True)
    db = {"meta": {"source": f"Zürich Oerlikon formations {op_date} ({EVU})",
                   "operationDate": op_date,
                   "trains_ok": summary["ok"], "carriages": len(carriages)},
          "carriages": carriages}
    with open(os.path.join(OUT_DIR, "trains.json"), "w", encoding="utf-8") as f:
        json.dump(db, f, ensure_ascii=False, indent=0)
    with open(os.path.join(OUT_DIR, "summary.json"), "w", encoding="utf-8") as f:
        json.dump(summary, f, ensure_ascii=False, indent=2)
    print(json.dumps(summary, indent=2))

if __name__ == "__main__":
    main()
