"""Cleaning and panel building, copied from the Part 2 work so this folder stands alone."""
import re
import numpy as np
import pandas as pd

DATA, START, END = "data", "2025-01-01", "2026-06-30"
SYMBOLS = pd.read_csv(f"{DATA}/coins.csv")["symbol"].tolist()
TOKEN = re.compile(r"[a-z]+(?:'[a-z]+)?|[\U0001F300-\U0001FAFF]")
modifiers = pd.read_csv(f"{DATA}/modifiers.csv").set_index("word")[["type", "factor"]].apply(tuple, axis=1).to_dict()
STARTER = pd.read_csv(f"{DATA}/sentiment_lexicon.csv").set_index("word")["score"].astype(float).to_dict()
EXTENDED = {**STARTER, **{"🚀": 2, "moon": 2, "mooning": 2, "pumping": 2, "wagmi": 2, "lfg": 2, "ath": 2, "hodling": 1,
                "📉": -2, "rekt": -3, "rugged": -3, "capitulation": -3, "liquidated": -2, "dumping": -2,
                "ngmi": -2, "fud": -2, "bagholder": -2}}


def score_text(text, lexicon):
    tokens = TOKEN.findall(text.lower())
    total = 0.0
    for i, token in enumerate(tokens):
        if token not in lexicon:
            continue
        value = lexicon[token]
        if i and modifiers.get(tokens[i-1], ("",))[0] in ("intensifier", "dampener"):
            value *= modifiers[tokens[i-1]][1]
        if any(modifiers.get(t, ("",))[0] == "negator" for t in tokens[max(0, i-2):i]):
            value = -value
        total += value
    return total

def parse_mentions(text):
    parts = (s.strip().lstrip("$").upper() for s in re.split(r"[,;]", text))
    return tuple(sorted(set(parts) & set(SYMBOLS)))


def load_prices():
    raw = pd.read_csv(f"{DATA}/prices_daily.csv")
    p = raw.copy()
    p["symbol"] = p["symbol"].str.strip().str.upper().str.removesuffix("-USD")
    p["date"] = pd.to_datetime(p["date"].str.replace("/", "-"), format="%Y-%m-%d")
    assert p["symbol"].isin(SYMBOLS).all()

    n = len(p)
    p = p.drop_duplicates(["symbol", "date"], keep="last").sort_values(["symbol", "date"]).reset_index(drop=True)
    duplicates = n - len(p)

    median = p.groupby("symbol")["close"].transform("median")
    ratio = p["close"] / median
    bad = (ratio > 20) | (ratio < 1 / 20)
    factors = [1/100, 1/1000, 100, 1000]
    factor = np.select([bad & (ratio * f).between(0.3, 3) for f in factors], factors, default=1.0)
    rescaled, unfixable = int((factor != 1).sum()), bad & (factor == 1)
    ohlc = ["open", "high", "low", "close"]
    p[ohlc] = p[ohlc].mul(factor, axis=0)
    p = p[~unfixable].copy()

    swap = p["high"] < p["low"]
    p.loc[swap, ["high", "low"]] = p.loc[swap, ["low", "high"]].to_numpy()

    stale = (p["volume_usd"] == 0) | (p["close"] == p.groupby("symbol")["close"].shift())
    p = p[~stale].copy()
    assert len(p) == 4300
    return p


def load_posts():
    posts = pd.read_csv(f"{DATA}/posts.csv", dtype=str, keep_default_na=False)
    n = len(posts)
    posts = posts.drop_duplicates("post_id", keep="first").copy()
    exact = n - len(posts)
    posts["source"] = posts["source"].str.strip().str.lower()
    posts["language"] = posts["language"].str.strip().str.lower()
    posts["ts"] = pd.to_datetime(posts["timestamp_utc"].replace("", None), format="mixed", utc=True).dt.tz_localize(None)
    eng = posts["engagement"].str.strip().str.upper()
    posts["engagement"] = (pd.to_numeric(eng.str.removesuffix("K").replace("", None))
                           * np.where(eng.str.endswith("K"), 1000, 1)).round()
    posts["coins"] = posts["coin_mentions"].map(parse_mentions)
    posts["norm"] = posts["text"].str.lower().str.split().str.join(" ")

    posts = posts.sort_values(["ts", "post_id"])
    gap = posts.groupby(["norm", "coins"])["ts"].diff()
    near = gap <= pd.Timedelta(minutes=15)           # a missing timestamp gives False
    posts = posts[~near].copy()
    posts["is_bot"] = (posts["account_age_days"].astype(int) < 60) & (posts["followers"].astype(int) < 150)
    assert len(posts) == 32426
    return posts[(posts["language"] == "en") & posts["ts"].notna()].copy()


def build_panel(prices, english, lexicon=EXTENDED, keep_bots=False, min_posts=3):
    """One row per coin and calendar day with returns, volatility and sentiment."""
    scores = {t: score_text(t, lexicon) for t in english["text"].unique()}
    d = english if keep_bots else english[~english["is_bot"]]
    raw_score = d["text"].map(scores)
    d = d.assign(compound=raw_score / (raw_score.abs() + 3), date=d["ts"].dt.normalize(),
                 early=d["ts"].dt.hour < 12, symbol=d["coins"].map(list)).explode("symbol").dropna(subset=["symbol"])
    keys = ["symbol", "date"]
    daily = d.groupby(keys).agg(n_posts=("post_id", "size"), avg_score=("compound", "mean"))
    daily["sent_early"] = d[d["early"]].groupby(keys)["compound"].mean()
    daily["sent_late"] = d[~d["early"]].groupby(keys)["compound"].mean()
    grid = pd.MultiIndex.from_product([SYMBOLS, pd.date_range(START, END)], names=keys).to_frame(index=False)
    panel = grid.merge(prices, on=keys, how="left", validate="one_to_one")
    panel = panel.merge(daily.reset_index(), on=keys, how="left", validate="one_to_one")
    g = panel.groupby("symbol")
    panel["ret"] = np.log(panel["close"] / g["close"].shift())
    panel["ret_next"] = panel.groupby("symbol")["ret"].shift(-1)
    panel["vol30"] = panel.groupby("symbol")["ret"].transform(lambda s: s.rolling(30, min_periods=20).std())
    panel["n_posts"] = panel["n_posts"].fillna(0).astype(int)
    trusted = panel["n_posts"] >= min_posts
    for col, source in (("sent", "avg_score"), ("early", "sent_early"), ("late", "sent_late")):
        panel[col] = panel[source].where(trusted)
    return panel
