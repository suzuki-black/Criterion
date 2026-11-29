# fullplay — MSX の起動からタイトル、1 周(8 面と終幕)まで。2 周目の出撃の手前で切る(docs/魅せるプレイ動画の依頼.md)。
#   trshow run ~/work/Criterion fullplay
#   調べもの: --set start=<面> で隠しの面セレクトから始める(録画には使わない)

proc script_main {} {
    trs_chapter "MSX の起動とタイトル"
    if {[info exists ::ARG(start)] && $::ARG(start) > 1} {
        trs_wait_until {[machine_info time] > 10}
        wr8 [sym g_start_stage] $::ARG(start)
    }
    # タイトルの曲が一回りするところで出撃する(曲が途中で切れない)
    trs_wait_until {[machine_info time] > 16.6}
    trs_tap SPACE
    trs_wait_until {$::phase >= 3} 60
    trs_autoplay 1
    set cur 0; set seen_end 0
    while 1 {
        set st [stage_of $::sec]
        if {$st != $cur} {
            set cur $st
            trs_chapter [expr {$st == 9 ? "ENDING" : ($st == 7 ? "STAGE 7 (再校正の試験)" : "STAGE $st")}]
        }
        if {$::sec == 68} { set seen_end 1 }
        if {$seen_end && ($::sec == 0 || $::loop)} break
        yield
    }
    trs_autoplay 0
}
