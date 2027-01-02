# microCMS, project `roll36`

One API: `app-update`, kind object. Import `app-update.json` when it is made.

- Raise `latest_version` once that version is on sale: older versions show a word that can wait three days.
- Raise `minimum_version` to stop versions below it. A minimum above `latest_version` is taken for a slip and ignored.
- Works from 1.1.0 on; 1.0.x never asks.
- No key, no net or an odd answer: the app opens as usual.

The app reads with a key that may only GET: `Config/Secrets.xcconfig` (never committed), and for store builds the secret
`MICROCMS_API_KEY_ROLL36` of iletai/ios-build-runner.
