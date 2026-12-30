-- Q01: Five busiest BTC trading days (WHERE, ORDER BY, LIMIT, aliases)
SELECT trade_date AS day_utc, close_price AS close_usd, volume_usd
FROM prices_daily
WHERE symbol = 'BTC' AND volume_usd IS NOT NULL
ORDER BY volume_usd DESC
LIMIT 5;

-- Q02: Post sources in the data (DISTINCT)
SELECT DISTINCT source AS post_source FROM posts_scored ORDER BY post_source;

-- Q03: Posts, bot share and mood by source (GROUP BY)
-- One row per post and coin, so posts are counted with DISTINCT.
SELECT source,
       COUNT(DISTINCT post_id) AS posts,
       ROUND(AVG(CASE WHEN is_bot = 1 THEN 1.0 ELSE 0.0 END), 3) AS bot_share,
       ROUND(AVG(compound), 3) AS mood_all,
       ROUND(AVG(CASE WHEN is_bot = 0 THEN compound END), 3) AS mood_human
FROM posts_scored
GROUP BY source
ORDER BY posts DESC;

-- Q04: Coins with at least 400 trusted days (GROUP BY, HAVING)
SELECT symbol, COUNT(*) AS trusted_days, ROUND(AVG(avg_score), 3) AS mean_mood
FROM daily_sentiment
WHERE n_posts >= 3
GROUP BY symbol
HAVING COUNT(*) >= 400
ORDER BY trusted_days DESC;

-- Q05: Mood by coin category (INNER JOIN)
SELECT c.category, COUNT(*) AS coin_days, ROUND(AVG(s.avg_score), 3) AS mean_mood
FROM daily_sentiment AS s
INNER JOIN coins AS c ON c.symbol = s.symbol
WHERE s.n_posts >= 3
GROUP BY c.category
ORDER BY mean_mood DESC;

-- Q06: Price days with and without sentiment (LEFT JOIN)
SELECT p.symbol,
       COUNT(*) AS price_days,
       SUM(CASE WHEN s.symbol IS NULL THEN 1 ELSE 0 END) AS no_human_post,
       SUM(CASE WHEN s.n_posts >= 3 THEN 1 ELSE 0 END) AS trusted_days
FROM prices_daily AS p
LEFT JOIN daily_sentiment AS s ON s.symbol = p.symbol AND s.day_no = p.day_no
GROUP BY p.symbol
ORDER BY p.symbol;

-- Q07: Ten worst one-day falls (CTE, LAG, consecutive-day guard)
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

-- Q08: BTC sentiment with a 7-row moving average around the sell-off (CTE, AVG OVER)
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

-- Q09: Two most positive trusted days per coin (CTE, ROW_NUMBER)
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

-- Q10: CENTRAL QUERY. Next-day return by sentiment quintile (CTE, NTILE)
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

-- Q11: Correlation ingredients (x = mood today, y = return)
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

-- Q12: Bot impact per coin (human-only vs all posts)
SELECT symbol,
       ROUND(AVG(avg_score), 3) AS mood_human,
       ROUND(AVG(avg_score_all), 3) AS mood_all,
       ROUND(AVG(avg_score_all - avg_score), 3) AS bot_lift
FROM daily_sentiment
GROUP BY symbol
ORDER BY bot_lift DESC;

-- Q13: Early and late human posts on up days and down days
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
