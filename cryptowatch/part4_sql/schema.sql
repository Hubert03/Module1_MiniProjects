-- Recreates the database from scratch (MySQL 8 and SQLite 3.35+ syntax).
DROP TABLE IF EXISTS posts_scored;
DROP TABLE IF EXISTS daily_sentiment;
DROP TABLE IF EXISTS prices_daily;
DROP TABLE IF EXISTS coins;

CREATE TABLE coins (
    symbol    VARCHAR(10) NOT NULL PRIMARY KEY,
    name      VARCHAR(50) NOT NULL,
    category  VARCHAR(30) NOT NULL
);

CREATE TABLE prices_daily (
    symbol      VARCHAR(10) NOT NULL,
    trade_date  DATE NOT NULL,
    day_no      INTEGER NOT NULL,
    open_price  DOUBLE PRECISION NOT NULL,
    high_price  DOUBLE PRECISION NOT NULL,
    low_price   DOUBLE PRECISION NOT NULL,
    close_price DOUBLE PRECISION NOT NULL,
    volume_usd  DOUBLE PRECISION,              -- unknown volume stays NULL
    PRIMARY KEY (symbol, day_no),
    FOREIGN KEY (symbol) REFERENCES coins(symbol)
);

CREATE TABLE daily_sentiment (
    symbol        VARCHAR(10) NOT NULL,
    trade_date    DATE NOT NULL,
    day_no        INTEGER NOT NULL,
    n_posts       INTEGER NOT NULL,
    avg_score     DOUBLE PRECISION NOT NULL,
    pos_share     DOUBLE PRECISION NOT NULL,
    neg_share     DOUBLE PRECISION NOT NULL,
    n_posts_all   INTEGER NOT NULL,
    avg_score_all DOUBLE PRECISION NOT NULL,
    PRIMARY KEY (symbol, day_no),
    FOREIGN KEY (symbol) REFERENCES coins(symbol)
);

CREATE TABLE posts_scored (
    post_id   VARCHAR(12) NOT NULL,
    symbol    VARCHAR(10) NOT NULL,
    post_date DATE NOT NULL,
    post_hour INTEGER NOT NULL,
    source    VARCHAR(20) NOT NULL,
    is_bot    INTEGER NOT NULL,
    raw_score DOUBLE PRECISION NOT NULL,
    compound  DOUBLE PRECISION NOT NULL,
    label     VARCHAR(10) NOT NULL,
    PRIMARY KEY (post_id, symbol),
    FOREIGN KEY (symbol) REFERENCES coins(symbol)
);
