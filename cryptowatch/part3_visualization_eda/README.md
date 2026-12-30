# Part 3: visualisation, EDA and business thinking

**Data note:** synthetic data from the program team's generator (seed 42). No result describes the real crypto market.

## Run
`pip install -r requirements.txt`, open `part3_eda.ipynb` with `data/` and `pipeline.py` beside it, and use *Restart and run all*. Charts are saved to `charts/`.

**All interpretations and limitations are in the notebook's Markdown cells.** The sensitivity table and memo are also below.

## Sensitivity
| Variant | Rows | Same day | Lead (next day) | Lead 95% interval |
|---|---:|---:|---:|---|
| Baseline | 3,286 | 0.242 | 0.048 | 0.011 to 0.085 |
| Starter lexicon | 3,286 | 0.222 | 0.049 | 0.014 to 0.087 |
| Bots kept | 3,354 | 0.194 | 0.036 | -0.002 to 0.077 |
| Minimum 1 post | 4,116 | 0.207 | 0.045 | 0.011 to 0.080 |
| Minimum 5 posts | 2,182 | 0.287 | 0.074 | 0.031 to 0.116 |
| Minimum 10 posts | 637 | 0.394 | 0.124 | 0.052 to 0.191 |

The threshold matters most, then bot removal. The same-day link exceeds the lead in every variant. Intervals here come from a later run of the random generator, so the baseline differs slightly from the headline 0.009 to 0.087.

## Business memo
To: head of research. Question: does mood lead price?

Could conclude: in this data mood mainly follows price. Sentiment correlates 0.28 with the previous day's return and 0.24 with the same day's return, but only 0.05 with the next day's (95% interval 0.01 to 0.09). That explains under 1% of next-day variation. Removing bot-like posts matters.

Could not conclude: cause, or a tradable signal. The data is synthetic. Holding today's return fixed, the lead falls to 0.03. Only one of eight coins (BTC) has an interval above zero, each coin has at most about 530 usable days, many lags and settings were tried, and no volatility regime shows a clear effect.

Look-ahead: returns are only taken between consecutive days, sentiment on day t uses only posts dated t, and it is compared with the close-to-close return from t to t+1. Posts run to midnight, so a real system would need a cut-off before the close. Volatility regimes and quintile cut-offs use the whole sample and are descriptive only.

Next step: fix the rule now (3 posts, bots removed, one-day lead) and test it once on new data with intraday timestamps for posts and prices.
