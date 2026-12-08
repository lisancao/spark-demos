# Animation: a small query runs as one task, with no shuffles

**Claim.** Spark plans a small query like a big one: a distinct, a group by and an order by over 1,000 rows gets three shuffles and four stages. Spark 4.3's single-task execution (Project Feather, SPARK-57851, opt-in) runs it as one task with no shuffles; measured, the query and a test suite of tiny DataFrames both get much faster. From the post "Spark on One Machine, Before and After Project Feather".

**Numbers.** Stage and shuffle motion is schematic. Bars are `data.json`, copied from demo 21 `results/summary.json` (warm and suite, Java 17), labelled measured on screen.

**Backend:** hf. **Themes:** ide. **Formats:** square, portrait, landscape. **Camera cut:** no.

## Beats

| beat | start | what moves | on-screen text | VO (draft) | why this beat |
|---|---|---|---|---|---|
| `open` | 0.0 | title, four stage boxes with shuffle-file boxes between them, caption | This query reads 1,000 rows, and Spark still plans four stages and three shuffles. | This query reads a thousand rows, and Spark still plans four stages and three shuffles. | the problem, readable at frame 0 |
| `stages` | 6.5 | rows move stage to stage, stopping in each shuffle-file box | Each shuffle writes files to disk, and the next stage waits for all of them. | Each shuffle writes files to disk, and the next stage waits for all of them. | the cost Feather removes |
| `onetask` | 14.5 | shuffle boxes fade, stages slide together into one task box, rows flow straight through | In Spark 4.3, single-task execution runs the whole query as one task, with no shuffles. | In Spark 4.3, single task execution runs the whole query as one task, with no shuffles. | the change itself |
| `query` | 22.5 | stages fade; three bars grow (3.5, 4.3, 4.3 single task) | Measured on this query, it drops from 92 ms to 50 ms. | Measured on this query, it drops from ninety two milliseconds to fifty. | turns the picture into a result |
| `suite` | 30.5 | bars swap to the test suite (34.9 s, 13.2 s, 6.4 s) | A test suite of 200 tiny DataFrames goes from 35 seconds on Spark 3.5 to 6. | A test suite of two hundred tiny DataFrames goes from thirty five seconds on Spark 3.5 to six. | the number people feel |

## What has to be readable

Every caption, the stage and task labels, "shuffle files", every bar label and value, and both notes (schematic, measured), in every format.
