# Part 4: SQL and management summary

**Data note:** synthetic data from the program team's generator (seed 42). No result describes the real crypto market.

## Tools and run order
SQLite through Python's `sqlite3` (3.35 or later, for `LN`). MySQL Workbench was not used; the SQL is written to be portable but has not been tested on MySQL.

`pip install -r requirements.txt`, then `python run_sql.py`. It runs `schema.sql`, loads the four CSV files, checks row counts and foreign keys, runs `queries.sql` and compares the correlations with Pandas.

## Data preparation
The CSV files in `data/` are the Part 2 exports: cleaned prices, one row per coin-day with a human English post, and one row per English post and coin.

## Schema
`coins` is the parent of the three other tables. Primary keys follow the grain: (symbol, day_no) for daily tables and (post_id, symbol) for posts. Price columns are renamed to `open_price` and so on. Unknown volume is NULL.

## Load checks
```
== Row counts
coins            SQL      8   Pandas      8
prices_daily     SQL   4300   Pandas   4300
daily_sentiment  SQL   4245   Pandas   4245
posts_scored     SQL  28081   Pandas  28081
foreign key violations: 0
```

## Queries and output

### Q01: Five busiest BTC trading days (WHERE, ORDER BY, LIMIT, aliases)
```sql
SELECT trade_date AS day_utc, close_price AS close_usd, volume_usd
FROM prices_daily
WHERE symbol = 'BTC' AND volume_usd IS NOT NULL
ORDER BY volume_usd DESC
LIMIT 5;
```
```
   day_utc    close_usd   volume_usd
2025-11-02 28200.205135 1.004021e+12
2026-01-26 37196.795327 3.859728e+11
2025-03-02 45037.301581 3.375307e+11
2025-04-24 34007.500454 3.113950e+11
2025-10-01 30873.686153 2.952992e+11
```

### Q02: Post sources in the data (DISTINCT)
```sql
SELECT DISTINCT source AS post_source FROM posts_scored ORDER BY post_source;
```
```
post_source
       news
     reddit
   telegram
    twitter
```

### Q03: Posts, bot share and mood by source (GROUP BY)
```sql
-- One row per post and coin, so posts are counted with DISTINCT.
SELECT source,
       COUNT(DISTINCT post_id) AS posts,
       ROUND(AVG(CASE WHEN is_bot = 1 THEN 1.0 ELSE 0.0 END), 3) AS bot_share,
       ROUND(AVG(compound), 3) AS mood_all,
       ROUND(AVG(CASE WHEN is_bot = 0 THEN compound END), 3) AS mood_human
FROM posts_scored
GROUP BY source
ORDER BY posts DESC;
```
```
  source  posts  bot_share  mood_all  mood_human
 twitter  12198      0.137     0.072      -0.027
  reddit   5737      0.012    -0.030      -0.029
telegram   5087      0.306     0.197      -0.036
    news   3429      0.011    -0.018      -0.018
```

### Q04: Coins with at least 400 trusted days (GROUP BY, HAVING)
```sql
SELECT symbol, COUNT(*) AS trusted_days, ROUND(AVG(avg_score), 3) AS mean_mood
FROM daily_sentiment
WHERE n_posts >= 3
GROUP BY symbol
HAVING COUNT(*) >= 400
ORDER BY trusted_days DESC;
```
```
symbol  trusted_days  mean_mood
   BTC           545     -0.006
   ETH           536     -0.044
   SOL           473     -0.024
  DOGE           465     -0.031
   XRP           458     -0.033
```

### Q05: Mood by coin category (INNER JOIN)
```sql
SELECT c.category, COUNT(*) AS coin_days, ROUND(AVG(s.avg_score), 3) AS mean_mood
FROM daily_sentiment AS s
INNER JOIN coins AS c ON c.symbol = s.symbol
WHERE s.n_posts >= 3
GROUP BY c.category
ORDER BY mean_mood DESC;
```
```
category  coin_days  mean_mood
  Oracle        257     -0.026
  Layer1       1866     -0.028
Exchange        342     -0.028
    Meme        465     -0.031
Payments        458     -0.033
```
**Why INNER JOIN:** I want only sentiment rows that have a category. A LEFT JOIN from coins would matter only if I needed to list coins with no sentiment, and every coin has some.

