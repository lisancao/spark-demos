# Animation: the same local work on Spark 3.5 and on Spark 4.3

**Claim.** On one machine, the everyday local loop (a test suite, pandas in and out, starting a script) got 5x to 8x faster between Spark 3.5 and 4.3, from the Arrow default in 4.2, single-task execution and the reusable local Connect server in 4.3. From the post "Spark on One Machine, Before and After Project Feather".

**Numbers.** All bars are `data.json`, copied from demo 21 results (summary.json and the raw jsonl), labelled measured on screen.

**Backend:** hf. **Themes:** ide. **Formats:** square, portrait, landscape. **Camera cut:** no.

## Beats

| beat | start | what moves | on-screen text | VO (draft) | why this beat |
|---|---|---|---|---|---|
| `open` | 0.0 | title, three empty rows with their names | Same desktop, same work: Spark 3.5 against Spark 4.3, set up for one machine. | Same desktop, same work: Spark 3.5 against Spark 4.3, set up for one machine. | sets up the comparison at frame 0 |
| `suite` | 7.0 | row 1: 3.5 bar grows, then the 4.3 bar, then "5.5x faster" | A test suite of 200 tiny DataFrames drops from 35 seconds to 6. | A test suite of two hundred tiny DataFrames drops from thirty five seconds to six. | the number people feel most |
| `pandas` | 14.5 | row 2 grows the same way, "8.3x faster" | Moving 200,000 rows to Spark and back to pandas drops from 2.4 seconds to 0.3. | Moving two hundred thousand rows to Spark and back to pandas drops from two point four seconds to point three. | the Arrow default |
| `fresh` | 22.5 | row 3 grows, "6.4x faster" | A new Python process gets its first answer in half a second, not three and a half. | A new Python process gets its first answer in half a second, not three and a half. | the JVM start, paid once |
| `close` | 30.5 | all three rows in focus, the "how" line under each fades in | None of this needs a cluster; it is Spark treating a laptop as a laptop. | None of this needs a cluster; it's Spark treating a laptop as a laptop. | ties the three to one idea |

## What has to be readable

Every caption, the three row names, every bar value with its unit, the three ratios, the three "how" lines and the measured note, in every format.
