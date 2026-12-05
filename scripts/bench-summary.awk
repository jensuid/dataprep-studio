# TASK-P6-001-BENCH — median / p95 per operation within a scenario.
#
# Input: raw DataEngineBench output (one process per scenario repeat). Grouping
# is by "scenario/op", not by scenario alone: a suite scenario emits many
# different RESULT names, so a per-scenario median would mix operations with
# different costs and is meaningless.
/^=== SCENARIO / { scenario = $3; next }
/^RESULT / {
  key = scenario "/" $2
  time = ""; fd = ""; rss = ""
  for (i = 3; i <= NF; i++) {
    if ($i ~ /^time_s=/)                  { sub(/^time_s=/, "", $i);           time = $i }
    else if ($i ~ /^footprint_delta_mb=/) { sub(/^footprint_delta_mb=/, "", $i); fd = $i }
    else if ($i ~ /^peak_rss_mb=/)        { sub(/^peak_rss_mb=/, "", $i);      rss = $i }
  }
  n[key]++
  t[key, n[key]] = time + 0
  d[key, n[key]] = fd + 0
  r[key, n[key]] = rss + 0
}
END {
  printf "%-58s %5s %10s %10s %12s %12s %12s\n", "scenario/op", "runs", "t_med", "t_p95", "dfoot_med", "dfoot_p95", "rss_med"
  for (key in n) {
    m = n[key]
    # insertion sort by time, keeping delta/rss aligned
    for (i = 2; i <= m; i++) {
      tv = t[key, i]; dv = d[key, i]; rv = r[key, i]
      for (j = i - 1; j >= 1 && t[key, j] > tv; j--) {
        t[key, j+1] = t[key, j]; d[key, j+1] = d[key, j]; r[key, j+1] = r[key, j]
      }
      t[key, j+1] = tv; d[key, j+1] = dv; r[key, j+1] = rv
    }
    med = int((m + 1) / 2)
    printf "%-58s %5d %10.3f %10.3f %12.1f %12.1f %12.1f\n",
      key, m, t[key, med], t[key, m], d[key, med], d[key, m], r[key, med]
  }
}