### Q06: Price days with and without sentiment (LEFT JOIN)
```sql
SELECT p.symbol,
       COUNT(*) AS price_days,
       SUM(CASE WHEN s.symbol IS NULL THEN 1 ELSE 0 END) AS no_human_post,
       SUM(CASE WHEN s.n_posts >= 3 THEN 1 ELSE 0 END) AS trusted_days
FROM prices_daily AS p
LEFT JOIN daily_sentiment AS s ON s.symbol = p.symbol AND s.day_no = p.day_no
GROUP BY p.symbol
ORDER BY p.symbol;
```
```
symbol  price_days  no_human_post  trusted_days
   ADA         535             31           306
   BNB         537             23           338
   BTC         538              0           537
  DOGE         538              8           460
   ETH         538              0           528
  LINK         537             40           251
   SOL         535              7           463
   XRP         542             10           454
```
**Why LEFT JOIN:** every price day must be kept, including days with no human post. An INNER JOIN would silently drop exactly the days being counted.

### Q07: Ten worst one-day falls (CTE, LAG, consecutive-day guard)
```sql
WITH steps AS (
    SELECT symbol, trade_date, day_no, close_price,
           LAG(close_price) OVER (PARTITION BY symbol ORDER BY day_no) AS prev_close,
           LAG(day_no) OVER (PARTITION BY symbol ORDER BY day_no) AS prev_day_no
    FROM prices_daily
)
SELECT symbol, trade_date, ROUND(LN(close_price / prev_close), 4) AS log_return
FROM steps
WHERE day_no = prev_day_no + 1
ORDER BY LN(close_price / prev_close)
LIMIT 10;
```
```
symbol trade_date  log_return
  DOGE 2025-11-16     -0.2070
  DOGE 2025-11-02     -0.2033
   XRP 2025-11-02     -0.1643
  DOGE 2025-10-29     -0.1584
  LINK 2026-05-20     -0.1565
   XRP 2025-10-31     -0.1431
   XRP 2025-11-03     -0.1414
   ADA 2025-11-01     -0.1396
  DOGE 2026-04-09     -0.1389
  DOGE 2026-06-26     -0.1332
```
`day_no = prev_day_no + 1` stops a gap from being read as a one-day fall.

### Q08: BTC sentiment with a 7-row moving average around the sell-off (CTE, AVG OVER)
```sql
-- days_spanned shows that the seven rows really cover seven calendar days.
WITH smooth AS (
    SELECT trade_date, day_no, avg_score,
           AVG(avg_score) OVER (ORDER BY day_no ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) AS mood_7d,
           day_no - MIN(day_no) OVER (ORDER BY day_no ROWS BETWEEN 6 PRECEDING AND CURRENT ROW) + 1 AS days_spanned
    FROM daily_sentiment
    WHERE symbol = 'BTC'
)
SELECT trade_date, ROUND(avg_score, 3) AS mood, ROUND(mood_7d, 3) AS mood_7d, days_spanned
FROM smooth
WHERE trade_date BETWEEN '2025-10-25' AND '2025-11-12'
ORDER BY day_no;
```
```
trade_date   mood  mood_7d  days_spanned
2025-10-25 -0.242   -0.037             7
2025-10-26 -0.239   -0.085             7
2025-10-27  0.021   -0.118             7
2025-10-28 -0.166   -0.158             7
2025-10-29 -0.144   -0.173             7
2025-10-30 -0.036   -0.138             7
2025-10-31 -0.333   -0.163             7
2025-11-01 -0.357   -0.179             7
2025-11-02 -0.359   -0.196             7
2025-11-03 -0.169   -0.224             7
2025-11-04 -0.119   -0.217             7
2025-11-05  0.144   -0.176             7
2025-11-06  0.068   -0.161             7
2025-11-07  0.103   -0.099             7
2025-11-08 -0.030   -0.052             7
2025-11-09  0.163    0.023             7
2025-11-10  0.183    0.073             7
2025-11-11  0.096    0.104             7
2025-11-12  0.271    0.122             7
```

