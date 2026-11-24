/* pause.c — 一時停止の表示(第 4 バンク。2026-11-24)。F1 で止めている間、画面の真ん中に「PAUSE」をスプライトで点滅させる。
   ★スプライトの絵の 61..63 番を借りる(61 は 3・4・7 面の測定線、62・63 は面ごとの置き場)。止めるときに中身を読んで覚え、
     再開で書き戻す(借りた絵を面が使っていても壊さない)。1 枚に 2 文字(左右の 8x8 の上の段)。
   ★本体の一時停止のループ(main.c の pause_run)から呼ぶ。止めている間は論理も VRAM の仕事もしないので、絵は替わらない */
#include "game.h"
#include "vdp.h"
#include "spr.h"

#define P_PAT   61
#define P_ADDR  (0xF800u + P_PAT * 32u)  /* スプライトの絵の表(ページ 3 の 0x1F800-) */
#define P_X     108                      /* 「PAUSE」40 ドットを真ん中に */
#define P_Y     84

static u8 p_save[96];
static const u8 p_font[5][8] = {         /* P A U S E */
    { 0x7C, 0x66, 0x66, 0x7C, 0x60, 0x60, 0x60, 0x00 },
    { 0x18, 0x3C, 0x66, 0x66, 0x7E, 0x66, 0x66, 0x00 },
    { 0x66, 0x66, 0x66, 0x66, 0x66, 0x66, 0x3C, 0x00 },
    { 0x3C, 0x66, 0x60, 0x3C, 0x06, 0x66, 0x3C, 0x00 },
    { 0x7E, 0x60, 0x60, 0x7C, 0x60, 0x60, 0x7E, 0x00 } };

/* on = 1: 借りる絵を覚えて「PAUSE」を書く / 0: 書き戻す */
void pause_set(u8 on) {
    u8 i, k;
    if (on) {                            /* 読み出しの番地(bit6 = 0)。割込みの中はレジスタだけを書くので、番地はそのまま進む */
        __asm di __endasm;
        VDP_CTRL = (u8)((1 << 2) | (P_ADDR >> 14)); VDP_CTRL = 0x80 | 14;
        VDP_CTRL = (u8)(P_ADDR & 0xFF);             VDP_CTRL = (u8)((P_ADDR >> 8) & 0x3F);
        __asm ei __endasm;
        for (i = 0; i < 96; i++) p_save[i] = VDP_DAT;
        vdp_write_addr17(1, P_ADDR);
        for (k = 0; k < 3; k++)          /* 1 枚 = 左の列 16 行 + 右の列 16 行。文字は上の 8 行 */
            for (i = 0; i < 32; i++) {
                u8 c = (u8)((k << 1) + (i >> 4));
                VDP_DAT = (u8)((i & 15) < 8 && c < 5 ? p_font[c][i & 7] : 0);
            }
    } else {
        vdp_write_addr17(1, P_ADDR);
        for (i = 0; i < 96; i++) VDP_DAT = p_save[i];
    }
}

/* t: 止めてからのフレーム。約 0.5 秒ごとに点滅 */
void pause_draw(u8 t) {
    u8 k;
    if (t & 32) return;
    for (k = 0; k < 3; k++) spr_put((s16)(P_X + k * 16), P_Y, (u8)(P_PAT + k), G_MISC, CS_CURSOR);
}
