# Criterion の遊び方の判断(TurboRShowcase のアダプタ。docs/魅せるプレイ動画の依頼.md)。
# on_frame が毎フレームの押すキー(名前の並び)を返す。状態は scenes.tcl の on_read が読んだもの。
#
# ★ROM には手を入れない。無敵もボスの傷の書き込みも使わない(全部、本当に当てて、本当に避ける)。
# ★失敗(やられた)は共通部が巻き戻してやり直す。on_fail でやられた所を覚え、次はそこへ近づかない。

if {![info exists ::ARG(dbg)]} { set ::ARG(dbg) 0 }

# ---- 面と強化の計画 ----
# 面ごとに取りたい強化(ノード 段階)の順。ノード: 1 THRUST 2 ECHO 3 AEGIS 5 DROP 6 SPLIT 7 RAY(0・4 は ∞)
array set ::plan {
    1 {1 1 2 1 5 1}
    2 {3 1 2 2}
    3 {6 1}
    4 {7 1}
    5 {2 1 5 1}
    6 {2 1 5 1 6 1}
    7 {2 1 5 1}
    8 {2 1 5 1}
}
# ★魅せるプレイなので ECHO(分身)と DROP(爆雷)は 1 面から付けて、外さない(付けずに 5 面まで小出しにしていた。指摘)。
#   LIMIT BREAK で 1 段下がったら、計画の頭から取り直す
proc level_of {n} {
    switch $n { 1 {return $::gthr} 2 {return $::gecho} 3 {return $::gaeg} 5 {return $::gdrop} 6 {return $::gsplit} 7 {return $::gray} }
    return 0
}
proc want_node {st} {
    if {![info exists ::plan($st)]} { return -1 }
    foreach {n l} $::plan($st) {
        if {[level_of $n] < $l} { return $n }
    }
    return -1                                  ;# ★最強の装備のまま進む(LIMIT BREAK は強化が 1 段下がる。使うのは弾幕と、∞ でしか倒せない所だけ)
}

# ---- 敵弾と敵の予測で、候補の動きの危なさを測る ----
set ::H 16; set ::boost 0
proc sim_score {dx dy hold sp gx gy} {
    set px [expr {$::plx / 16.0 + 8}]; set py [expr {$::ply / 16.0 + 8}]
    set worst 999.0; set hitk 0; set hz 0.0
    for {set k 1} {$k <= $::H} {incr k} {
        if {$k <= $hold} {
            set px [expr {$px + $dx * $sp}]; set py [expr {$py + $dy * ($sp + $::boost)}]
            if {$px < 16} { set px 16 } elseif {$px > 240} { set px 240 }
            if {$py < $::ymin + 8} { set py [expr {$::ymin + 8}] } elseif {$py > $::ymax + 8} { set py [expr {$::ymax + 8}] }
        }
        # ★近い先ほど厳しく(遠い先の予測は外れやすい)
        set mx [expr {$k <= 6 ? 2.0 : 4.0}]
        foreach b $::bul {
            lassign $b bx by bvx bvy
            set ex [expr {abs($bx + $bvx * $k - $px)}]; set ey [expr {abs($by + $bvy * $k - $py)}]
            if {$ex < 3 + $mx && $ey < 2 + $mx} { if {!$hitk} { set hitk $k }; break }
            set d [expr {$ex + $ey}]
            if {$d < $worst} { set worst $d }
        }
        foreach e $::ene {
            lassign $e ex0 ey0 evx evy
            set ex [expr {abs($ex0 + $evx * $k - $px)}]; set ey [expr {abs($ey0 + $evy * $k - $py)}]
            if {$ex < 9 + $mx && $ey < 7 + $mx} { if {!$hitk} { set hitk $k }; break }
        }
        # 背景に描く固い物(VERNIER の板・光線など): 四角 x0 y0 x1 y1 vx(自機の中心が入ったら当たり)
        foreach r $::rects {
            lassign $r rx0 ry0 rx1 ry1 rvx
            set sx [expr {$rvx * $k}]
            if {$px > $rx0 + $sx - $mx && $px < $rx1 + $sx + $mx && $py > $ry0 - $mx && $py < $ry1 + $mx} { if {!$hitk} { set hitk $k }; break }
        }
        # 回る針(GNOMON): 角度 a + 速さ × k(64 で一周)、軸からの距離 r0..r1、幅 ±6
        foreach ln $::lines {
            lassign $ln la lsp lr0 lr1
            set th [expr {($la + $lsp * $k) * 6.283185 / 64.0}]
            set rx [expr {$px - 128}]; set ry [expr {$py - 112}]    ;# ★dx/dy は動く向き(同じ名前で上書きして、候補がみな隅へ向かう予測に化けた)
            set al [expr {$rx * cos($th) + $ry * sin($th)}]; set cr [expr {abs($rx * sin($th) - $ry * cos($th))}]
            if {$al > $lr0 - $mx && $al < $lr1 && $cr < 6 + $mx} { if {!$hitk} { set hitk $k }; break }   ;# 針の先の端はゆとりなし(試験 6 の左端の安全な所が 2 ドット)
        }
        # ∞ で待っている間は Quanta に触れない(カーソルが進んで ∞ を行き過ぎた)
        if {$::avoid_q} {
            foreach it $::itm {
                lassign $it ix iy ik ivx ivy
                if {$ik == 0 && abs($ix + $ivx * $k - $px) < 14 && abs($iy + $ivy * $k - $py) < 14} { set hz [expr {$hz + 25}] }
            }
        }
        # やられた所(背景のボス・ビームなど、読めない当たり): その時刻の前後にその場所へ近づかない
        # ★当たり扱いにすると、中にいるときはどの動きも同じ点になって逃げ方を選べなかった。中にいるフレームごとに下げる
        set tk [expr {$::now + $k / 60.0}]
        foreach h $::hazn {
            lassign $h ht hx hy hr
            if {abs($tk - $ht) < 0.6} {
                set dd [expr {$hr - abs($px - $hx) - abs($py - $hy) * 0.8}]
                if {$dd > 0} { set hz [expr {$hz + $dd * 6}] }
            }
        }
        if {$hitk} break
    }
    set s [expr {-abs($px - $gx) * 0.6 - abs($py - $gy) * 1.4}]
    if {$hitk} { set s [expr {$s - 2000 + $hitk * 80}] }
    set s [expr {$s - $hz}]
    # すれすれは見せ場だが、余裕が 4 ドット未満の候補は少しだけ嫌う
    if {$worst < 4} { set s [expr {$s - (4 - $worst) * 3}] }
    return $s
}