### Q09: Two most positive trusted days per coin (CTE, ROW_NUMBER)
```sql
WITH ordered AS (
    SELECT symbol, trade_date, n_posts, avg_score,
           ROW_NUMBER() OVER (PARTITION BY symbol ORDER BY avg_score DESC, trade_date) AS place
    FROM daily_sentiment
    WHERE n_posts >= 3
)
SELECT symbol, place, trade_date, n_posts, ROUND(avg_score, 3) AS mood
FROM ordered
WHERE place <= 2
ORDER BY symbol, place;
```
```
symbol  place trade_date  n_posts  mood
   ADA      1 2025-09-10        4 0.554
   ADA      2 2026-03-26        5 0.538
   BNB      1 2026-06-18        3 0.550
   BNB      2 2025-05-24        3 0.532
   BTC      1 2026-01-04       12 0.473
   BTC      2 2026-03-27        6 0.461
  DOGE      1 2026-06-02        4 0.609
  DOGE      2 2025-07-02        4 0.555
   ETH      1 2025-09-15        7 0.555
   ETH      2 2026-06-02       10 0.476
  LINK      1 2025-01-24        3 0.628
  LINK      2 2025-11-14        3 0.589
   SOL      1 2025-12-29        3 0.607
   SOL      2 2026-05-10        3 0.542
   XRP      1 2025-11-11        3 0.557
   XRP      2 2025-01-15        3 0.548
```

### Q10: CENTRAL QUERY. Next-day return by sentiment quintile (CTE, NTILE)
```sql
WITH coin_day AS (
    SELECT s.symbol, s.day_no, s.avg_score AS mood,
           LN(t.close_price / p.close_price) AS ret_next
    FROM daily_sentiment AS s
    INNER JOIN prices_daily AS p ON p.symbol = s.symbol AND p.day_no = s.day_no
    INNER JOIN prices_daily AS t ON t.symbol = s.symbol AND t.day_no = s.day_no + 1
    WHERE s.n_posts >= 3
),
cut AS (
    SELECT mood, ret_next, NTILE(5) OVER (ORDER BY mood, symbol, day_no) AS quintile
    FROM coin_day
)
SELECT quintile,
       COUNT(*) AS days,
       ROUND(AVG(mood), 3) AS mean_mood,
       ROUND(AVG(ret_next) * 10000, 1) AS next_ret_bp,
       ROUND(AVG(CASE WHEN ret_next > 0 THEN 1.0 ELSE 0.0 END), 3) AS up_share
FROM cut
GROUP BY quintile
ORDER BY quintile;
```
```
 quintile  days  mean_mood  next_ret_bp  up_share
        1   658     -0.355        -13.0     0.486
        2   657     -0.158        -40.1     0.440
        3   657     -0.026         -8.2     0.490
        4   657      0.103         42.1     0.562
        5   657      0.295         21.2     0.530
```
**Reading:** next-day returns are not in order across quintiles (quintile 2 is the worst, quintile 4 the best), so there is no clean ladder from gloomy to cheerful. Part 3 had 3,237 rows because its modelling rows also need today's return; this query needs only tomorrow's (3,286). `NTILE` also splits ties by symbol and day, unlike `pd.qcut`.

### Q11: Correlation ingredients (x = mood today, y = return)
```sql
WITH pairs AS (
    SELECT 'next day' AS horizon, s.avg_score AS x, LN(t.close_price / p.close_price) AS y
    FROM daily_sentiment AS s
    INNER JOIN prices_daily AS p ON p.symbol = s.symbol AND p.day_no = s.day_no
    INNER JOIN prices_daily AS t ON t.symbol = s.symbol AND t.day_no = s.day_no + 1
    WHERE s.n_posts >= 3
    UNION ALL
    SELECT 'same day' AS horizon, s.avg_score AS x, LN(p.close_price / y.close_price) AS y
    FROM daily_sentiment AS s
    INNER JOIN prices_daily AS p ON p.symbol = s.symbol AND p.day_no = s.day_no
    INNER JOIN prices_daily AS y ON y.symbol = s.symbol AND y.day_no = s.day_no - 1
    WHERE s.n_posts >= 3
)
SELECT horizon, COUNT(*) AS n, AVG(x) AS avg_x, AVG(y) AS avg_y,
       AVG(x * y) AS avg_xy, AVG(x * x) AS avg_xx, AVG(y * y) AS avg_yy
FROM pairs
GROUP BY horizon
ORDER BY horizon;
```
```
 horizon    n     avg_x     avg_y   avg_xy   avg_xx   avg_yy
next day 3286 -0.028238  0.000042 0.000373 0.054174 0.001140
same day 3283 -0.027952 -0.000259 0.002015 0.054131 0.001293
```
**Reading:** combined in Python as (E[xy] - E[x]E[y]) / sqrt((E[x²] - E[x]²)(E[y²] - E[y]²)), these give 0.048 for the next day and 0.242 for the same day.

