# Oerlikon formations crawler

A scheduled GitHub Action that pulls vehicle-based formations for **every train
through Zürich Oerlikon** from the opentransportdata Formation API, respecting a
**50 requests/minute** limit, and commits the result back to the repo.

## One-time setup

Add your API token as a **repository secret** (never commit it):

1. Repo → **Settings → Secrets and variables → Actions → New repository secret**
2. Name: `OTD_TOKEN`
3. Value: your opentransportdata token (the base64 string, **without** `Bearer `)

## What it does

- Reads the train list from `crawler/trains_oerlikon.csv` (918 SBB services).
- Calls `formations_vehicle_based` for each, for **today** (Europe/Zurich),
  with a rolling-window limiter that never exceeds 50 requests per 60 s
  (~19 min for the full list).
- Writes `crawler/out/trains.json` — the carriage database (same schema as the
  BeaconCarriage app's bundled `trains.json`, so you can drop it straight into
  `Sources/trains.json`).
- Writes `crawler/out/summary.json` — attempted / ok / failed counts. Some
  trains return HTTP 400 ("no formation data" / CUS-vs-FOS mismatch); those are
  expected and just counted as failures.
- Commits the output and uploads it as a build artifact.

## Schedule

Runs daily at `17 5 * * *` UTC (~06:17 Zurich in winter) and can be run manually
from the **Actions** tab (**Run workflow**). Change the cron in
`.github/workflows/formations.yml` to taste.

## Refreshing the train list

`trains_oerlikon.csv` is a fixed snapshot. When the timetable changes, regenerate
it from the Oerlikon departure board (train number = the `name` field, operator
`SBB`) and replace the file.