# ---- 1 フレームの判断 ----
set ::avoid_q 0; set ::rects {}; set ::lines {}; set ::pvt 0; set ::pvb 0; set ::fframe 0; set ::fight 0; set ::hp0 0
set ::prev_dir {0 0}; set ::seed 1; set ::bpress 0; set ::lbn 0; set ::haz {}; set ::hazn {}; set ::now 0; set ::lastpos {0 0}
proc rnd01 {k} { return [expr {(($::seed * 1103515245 + $k * 12345 + int([machine_info time] * 7)) & 0x7FFF) / 32768.0}] }

proc on_frame {} {
    if {$::phase < 3 || !$::alive} { return {} }
    set ::lastpos [list [expr {$::plx / 16.0 + 8}] [expr {$::ply / 16.0 + 8}]]
    set st [stage_of $::sec]
    set t [machine_info time]
    set ::now $t
    set ::hazn {}
    foreach h $::haz { if {abs([lindex $h 0] - $t) < 1.0} { lappend ::hazn $h } }
    set sp [expr {1.5 + 0.5 * $::gthr}]
    # ★戦った時間はエミュレータの時刻で(フレームを数えると、巻き戻しても減らずに膨らむ)
    # ★始まりの時刻は区間(と試験の番号)ごとに覚える。倒した後にやられて戦いの途中まで戻ったとき、0 から数え直すと「まだ攻撃を
    #   見せる時間」になって撃つのを止め、残り体力 1 のボスの前で待つのをくり返した(8 面の鐘が 216 秒になった)
    set fk "$::sec/$::calib"
    if {$::bs == 2} {
        if {![info exists ::fstart($fk)] || $t < $::fstart($fk)} { set ::fstart($fk) $t; set ::fhp0($fk) 0 }
        if {$::bhp > $::fhp0($fk)} { set ::fhp0($fk) $::bhp }
        set ::fight [expr {int(($t - $::fstart($fk)) * 60)}]; set ::hp0 $::fhp0($fk)
    } else { set ::fight 0 }
    # 狙い
    set gx [expr {70 + 40 * sin($t * 0.35 + $::seed)}]
    set gy [expr {($::ymin + $::ymax) / 2.0 + 8 + 30 * sin($t * 0.23 + $::seed * 0.7)}]
    set fire 0
    set tgt {}
    set bt [boss_target]
    set ::boost [expr {[rd8 [sym g_pl_boost]] / 16.0}]   ;# 3 面の高速の区間は上下が速い
    set gap [s3_pillars]
    if {$::bs == 2 && [llength $bt]} {
        lassign $bt tx ty fixx
        set gy $ty
        set gx [expr {$tx - 96 + 14 * sin($t * 0.5)}]
        if {$gx > 140} { set gx 140 } elseif {$gx < 28} { set gx 28 }
        if {$fixx ne ""} { set gx $fixx }
        # ★撃つのを控えない(作者の判断: 瞬殺寄りでよい。前は 8 秒見せてから 35 秒の配分で撃ち、時間切れを待つように見えた)
        set fire 1
    } else {
        # 形が見えた敵(出てから 0.6 秒)から、前のいちばん近いものを狙う
        set best 999
        set px [expr {$::plx / 16.0 + 8}]
        foreach e $::ene {
            lassign $e ex ey evx evy et efo ety
            if {$ex > 250 || $ex < 0} continue
            set age [expr {$efo != 255 ? 36 : 18}]
            if {$et < $age} continue
            if {$ex < $px + 8} continue
            if {$ex < $best} { set best $ex; set tgt $e }
        }
        if {[llength $tgt]} {
            lassign $tgt ex ey
            set gy $ey; set gx [expr {$ex - 110 < 40 ? 40 : ($ex - 110 > 130 ? 130 : $ex - 110)}]
        }
        set fire 1                                 ;# ★狙う敵がいなくても撃ち続ける(弾よけだけしている時間を作らない)
    }
    # アイテム(Quanta / Shard)は近ければ拾いに行く
    set hold_inf [expr {$::garm && ($::gcur == 0 || $::gcur == 4) && [want_node $st] == 4}]
    set ::avoid_q $hold_inf
    foreach it $::itm {
        lassign $it ix iy ik
        if {$hold_inf && $ik == 0} continue          ;# ∞ で待っている間は Quanta を拾わない(カーソルが行き過ぎる)
        set px [expr {$::plx / 16.0 + 8}]
        if {$ik == 1 || abs($ix - $px) < 90} { set gx $ix; set gy $iy; break }
    }
    if {[llength $::bul] >= 10} { set gx [expr {$gx > 60 ? 60 : $gx}] }
    if {$gap ne ""} { set gy $gap; if {$gx > 100} { set gx 100 } }   ;# ★隔壁: 次の柱のすき間へ(狙いより先。外にいると押されて挟まれる)
    if {$::bs == 1} { set fire 0 }                 ;# ★ボスの登場の間は撃たない(試験の KILOGRAM が、戦いの前に雑魚を狙った弾で倒れた)
    # 候補: 9 方向 × (押し続ける / 4 フレームで止める)
    set bestS -1e9; set bestD {0 0}
    foreach dx {-1 0 1} {
        foreach dy {-1 0 1} {
            foreach hold {16 4} {
                if {$dx == 0 && $dy == 0 && $hold == 4} continue
                set s [sim_score $dx $dy $hold $sp $gx $gy]
                if {[list $dx $dy] eq $::prev_dir} { set s [expr {$s + 6}] }   ;# 小刻みに震えない
                set s [expr {$s + [rnd01 [expr {$dx * 3 + $dy + $hold}]] * 2}]
                if {$s > $bestS} { set bestS $s; set bestD [list $dx $dy] }
            }
        }
    }
    set ::prev_dir $bestD
    lassign $bestD dx dy
    set keys {}
    if {$dx < 0} { lappend keys LEFT } elseif {$dx > 0} { lappend keys RIGHT }
    if {$dy < 0} { lappend keys UP } elseif {$dy > 0} { lappend keys DOWN }
    if {$fire} { lappend keys SPACE }
    # ∞ ゲージ: 欲しいノードにカーソルが来たら B(X キー。6 フレーム押して離す)
    if {$::bpress} { incr ::bpress -1 } elseif {$::garm && !$::ganim} {
        set w [want_node $st]
        set lb [lb_wanted $st]
        if {($::gcur == 0 || $::gcur == 4) && ($lb || ($w == 4 && [lb_good])) && ($w == 4 || $lb)} { lappend keys X; set ::bpress 6; incr ::lbn; trs_log "LIMIT BREAK $::lbn sec=$::sec" } \
        elseif {$w >= 0 && $w != 4 && $::gcur == $w} { lappend keys X; set ::bpress 6; trs_log "TAKE node=$w sec=$::sec" }
    }
    if {$::ARG(dbg) == 3 && !($::fframe % 30)} { trs_log "G sec=$::sec cur=$::gcur arm=$::garm anim=$::ganim want=[want_node $st] thr=$::gthr items=[llength $::itm] bul=[llength $::bul] bs=$::bs f=$::fight hp=$::bhp cal=$::calib" }
    if {$::ARG(dbg) == 2 && $::bs == 2 && !($::fframe % 20)} { trs_log "D sec=$::sec f=$::fight bt=$bt pos=$::lastpos goal=([format %.0f $gx],[format %.0f $gy]) k=$keys hp=$::bhp" }
    incr ::fframe
    return $keys
}

