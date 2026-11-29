# Criterion の TurboRShowcase のアダプタ(~/work/TurboRShowcase。docs/指示書.md 4 章)。
# bin/trshow がこのファイルの trs_game の行を読んで openMSX を起動する(Tcl の中でも同じ値が ::GAME に入る)。
trs_game name     Criterion
trs_game machine  My_FS-A1ST_512K
trs_game rom      GAME.ROM
trs_game romtype  ASCII8
trs_game build    make
# 番地の表: 常駐部(.noi)、オーバレイ(面ごと)の static、第 2 バンク(セグメント 6)の static
trs_game syms     noi:build/game.noi ovl:s1:build/ovl_s1.map ovl:s2:build/ovl_s2.map ovl:s3:build/ovl_s3.map ovl:s4:build/ovl_s4.map ovl:s6:build/ovl_s6.map ovl:s8:build/ovl_s8.map ovl:bank:build/bank.map seg:bank:6
# 毎フレームの判断をする所: ゲームが入力を読む関数の入口(1 フレームに 1 回呼ばれる)
trs_game frame    input_read
