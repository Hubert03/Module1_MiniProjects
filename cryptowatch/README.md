# CryptoWatch
Synthetic data from the program team's seeded generator. Not real market history and not investment advice.

- [Part 1: Python foundations](part1_python_foundations/)
- [Part 2: NumPy and Pandas](part2_numpy_pandas/)
- [Part 3: visualisation and EDA](part3_visualization_eda/)
- [Part 4: SQL and management summary](part4_sql/)

## Stretch note: from snapshot to live data (not implemented)
- **Sources:** a free public exchange candle endpoint would map time, open, high, low, close and volume to `date`, `open`, `high`, `low`, `close` and `volume_usd` (converting coin volume to USD if needed). News RSS titles and publish times would map to `text` and `timestamp_utc`, with `source` set to `news`.
- **New problems:** rate limits, outages, unfinished current-day candles, different day boundaries, mixed time zones and repeated headlines.
- **Re-check first:** the definition of a day, the stale-price and unit rules, and duplicate detection.
- **Before acting:** re-validate on live data, because the lexicon and thresholds were chosen on simulated posts.