# 3 面の隔壁の柱(すき間の外から触れると押し戻され、画面の端まで押されると挟まれる。2026-11-28 の直し)。
#   柱の列は生成ヘッダ build/s3_data.h の s3_bulk、すき間の上端は s3.c の gap_top と同じ式
set ::s3_bulk {}
catch {
    set f [open [file join $::TRS(game) build s3_data.h]]
    regexp {s3_bulk\[S3_NBULK\] = \{([0-9, ]+)\}} [read $f] -> l
    close $f
    set ::s3_bulk [split [string map {" " ""} $l] ,]
}
if {[llength $::s3_bulk] < 2} { error "3 面の隔壁の列が読めない(build/s3_data.h)" }   ;# ★読めないまま黙って進まない
proc s3_pillars {} {
    if {$::sec != 17 && $::sec != 19 && $::sec != 21} { return "" }
    set px [expr {$::plx / 16.0}]; set best ""; set bd 999
    set ph [rd8 [osym s3 bulk_ph]]; set w0 [rd16 [sym g_w0]]; set wx [rd16 [sym g_wx]]; set scam [rds16 [sym g_scam]]
    set vx [expr {-[rds8 [sym g_scroll_speed]] / 4.0}]
    set i 0
    foreach c $::s3_bulk {
        set sx [expr {((($w0 + $c) * 8) & 0xFFFF) - $wx}]
        if {$sx > 32767} { set sx [expr {$sx - 65536}] } elseif {$sx < -32768} { set sx [expr {$sx + 65536}] }
        if {$sx > -40 && $sx < 300} {
            set sn [rds8 [expr {[sym g_sin64] + (($ph + $i * 8) & 63)}]]
            set t [expr {94 - 30 + (($sn * 48) >> 7) - $scam}]
            # 自機の中心が柱に重なる x(sx − 8 .. sx + 16)で、すき間(中心 t + 8 .. t + 52)の外
            lappend ::rects [list [expr {$sx - 8}] -100 [expr {$sx + 16}] [expr {$t + 10}] $vx] [list [expr {$sx - 8}] [expr {$t + 50}] [expr {$sx + 16}] 400 $vx]
            # 向かう柱: 前にある(逆走なら後ろにある)いちばん近いもの。そのすき間の真ん中(自機の中心の y)
            set d [expr {$vx <= 0 ? $sx + 8 - $px : $px + 16 - $sx}]
            if {$d > -4 && $d < $bd} { set bd $d; set best [expr {$t + 30}] }
        }
        incr i
    }
    return $best
}

