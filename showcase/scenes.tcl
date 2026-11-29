# Criterion の場面と失敗の条件(TurboRShowcase のアダプタ)。
# ゲームの変数を毎フレーム読み(on_read)、場面の番号(scene_now)と名前(scene_name)、失敗(trs_failed)を返す。

# ---- 毎フレームの読み出し ----
set ::alive 0; set ::lives 0
proc on_read {} {
    set ::was_alive $::alive; set ::was_lives $::lives
    # g_pl: x y(1/16 ドット)alive invul firecd deadt lives
    binary scan [rdblk [sym g_pl] 9] ssccccc ::plx ::ply ::alive ::invul ::firecd ::deadt ::lives
    # g_gauge: カーソル 構えた 動き中 THRUST ECHO AEGIS DROP SPLIT RAY 光
    binary scan [rdblk [sym g_gauge] 10] cucucucucucucucucucu ::gcur ::garm ::ganim ::gthr ::gecho ::gaeg ::gdrop ::gsplit ::gray ::gflash
    set ::sec [rd8 [sym g_sec]]; set ::bs [rd8 [sym g_boss_state]]; set ::bhp [rd8 [sym g_boss_hp]]; set ::aim [rds16 [sym g_boss_aim]]
    set ::ymin [rds16 [sym g_pl_ymin]]; set ::ymax [rds16 [sym g_pl_ymax]]; set ::calib [rd8 [sym g_calib]]
    set ::phase [rd8 [sym g_phase]]; set ::loop [rd8 [sym g_loop]]
    # 敵弾 16 × 10 バイト: x y vx vy on pierce
    set ::bul {}
    binary scan [rdblk [sym g_eshot] 160] s* w
    for {set i 0} {$i < 16} {incr i} {
        set o [expr {$i * 5}]
        if {[lindex $w [expr {$o + 4}]] & 0xFF} {
            lappend ::bul [list [expr {[lindex $w $o] / 16.0}] [expr {[lindex $w [expr {$o+1}]] / 16.0}] [expr {[lindex $w [expr {$o+2}]] / 16.0}] [expr {[lindex $w [expr {$o+3}]] / 16.0}]]
        }
    }
    # 敵 16 × 16 バイト: type t x y vx vy y0 phase form hp turned(中心の座標)
    set ::ene {}
    set blk [rdblk [sym g_enemy] 256]
    for {set i 0} {$i < 16} {incr i} {
        binary scan $blk @[expr {$i * 16}]cucussssscucucucu ty et ex ey evx evy ey0 eph efo ehp etu
        if {$ty} { lappend ::ene [list [expr {$ex / 16.0}] [expr {$ey / 16.0}] [expr {$evx / 16.0}] [expr {$evy / 16.0}] $et $efo $ty] }
    }
    # アイテム 8 × 11 バイト: x y vx vy on kind t(kind 0 = Quanta、1 = Shard)
    set ::itm {}
    set blk [rdblk [sym g_item] 88]
    for {set i 0} {$i < 8} {incr i} {
        binary scan $blk @[expr {$i * 11}]sssscucucu ix iy ivx ivy ion iki it
        if {$ion} { lappend ::itm [list [expr {$ix / 16.0}] [expr {$iy / 16.0}] $iki [expr {$ivx / 16.0}] [expr {$ivy / 16.0}]] }
    }
}

# ---- 場面 ----
# g_phase: 0 起動ロゴ 1 タイトル 2 出撃 3 空中戦(区間 g_sec。7 面の試験は g_calib = 1..6)
proc scene_now {} {
    if {$::phase < 3} { return [lindex {boot title sortie} $::phase] }
    if {$::calib} { return "$::sec/c$::calib" }
    return $::sec
}
# 区間 → 面(1..8、終幕 9)。7 面の試験は 7
proc stage_of {sec} {
    if {$::calib} { return 7 }
    foreach {lo st} {65 9 55 8 52 7 44 6 33 5 24 4 15 3 7 2 0 1} { if {$sec >= $lo} { return $st } }
}
array set ::BOSS_NAME {
    3 LEGION 5 PLUMB 11 COUNTERWEIGHT 13 KILOGRAM 20 METRONOME 22 TACHOMETER 29 VERNIER 30 RULER 31 STRATUM
    38 HANGAR 41 {GAUGE BLOCK} 48 HOURGLASS 50 GNOMON 53 LIBRA 58 TOLERANCE 60 {FINAL 1} 61 {FINAL 2} 62 {FINAL 3} 63 ESCAPE
}
proc scene_name {sc} {
    switch -- $sc { boot { return "MSX の起動" } title { return "タイトル" } sortie { return "出撃" } }
    set sec [lindex [split $sc /] 0]
    set st [stage_of $sec]
    if {$st == 9} { return "ENDING" }
    set n "STAGE $st"
    if {[string match */c* $sc]} { append n " TEST [string range [lindex [split $sc /] 1] 1 end]" }
    if {[info exists ::BOSS_NAME($sec)]} { append n " $::BOSS_NAME($sec)" }
    return $n
}

# ---- 失敗: 自機がやられた(生きている → やられた)か、残機が減った ----
set ::was_alive 0; set ::was_lives 0
proc trs_failed {} {
    if {$::phase < 3} { return "" }
    if {$::was_alive && !$::alive} { return "hit sec=$::sec" }
    if {$::lives < $::was_lives} { return "life lost sec=$::sec" }
    return ""
}

# ---- 見張り: ゲームが一時停止に入った(F1 を押していないのに入ったことがある。2026-11-28)。入ったら様子を書いて止める ----
proc on_start {} { debug set_bp [sym pause_set] {[reg a] == 1} pause_seen }
proc pause_seen {} {
    set km {}; catch { binary scan [debug read_block keymatrix 0 12] cu* km }
    trs_log "PAUSE ENTERED sec=$::sec g_in=[format %02X [rd8 [sym g_in]]] edge=[format %02X [rd8 [sym g_in_edge]]] keys=$::TRS(sent) km=$km"
    trs_end "game paused"
}