### Q12: Bot impact per coin (human-only vs all posts)
```sql
SELECT symbol,
       ROUND(AVG(avg_score), 3) AS mood_human,
       ROUND(AVG(avg_score_all), 3) AS mood_all,
       ROUND(AVG(avg_score_all - avg_score), 3) AS bot_lift
FROM daily_sentiment
GROUP BY symbol
ORDER BY bot_lift DESC;
```
```
symbol  mood_human  mood_all  bot_lift
  DOGE      -0.029     0.092     0.122
   ADA      -0.047     0.015     0.062
   SOL      -0.024     0.020     0.044
   BNB      -0.024    -0.023     0.001
   BTC      -0.006    -0.006     0.000
  LINK      -0.016    -0.016    -0.000
   XRP      -0.037    -0.037    -0.000
   ETH      -0.045    -0.046    -0.001
```
**Reading:** bots lift apparent mood mainly for DOGE, ADA and SOL.

### Q13: Early and late human posts on up days and down days
```sql
WITH halves AS (
    SELECT symbol, post_date,
           AVG(CASE WHEN post_hour < 12 THEN compound END) AS early_mood,
           AVG(CASE WHEN post_hour >= 12 THEN compound END) AS late_mood
    FROM posts_scored
    WHERE is_bot = 0
    GROUP BY symbol, post_date
    HAVING COUNT(*) >= 3
),
moves AS (
    SELECT p.symbol, p.trade_date,
           CASE WHEN p.close_price > y.close_price THEN 'up' ELSE 'down or flat' END AS direction
    FROM prices_daily AS p
    INNER JOIN prices_daily AS y ON y.symbol = p.symbol AND y.day_no = p.day_no - 1
)
SELECT m.direction, COUNT(*) AS coin_days,
       ROUND(AVG(h.early_mood), 3) AS early_mood,
       ROUND(AVG(h.late_mood), 3) AS late_mood
FROM halves AS h
INNER JOIN moves AS m ON m.symbol = h.symbol AND m.trade_date = h.post_date
GROUP BY m.direction
ORDER BY m.direction;
```
```
   direction  coin_days  early_mood  late_mood
down or flat       1622      -0.036     -0.099
          up       1661      -0.017      0.040
```
**Reading:** late posts separate up days (0.040) from down days (-0.099) far more than early posts do, which fits mood reacting to the day's move.

## Cross-check
```
next day: SQL r=0.047923 (n=3286)  Pandas r=0.047923 (n=3286)
same day: SQL r=0.241682 (n=3283)  Pandas r=0.241682 (n=3283)
```
Row counts and correlations agree (same log-return definition, consecutive days only). They also match Part 3.

## Summary for management
**Does mood lead price or lag it?** Mostly it lags. People sound happier or gloomier after and while prices move. The link between today's mood and today's price change is modest but clear (correlation 0.24). The link with tomorrow's change is very weak (0.05): knowing today's mood explains well under 1% of how prices move tomorrow. Grouping days from gloomiest to most cheerful does not give a steady pattern in next-day returns.

**Biggest data-quality caveat.** Automated-looking accounts post very positive messages, mainly about DOGE, ADA and SOL. Including them makes the mood look better than ordinary users feel. Our rule for spotting them uses only account age and follower count, so it will make mistakes.

**Limits.** The data is simulated, so nothing here describes the real market. Each coin has at most about 540 days, coins tend to move together, and we tried many time shifts and settings, which raises the chance of a lucky result.

**Recommendation.** Do not use this mood score to make trading decisions. Treat it as a description of how people are reacting. If the desk wants to test for an early signal, fix the method in advance and try it once on new data with exact times for both posts and prices.