# ボスの弱点(画面のドットの中心。x が分からなければ 200)。無ければ空。★g_boss_aim を出さないボス(LEGION・PLUMB・COUNTERWEIGHT)は
#   オーバレイの変数から読む(そのオーバレイが読み込まれている区間でだけ読む)
proc boss_target {} {
    set ::rects {}; set ::lines {}
    if {$::sec == 50 && $::bs == 2} {
        # GNOMON の針: gn_a は 8.8(上位 = 64 で一周)、gn_spd は 1 フレームに足す量。長針は 40..110、試験の短針は 0..64
        binary scan [rdblk [osym s6 gn_a] 4] susu a0 a1
        set sp [expr {[rds16 [osym s6 gn_spd]] / 256.0}]
        lappend ::lines [list [expr {$a0 / 256.0}] $sp 40 110]
        if {$::calib} { lappend ::lines [list [expr {$a1 / 256.0}] [expr {-$sp / 2.0}] 0 64] }
        # ★長針の当たらない内側(軸から 40 未満)に入って軸の弱点を撃つ(針から外へ逃げてばかりで撃てず、右端に張り付いた)。
        #   試験 6 は短針(0..64)が内側をなでるので、外側でかわしながら撃つ
        if {!$::calib} { return [list 196 112] }
        return [list 112 112 16]                   ;# 試験 6: 左端(軸から 112)は長針にも短針にも届かない。そこから右の弱点を撃つ
    }
    if {$::sec == 31 && $::bs == 2} {
        # ★STRATUM の核: 帯 core_band のずれ reel で横位置が 25..231 に動く(x = 128 - reel)。核の左に回って撃つ
        #   (x = 200 と決め打ちしていた間は、核が自機より左に出た回を逃し、倒すのに 90〜150 秒かかった)
        if {$::aim < 0 || $::aim >= 200} { return {} }
        set cb [rd8 [osym s4 core_band]]
        set cx [expr {128 - [rds16 [expr {[osym s4 reel] + 2 * $cb}]]}]
        set fx [expr {$cx - 56}]
        if {$fx < 16} { set fx 16 }
        return [list $cx $::aim $fx]
    }
    if {$::sec == 22 && $::bs == 2} {
        # ★TACHOMETER: 針が赤い所(44)まで振れると、盤ごと左へ突進する(当たりは盤の中心から ±48 の四角。左の端まで来るので、
        #   x では逃げられない)。振れが 36 を超えたら、盤の高さの帯(y 46..142)を左の端まで当たる四角にして、上か下へ逃げる
        #   (読まずにいた間は約 7 秒ごとにやられ、巻き戻しをくり返して足踏みした)
        set nd [rd8 [osym s3 needle]]; set ru [rd8 [osym s3 rush_t]]
        set cx [expr {[rd16 [osym s3 dial_wx]] - [rd16 [sym g_wx]]}]
        if {$cx > 32767} { set cx [expr {$cx - 65536}] } elseif {$cx < -32768} { set cx [expr {$cx + 65536}] }
        lappend ::rects [list [expr {$cx - 48}] 46 [expr {$cx + 48}] 142 0]
        if {$nd >= 36 || $ru} { lappend ::rects [list -64 46 [expr {$cx + 48}] 142 0] }
        if {$::aim >= 0 && $::aim < 200} { return [list 200 $::aim] }
        return {}
    }
    if {$::sec == 29 && !$::calib && $::bs == 2} {
        # ★VERNIER: 核は左右に滑る板(幅 224・高さ 10)の上。板の行に入ると板に当たる(607 回やり直して時間切れになった)。
        #   板と、目盛りがそろったときの縦の光線(予告の間から)を当たる四角にし、核は板のすぐ上から撃つ
        set vt [rds16 [osym s4 vt_sx]]; set vb [rds16 [osym s4 vb_sx]]
        set dvt [expr {($vt - $::pvt)}]; set dvb [expr {($vb - $::pvb)}]; set ::pvt $vt; set ::pvb $vb
        if {abs($dvt) > 4} { set dvt 0 }; if {abs($dvb) > 4} { set dvb 0 }
        lappend ::rects [list $vt 51 [expr {$vt + 224}] 61 $dvt] [list $vb 114 [expr {$vb + 224}] 124 $dvb]
        if {[rd8 [osym s4 beam_t]]} { set bx [rds16 [osym s4 beam_x]]; lappend ::rects [list [expr {$bx - 7}] 0 [expr {$bx + 9}] 188 0] }
        binary scan [rdblk [osym s4 core_hp] 2] cucu c0 c1
        if {$c0} { return [list [expr {$vt + 112}] 47] }
        if {$c1} { return [list [expr {$vb + 112}] 110] }
        return {}
    }
    if {$::sec == 3 && !$::calib} {
        binary scan [rdblk [osym s1 sway] 3] c3 sw
        return [list [expr {[rds16 [sym g_lg_x0]] + 24 + [lindex $sw 2]}] 88]
    }
    # ★試験 1 は 2 基(P には 1 フレームおきに 2 基が交互に入り、狙いが跳んだ)。1 基目(pl[0])を狙う
    if {$::sec == 5} { set b [expr {$::calib ? [osym s1 pl] : [osym s1 P]}]; return [list [rds16 $b] [expr {[rds16 [expr {$b + 2}]] + 2}]] }
    if {$::sec == 11 && !$::calib} {
        # ★撃たれて軽くなった錘は上がる(自機の届かない高さまで)。下がっている方(重い方)を撃って釣り合いを取りながら削る
        set hl [rd8 [osym s2 hp_l]]; set hr [rd8 [osym s2 hp_r]]
        set ly [rds16 [osym s2 ly]]; set ry [rds16 [osym s2 ry]]
        if {$hl && (!$hr || $ly >= $ry)} { return [list [rds16 [osym s2 lx]] $ly] }
        return [list [rds16 [osym s2 rx]] $ry]
    }
    if {$::sec == 58 && $::bs == 2} {
        # ★TOLERANCE: 砲台は上下 4 つずつ x = 40 / 96 / 152 / 208。左寄りの砲台が残ると、右から撃っても当たらなかった(時間切れ)。
        #   ゲームと同じ順(番号の若い方)で残っている砲台の、左から撃つ(当たりは x − 20 .. x + 8、y − 4 .. y + 12)
        binary scan [rdblk [osym s8 tu_hp] 8] cu8 hp
        set te [rds16 [osym s8 top_e]]; set be [rds16 [osym s8 bot_e]]
        for {set i 0} {$i < 8} {incr i} {
            if {[lindex $hp $i]} {
                set x [lindex {40 96 152 208} [expr {$i & 3}]]
                set y [expr {$i < 4 ? $te + 2 : $be - 14}]
                return [list [expr {$x - 6}] [expr {$y + 4}]]
            }
        }
        return {}
    }
    if {$::aim >= 0 && $::aim < 200} { return [list 200 $::aim] }
    return {}
}

