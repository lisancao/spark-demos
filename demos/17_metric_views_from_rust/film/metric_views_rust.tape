# One metric view from Rust and Swift, companion to "One Spark Metric View, From Rust and Swift
# into Polars and DuckDB". Storyboard: storyboard.md.
#   film render demos/17_metric_views_from_rust/film/metric_views_rust.tape [--format vertical]
# Needs the compose server up and `cargo build --release`. Every run is real.
Set TypingSpeed 40ms
Set WaitPattern /❯$/

# Setup, off camera at the start of every clip.
Hide
Type "cd $FILM_DEMO && export FILM_RUN_QUIET=1 FILM_RUN_PYTHON=film/run.sh && setopt interactivecomments && alias nvim='nvim -u $FILM_KIT/nvim-film.lua'" Enter
Type "[[ -n $FILM_REAL ]] || PROMPT='%F{magenta}❯%f '; clear" Enter
Sleep 1s
Show

# beat: define | The definition, registered in Spark's catalog
Hide
Type "clear" Enter
Type "nvim +1 metrics/delivery_metrics.yaml" Enter
Sleep 2.5s
Type ":let $FILM_RUN_WIDTH=78" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run 1"
Sleep 400ms
Enter
Wait+Screen@180s /Process exited/
Sleep 16s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: measure | MEASURE() over Spark Connect, into Polars
Hide
Type "clear" Enter
Type "nvim +74 src/main.rs" Enter
Sleep 2.5s
Type ":let $FILM_RUN_WIDTH=74" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run 2"
Sleep 400ms
Enter
Wait+Screen@180s /Process exited/
Sleep 15s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: grain | One grain, sliced and rolled up in Polars
Hide
Type "clear" Enter
Type "nvim +144 src/main.rs" Enter
Sleep 2.5s
Type ":let $FILM_RUN_WIDTH=92" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run 3"
Sleep 400ms
Enter
Wait+Screen@180s /Process exited/
Sleep 16s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: raw | The raw rows, measures written twice
Hide
Type "clear" Enter
Type "nvim +186 src/main.rs" Enter
Sleep 2.5s
Type ":let $FILM_RUN_WIDTH=78" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run 4"
Sleep 400ms
Enter
Wait+Screen@180s /Process exited/
Sleep 14s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: duckdb | DuckDB joins the measures to local data
Hide
Type "clear" Enter
Type "FILM_FORMAT=square FILM_RUN_HEIGHT=15 nvim -u $FILM_KIT/nvim-film.lua +223 src/main.rs" Enter
Sleep 2.5s
Type ":let $FILM_RUN_WIDTH=104" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run 5"
Sleep 400ms
Enter
Wait+Screen@180s /Process exited/
Sleep 13s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: swift | The same view from Swift
Hide
Type "clear" Enter
Type "nvim +7 swift/Sources/MetricViewsSwift/main.swift" Enter
Sleep 2.5s
Type ":let $FILM_RUN_WIDTH=70" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@180s /Process exited/
Sleep 10s
Hide
Type ":qa!" Enter
Sleep 1s
