# Spark on one machine, before and after Project Feather. Storyboard: storyboard.md.
#   film render demos/21_spark_on_one_machine/film/local.tape [--format square]
Set TypingSpeed 40ms
Set WaitPattern /❯$/

# Setup, off camera at the start of every clip.
Hide
Type "cd $FILM_DEMO && export ENVS=${ENVS:-$HOME/spark-demos-wt/demo-19/demos/19_engines_on_one_box/envs} FILM_RUN_QUIET=1 FILM_RUN_PYTHON='./run.sh 4.3.0 17' SPARK_LOCAL_IP=127.0.0.1 && setopt interactivecomments && alias nvim='nvim -u $FILM_KIT/nvim-film.lua'" Enter
Type "[[ -n $FILM_REAL ]] || PROMPT='%F{magenta}❯%f '; clear" Enter
Sleep 1s
Show

# beat: plan | One task, no shuffles
Hide
Type "clear" Enter
Type "export FILM_RUN_HEIGHT=14" Enter
Type "nvim +/'^def plan' tour.py" Enter
Sleep 2.5s
Type ":noh" Enter
Type "zt"
Ctrl+L
Show
Sleep 6s
Type ":Run plan"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 8s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: suite | A test suite of tiny DataFrames
Hide
Type "clear" Enter
Type "export FILM_RUN_HEIGHT=12" Enter
Type "nvim +/'^def suite' tour.py" Enter
Sleep 2.5s
Type ":noh" Enter
Type "zt"
Ctrl+L
Show
Sleep 6s
Type ":Run suite"
Sleep 400ms
Enter
Wait+Screen@180s /Process exited/
Sleep 9s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: pipelined | Local repartition on master
Hide
Type "clear" Enter
Type "export FILM_RUN_HEIGHT=10 FILM_RUN_PYTHON='./run.sh master 21'" Enter
Type "nvim +/'^def pipelined' tour.py" Enter
Sleep 2.5s
Type ":noh" Enter
Type "zt"
Ctrl+L
Show
Sleep 5s
Type ":Run pipelined"
Sleep 400ms
Enter
Wait+Screen@120s /Process exited/
Sleep 9s
Hide
Type ":qa!" Enter
Sleep 1s

# beat: reuse | A new Python process, half a second to its answer
Hide
Type "clear" Enter
Type "./run.sh 4.3.0 17 -m pyspark.sql.connect.local_server --stop >/dev/null 2>&1; clear" Enter
Sleep 3s
Show
Type "# Spark 4.3: reuse one local Spark Connect server across runs" Enter
Type "export SPARK_LOCAL_CONNECT_REUSE=1" Enter
Sleep 1s
Type "./run.sh 4.3.0 17 hello.py 2>/dev/null   # first run starts the server" Enter
Wait@60s
Sleep 1s
Type "./run.sh 4.3.0 17 hello.py 2>/dev/null   # a new process reconnects" Enter
Wait@60s
Sleep 1s
Type "./run.sh 4.3.0 17 hello.py 2>/dev/null" Enter
Wait@60s
Sleep 8s
Hide
Type "./run.sh 4.3.0 17 -m pyspark.sql.connect.local_server --stop >/dev/null 2>&1" Enter
Sleep 3s
