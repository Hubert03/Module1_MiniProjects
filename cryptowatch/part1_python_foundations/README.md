# Part 1: Python foundations

**Data note:** all data is synthetic, produced by the program team's seeded generator (seed 42). No result describes the real crypto market.

## Run
`pip install -r requirements.txt`, then open `part1_foundations.ipynb` (Jupyter or Colab, with `data/` beside it) and use *Restart and run all*. Written interpretations are in the notebook's Markdown cells.

## Rules and thresholds
| Rule | Threshold or choice | Result |
|---|---|---:|
| Price duplicates (symbol, date) | keep last in file order | 30 removed |
| Unit error | close over 20x from median; rescale by 100/1000 into 0.3x-3x, else drop | 7 rescaled, 0 dropped |
| High below low | swap | 8 |
| Stale price | zero volume or unchanged close | 11 dropped |
| Blank volume (raw rows) | kept as unknown | 34 |
| Clean price rows | from 4,341 | 4,300 |
| Exact duplicate post_id | keep first | 501 removed |
| Near duplicate | same normalised text and coins, within 15 min of any earlier post | 977 removed |
| Blank timestamp | kept, excluded from daily work | 12 |
| Blank engagement | unknown | 1,007 |
| Clean posts | from 33,904 | 32,426 |
| Bot-like | age < 60 days and followers < 150 | 3,748 (11.6%) |
| Language | score only `en` (blank is not `en`) | 27,568 |

No parse failures occurred in any field.

## Results
- Days (of 546) with a valid price for all eight coins: 480. The longest gap is 5 days (ADA, DOGE).
- 17 slang and emoji entries raised English lexicon coverage from 54.0% to 70.7%.
- Extended labels: 10,662 positive, 8,791 neutral, 8,115 negative (bot-like posts included).
- The five most repeated bot-like texts all promote DOGE.

## Design decisions
One notebook, core Python after `read_csv`; cleaning order is duplicates, units, high/low, stale. The lexicon is extended by hand from the most frequent tokens in unscored posts.
