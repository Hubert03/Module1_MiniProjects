# Part 2: NumPy and Pandas wrangling

**Data note:** synthetic data from the program team's generator (seed 42). No result describes the real crypto market.

## Run
`pip install -r requirements.txt`, open `part2_wrangling.ipynb` with `data/` beside it, and use *Restart and run all*. The four exported tables are written to `tables/`.

## Cleaning rules
| Rule | Result |
|---|---:|
| Symbols: strip, upper-case, remove `-USD`; unify two date formats | |
| Duplicate symbol-day, keep last | 30 |
| Close over 20x from median: rescale by 100/1000 into 0.3x-3x, else drop | 7 rescaled, 0 dropped |
| High below low: swap | 8 |
| Zero volume or close equal to the previous row: drop | 11 |
| Clean price rows (blank volume kept as unknown) | 4,300 |
| Duplicate post_id, keep first | 501 |
| Same text and coins within 15 minutes of an earlier post | 977 |
| Clean posts / bot-like (age < 60, followers < 150) / English | 32,426 / 3,748 / 27,568 |

`1.2K` engagement becomes 1,200 and blank stays unknown. Posts without a timestamp are left out of daily work. Price and post counts are asserted against Part 1.

## Merge design
The 8 x 546 calendar grid is the left table, so missing days stay as NaN rows. Merges are validated and row counts asserted. `daily_sentiment` includes every coin-day with at least one human English post. Market posts form a separate `market_sent` index.

## Sentiment threshold
Trusted means at least 3 human English posts. A higher threshold gives steadier means but loses days: 97.2% of coin-days qualify at 1 post, 77.6% at 3, 51.6% at 5 and 15.1% at 10. The loss is uneven (BTC 99.8%, LINK 47.1%), so thinly discussed coins are under-represented. I keep 3.

## What the numbers show
- Bot-like English posts average a compound score of +0.66 against -0.03 for others, so keeping them would inflate mood. The gap is on Telegram and Twitter.
- Average pairwise return correlation is 0.43 (424 complete days): coins move together, so they are not independent samples.
- 7 return moves have |z| > 4.

## Choices and checks
- Rolling volatility `min_periods`: 5 of 7 and 20 of 30.
- Lag features use trusted sentiment; the 7-day mean needs 4 values.
- z-scores are per coin. Drawdowns use forward-filled prices.
- `vol_regime` uses full-sample thirds, so it is descriptive only and not a forecasting input.
- `ret_next`, `ret_next3` and `up_next` are targets and look forward by design.
- Passed: every shift spans one day; the lag equals the previous day's value; cutting off the future leaves input features unchanged.
