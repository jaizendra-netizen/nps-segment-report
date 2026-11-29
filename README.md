# nps-segment-report

Ruby command line tool and library. Give it a CSV of survey responses with a segment label and a 0 to 10 score. It counts promoters, passives and detractors overall and per segment, works out the score for each, hides segments with too few responses, and names the best and the worst segment shown.

Part of the [OneGTMLab](https://www.onegtmlab.dev) free GTM tools. Background on the idea: [HubSpot](https://www.onegtmlab.dev/tool-directory/crm/hubspot).

## Install

```
gem install nps-segment-report
```

## Use

CSV columns: respondent_id, segment, score. The segment is a label from your own data. It is trimmed and compared ignoring upper and lower case, and the first spelling seen is shown. The score is a whole number from 0 to 10 that you collected. The definition is fixed: promoters score 9 or 10, passives 7 or 8, detractors 0 to 6. The score is the promoter share minus the detractor share, in percentage points, from -100.0 to 100.0. It is worked from the exact counts and then rounded half up to 1 decimal, so it can differ by 0.1 from the difference of the two rounded shares printed beside it (46.7 minus 33.3 is 13.4, the score is 13.3). Shares are rounded half up to 1 decimal. Segments are sorted by score, highest first, then by name. Segments with fewer responses than --min-responses (a whole number of 1 or more, default 1, set by you) are hidden and the number hidden is printed; the best and the worst segment are taken from the segments shown, and a tie is printed as a tie. The tool reads no survey platform and does not say what a score means for a segment; small segments swing a lot, which is what --min-responses is for. A respondent_id that appears twice (ignoring case) is an error. A missing file, a missing column, a score that is not a whole number from 0 to 10 or an empty segment (the row is named), a bad --min-responses, an unknown option or a CSV with no rows stops the run with an error and a non-zero exit code.

```
$ ruby bin/nps-segment-report sample.csv --min-responses 3
responses: 15

overall      count   share
promoters        7   46.7%
passives         3   20.0%
detractors       5   33.3%
score: 13.3

segment   responses promoters passives detractors   score
Segment B         5         3        1          1    40.0
Segment A         4         2        1          1    25.0
Segment C         4         1        1          2   -25.0

segments hidden (fewer than 3 responses): 1
best segment: Segment B (40.0)
worst segment: Segment C (-25.0)
```

## Test

```
ruby test/run.rb
```

Offline, no network calls, no dependencies beyond the language runtime. MIT licensed.
