"""Build the SQLite database, load data/, run queries.sql and cross-check with Pandas."""
import re
import sqlite3
import numpy as np
import pandas as pd

TABLES = ["coins", "prices_daily", "daily_sentiment", "posts_scored"]
RENAME = {"open": "open_price", "high": "high_price", "low": "low_price", "close": "close_price"}

con = sqlite3.connect("cryptowatch.db")
con.execute("PRAGMA foreign_keys = OFF")
con.executescript(open("schema.sql").read())
con.execute("PRAGMA foreign_keys = ON")

print("== Row counts")
for name in TABLES:
    frame = pd.read_csv(f"data/{name}.csv").rename(columns=RENAME)
    rows = frame.astype(object).where(frame.notna(), None).values.tolist()
    marks = ",".join("?" * len(frame.columns))
    con.executemany(f"INSERT INTO {name} ({','.join(frame.columns)}) VALUES ({marks})", rows)
    count = con.execute(f"SELECT COUNT(*) FROM {name}").fetchone()[0]
    assert count == len(frame)
    print(f"{name:<16} SQL {count:>6}   Pandas {len(frame):>6}")
con.commit()
violations = con.execute("PRAGMA foreign_key_check").fetchall()
assert not violations
print("foreign key violations:", len(violations))

results = {}
for block in re.split(r"^-- (?=Q\d\d:)", open("queries.sql").read(), flags=re.M)[1:]:
    title, sql = block.split("\n", 1)
    results[title[:3]] = frame = pd.read_sql(sql, con)
    print(f"\n== {title}\n{frame.to_string(index=False)}")

# Pandas cross-check, same definition: ln(close_t / close_{t-1}) on consecutive days only
p = pd.read_csv("data/prices_daily.csv")
s = pd.read_csv("data/daily_sentiment.csv").query("n_posts >= 3")
close = p.set_index(["symbol", "day_no"])["close"]
def close_at(offset):
    index = pd.MultiIndex.from_arrays([s.symbol, s.day_no + offset])
    return close.reindex(index).to_numpy()
returns = {"next day": np.log(close_at(1) / close_at(0)), "same day": np.log(close_at(0) / close_at(-1))}

print("\n== Cross-check")
for row in results["Q11"].itertuples():
    r_sql = (row.avg_xy - row.avg_x * row.avg_y) / np.sqrt(
        (row.avg_xx - row.avg_x**2) * (row.avg_yy - row.avg_y**2))
    ok = ~np.isnan(returns[row.horizon])
    r_pandas = np.corrcoef(s.avg_score.to_numpy()[ok], returns[row.horizon][ok])[0, 1]
    assert row.n == ok.sum() and np.isclose(r_sql, r_pandas)
    print(f"{row.horizon}: SQL r={r_sql:.6f} (n={row.n})  Pandas r={r_pandas:.6f} (n={ok.sum()})")
con.close()
