# Criterion の「確かめること」(docs/魅せるプレイ動画の依頼.md 5 章)。trshow audit がリプレイを巻き戻しなしで流して数える。
# ボスの撃破と戦いの長さ・強化と LIMIT BREAK の回数・ECHO が弾を受けた・Quanta・画面の端や壁への張り付き・残機・無敵

array set ::au {frames 0 edge 0 wall 0 lb 0 minlives 99 invul 0 echo 0}
set ::au_cur 0; array set ::au_q {}
set ::au_prev {0 0 0 0 0 0}; set ::au_lb 0; set ::au_bs 0; set ::au_fight0 0; set ::au_edge_run 0; set ::au_wall_run 0
set ::au_bosses {}; set ::au_take {}; set ::au_kills {}
proc audit_frame {} {
    if {$::phase < 3} return
    set t [machine_info time]
    incr ::au(frames)
    if {$::au(frames) == 1} { set ::au(lives0) $::lives }
    if {$::lives < $::au(minlives)} { set ::au(minlives) $::lives }
    if {[rd8 [sym g_dbg_invul]]} { incr ::au(invul) }
    # 強化: 段階が上がったら取った
    set cur [list $::gthr $::gecho $::gaeg $::gdrop $::gsplit $::gray]
    foreach n {THRUST ECHO AEGIS DROP SPLIT RAY} a $::au_prev b $cur { if {$b > $a} { lappend ::au_take "$n@[format %.0f $t]" } }
    set ::au_prev $cur
    # ECHO が敵弾を受けた(第 2 バンクの got[0..3])
    binary scan [rdphys [psym bank got] 4] cu4 gg
    if {[lindex $gg 0] + [lindex $gg 1] + [lindex $gg 2] + [lindex $gg 3] > 0 && $::gecho} { incr ::au(echo) }
    # Quanta を拾った(カーソルが 1 つ進んだ)。面ごとに数える
    set st [stage_of $::sec]
    if {$::gcur == (($::au_cur + 1) & 7) && $::garm} { incr ::au_q($st) }
    set ::au_cur $::gcur
    # LIMIT BREAK: g_lb が 0 から立った
    set lb [rd8 [sym g_lb]]
    if {$lb && !$::au_lb} { incr ::au(lb); lappend ::au_take "LB@[format %.0f $t](sec$::sec)" }
    set ::au_lb $lb
    # ボス: 戦い(2)の始まりと、倒れた(3)・去った(4)
    if {$::bs != $::au_bs} {
        if {$::bs == 2} { set ::au_fight0 $t }
        if {$::au_bs == 2 && ($::bs == 3 || $::bs == 4)} {
            set kill [expr {$::bs == 3 || $::bhp == 0}]
            set how [expr {$kill ? "KILL" : "LEFT(hp=$::bhp)"}]
            set tag [expr {$::calib ? "sec$::sec/c$::calib" : "sec$::sec"}]
            lappend ::au_bosses "$tag:$how:[format %.1f [expr {$t - $::au_fight0}]]s"
            if {$kill} { lappend ::au_kills $tag }
        }
        set ::au_bs $::bs
    }
    # 張り付き: 画面の左右の端(中心 x < 20 か > 228)、天井・床に 2 秒以上続けて
    set px [expr {$::plx / 16.0 + 8}]; set py [expr {$::ply / 16.0}]
    if {$::alive && ($px < 20 || $px > 228)} { incr ::au_edge_run } else { set ::au_edge_run 0 }
    if {$::au_edge_run == 120} { incr ::au(edge); trs_log "AUDIT edge-stick sec=$::sec x=[format %.0f $px]" }
    if {$::alive && ($py <= $::ymin || $py >= $::ymax)} { incr ::au_wall_run } else { set ::au_wall_run 0 }
    if {$::au_wall_run == 120} { incr ::au(wall); trs_log "AUDIT wall-stick sec=$::sec y=[format %.0f $py]" }
}

# 倒すボス(RULER は砕けないので入れない。ESCAPE は戦いではない)
set ::au_expect {sec3 sec5 sec11 sec13 sec20 sec22 sec29 sec31 sec38 sec41 sec48 sec50 sec5/c1 sec13/c2 sec22/c3 sec31/c4 sec41/c5 sec50/c6 sec53 sec58 sec60 sec61 sec62}
proc audit_summary {} {
    trs_log "AUDIT bosses: $::au_bosses"
    trs_log "AUDIT powerups: $::au_take"
    set cnt {}
    foreach n {THRUST ECHO AEGIS DROP SPLIT RAY LB} { set c 0; foreach x $::au_take { if {[string match "$n@*" $x]} { incr c } }; lappend cnt "$n=$c"; set ::au_n($n) $c }
    trs_log "AUDIT counts: $cnt"
    set q {}; foreach k [lsort [array names ::au_q]] { lappend q "st$k=$::au_q($k)" }
    trs_log "AUDIT quanta: $q echo_absorb_frames=$::au(echo)"
    trs_log "AUDIT frames=$::au(frames) minlives=$::au(minlives) invul_frames=$::au(invul) edge_sticks=$::au(edge) wall_sticks=$::au(wall) end_sec=$::sec"
    # 判定(OK / NG)
    set miss {}; foreach b $::au_expect { if {[lsearch -exact $::au_kills $b] < 0} { lappend miss $b } }
    set long {}; foreach b $::au_bosses { lassign [split $b :] tag how s; set s [string trimright $s s]; if {$s < 25 || $s > 70} { lappend long "$tag=${s}s" } }
    set none {}; foreach n {THRUST ECHO AEGIS DROP SPLIT RAY} { if {!$::au_n($n)} { lappend none $n } }
    trs_log "AUDIT CHECK no-miss: [expr {$::au(minlives) >= $::au(lives0) ? "OK" : "NG (lives $::au(lives0) -> $::au(minlives))"}]"
    trs_log "AUDIT CHECK invul-off: [expr {$::au(invul) ? "NG ($::au(invul) frames)" : "OK"}]"
    trs_log "AUDIT CHECK all-bosses-killed: [expr {[llength $miss] ? "NG missing=$miss" : "OK"}]"
    trs_log "AUDIT CHECK all-powerups: [expr {[llength $none] ? "NG none=$none" : "OK"}]"
    trs_log "AUDIT CHECK limit-break>=2: [expr {$::au(lb) >= 2 ? "OK ($::au(lb))" : "NG ($::au(lb))"}]"
    trs_log "AUDIT CHECK boss-fight-30-60s: [expr {[llength $long] ? "WARN $long" : "OK"}]"
    trs_log "AUDIT CHECK sticks: edge=$::au(edge) wall=$::au(wall)"
}