# LIMIT BREAK を使うか: 画面が敵弾で埋まった・LIBRA と第 3 形態(∞ でしか開かない・砕けない)
proc lb_wanted {st} {
    if {$st >= 5 && [llength $::bul] >= 10 && $::sec != 62 && $::sec != 53} { return 1 }   ;# ★LIBRA と第 3 形態は弾幕でも使わない(核のときだけ)
    if {$::sec == 53 && $::bs == 2} { return 1 }
    if {$::sec == 31 && $::bs == 2 && $::aim >= 0} { return 1 }   ;# STRATUM: LIMIT BREAK は核が出ている間しか効かない
    if {$::sec == 62 && $::bs == 2 && $::bhp <= 90} { return 1 }   ;# ★第 3 形態は砲台が残る間の LIMIT BREAK が効かない。核が出てから
                                                                   ;#   (体力 = 残りの砲台 × 9 + 核 90 なので、90 以下で砲台は全滅)
    return 0
}
# ∞ で待っているとき、使ってよい見せ場: ボスの攻撃を見せたあと(12 秒)か、敵弾が 7 発以上
proc lb_good {} {
    if {$::sec == 62} { return [expr {$::bs == 2 && $::bhp <= 90}] }
    if {$::bs == 2 && $::fight > 120} { return 1 }
    if {[llength $::bul] >= 7} { return 1 }
    return 0
}

# ---- やられたとき(共通部が巻き戻す前に呼ぶ): 何に当たったかと、その時刻・位置を覚える(やり直すほど広く) ----
proc on_fail {t retry} {
    lassign $::lastpos lx ly
    set why "other"
    foreach b $::bul { lassign $b bx by; if {abs($bx - $lx) < 8 && abs($by - $ly) < 8} { set why "bullet" } }
    foreach e $::ene { lassign $e ex ey; if {abs($ex - $lx) < 14 && abs($ey - $ly) < 12} { set why "enemy" } }
    set r [expr {16 + 4 * ($retry > 6 ? 6 : $retry)}]
    lappend ::haz [list [expr {$t - 1 / 60.0}] $lx $ly $r]
    trs_log "  hit=$why at=([format %.0f $lx],[format %.0f $ly])"
    incr ::seed
}
