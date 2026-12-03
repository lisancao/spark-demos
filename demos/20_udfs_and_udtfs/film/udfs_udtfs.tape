# UDFs and UDTFs in Spark, companion to "An Idiot's Guide to UDFs and UDTFs in Spark".
# Storyboard: storyboard.md.
#   film render demos/20_udfs_and_udtfs/film/udfs_udtfs.tape [--format vertical]
# Needs bin/setup.sh run. Every run is real.
Set TypingSpeed 40ms
Set WaitPattern /❯$/

# Setup, off camera at the start of every clip.
Hide
Type "cd $FILM_DEMO && export VIRTUAL_ENV_DISABLE_PROMPT=1 FILM_RUN_QUIET=1 FILM_RUN_PYTHON=bin/run.sh FILM_RUN_WIDTH=64 && setopt interactivecomments && alias nvim='nvim -u $FILM_KIT/nvim-film.lua'" Enter
Type "[[ -n $FILM_REAL ]] || PROMPT='%F{magenta}❯%f '; clear" Enter
Sleep 1s
Show

# beat: scalar | Step 1: one row in, one value out
Hide
Type "nvim +/'^variants' 01_scalar_udfs.py" Enter
Sleep 2.5s
Type ":noh" Enter
Ctrl+L
Type "zb"
Show
Sleep 5s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 12s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: aggregate | Step 2: many rows in, one value out
Hide
Type "clear" Enter
Type "nvim +/'^@pandas_udf' 02_aggregate_udfs.py" Enter
Sleep 2.5s
Type ":noh" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 11s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: udtf | Step 3: one row in, many rows out
Hide
Type "clear" Enter
Type "nvim +/'^@udtf' 03_udtf_line_items.py" Enter
Sleep 2.5s
Type ":noh" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 11s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: table_arg | Step 4: a table in, a table out
Hide
Type "clear" Enter
Type "nvim +/'^@udtf' 04_udtf_table_arg.py" Enter
Sleep 2.5s
Type ":noh" Enter
Ctrl+L
Type "zt"
Show
Sleep 5s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 12s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: analyze | Step 5: a table whose columns depend on the call
Hide
Type "clear" Enter
Type "nvim +/'^@udtf' 05_udtf_analyze.py" Enter
Sleep 2.5s
Type ":noh" Enter
Ctrl+L
Type "zt"
Show
Sleep 4s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 8s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: scala | The same shapes in Scala
Hide
Type "clear" Enter
Type "nvim +/'object GeoMean' scala/KitchenScala.scala" Enter
Sleep 2.5s
Type ":noh" Enter
Ctrl+L
Type "zt"
Show
Sleep 5s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 10s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: sql | And in SQL
Hide
Type "clear" Enter
Type "nvim sql/udfs.sql" Enter
Sleep 2.5s
Show
Sleep 3s
Type ":Run"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 8s
Hide
Type ":qa!" Enter
Sleep 1s
