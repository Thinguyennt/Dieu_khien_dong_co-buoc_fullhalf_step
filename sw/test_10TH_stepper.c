#include "xparameters.h"
#include "xil_types.h"
#include "xil_io.h"
#include "xil_printf.h"
#include "sleep.h"

/* Kiem tra lai ten macro trong xparameters.h neu khac */
#define STEPPER_BASEADDR   XPAR_STEPPER_IP_0_S00_AXI_BASEADDR

/* Anh xa thanh ghi 32-bit theo stepper_ip_v1_0_S00_AXI.vhd */
#define REG_CTRL           (STEPPER_BASEADDR + 0x00U) /* bit0:en, bit1:dir, bit2:mode, bit3:cont */
#define REG_SPEED          (STEPPER_BASEADDR + 0x04U) /* speed_div (32-bit) */
#define REG_STEPS          (STEPPER_BASEADDR + 0x08U) /* target_steps (32-bit) */
#define REG_STATUS         (STEPPER_BASEADDR + 0x0CU) /* bit0:busy, bit1:done, bit31..16:step_cnt */

#define CTRL_EN            (1U << 0)
#define CTRL_DIR           (1U << 1)
#define CTRL_MODE          (1U << 2)
#define CTRL_CONT          (1U << 3)

#define STATUS_BUSY        (1U << 0)
#define STATUS_DONE        (1U << 1)

/* Gia tri speed_div tinh theo gia su 1 buoc moi speed_div chu ky clock 100 MHz */
#define DIV_LED_5HZ        20000000U /* 200 ms/buoc -> 5 Hz (nhin LED A/B/C/D) */
#define DIV_100HZ          1000000U  /* 10 ms/buoc  -> 100 Hz */
#define DIV_200HZ          500000U   /* 5 ms/buoc   -> 200 Hz */
#define DIV_333HZ          300000U   /* 3 ms/buoc   -> ~333 Hz */
#define DIV_500HZ          200000U   /* 2 ms/buoc   -> 500 Hz */
#define DIV_1000HZ         100000U   /* 1 ms/buoc   -> 1000 Hz */

static void motor_stop(void) {
    Xil_Out32(REG_CTRL, 0x00U);
    usleep(5000);
}

static void print_status(const char *tag) {
    u32 st = Xil_In32(REG_STATUS);
    u32 busy = (st & STATUS_BUSY) ? 1U : 0U;
    u32 done = (st & STATUS_DONE) ? 1U : 0U;
    u32 cnt = (st >> 16) & 0xFFFFU;
    xil_printf("[%s] STATUS=0x%08x | busy=%u done=%u step_cnt=%u\r\n",
               tag, (unsigned int)st,
               (unsigned int)busy, (unsigned int)done, (unsigned int)cnt);
}

static int wait_done(u32 timeout_ms) {
    u32 elapsed_ms;
    u32 st;
    for (elapsed_ms = 0U; elapsed_ms < timeout_ms; elapsed_ms += 10U) {
        st = Xil_In32(REG_STATUS);
        if (st & STATUS_DONE) {
            xil_printf(" -> XONG sau khoang %u ms (poll)\r\n", (unsigned int)elapsed_ms);
            print_status("DONE");
            return 1;
        }
        if ((elapsed_ms % 1000U) == 0U && elapsed_ms > 0U) {
            print_status("RUN ");
        }
        usleep(10000);
    }
    xil_printf(" -> TIMEOUT sau %u ms!\r\n", (unsigned int)timeout_ms);
    print_status("TOUT");
    return 0;
}

static void run_steps(const char *name, u32 ctrl_flags, u32 speed_div, u32 steps, u32 timeout_ms) {
    xil_printf("\r\n>> %s | CTRL=0x%02x SPEED=%u STEPS=%u\r\n",
               name, (unsigned int)(ctrl_flags | CTRL_EN),
               (unsigned int)speed_div, (unsigned int)steps);
    motor_stop();
    Xil_Out32(REG_SPEED, speed_div);
    Xil_Out32(REG_STEPS, steps);
    Xil_Out32(REG_CTRL, ctrl_flags | CTRL_EN);
    wait_done(timeout_ms);
    motor_stop();
}

/* TC1: Kiem tra doc/ghi thanh ghi AXI4-Lite khi motor dang tat (en=0) */
static void tc1_reg_rw(void) {
    u32 r_ctrl, r_spd, r_stp;
    xil_printf("\r\n=== TC1: Kiem tra doc/ghi thanh ghi AXI4-Lite ===\r\n");
    motor_stop();
    print_status("IDLE");

    Xil_Out32(REG_SPEED, 0x0001E240U);
    Xil_Out32(REG_STEPS, 0x00000400U);
    /* Thu bit 3..1 trong khi giu bit 0 (en) = 0 de motor khong quay */
    Xil_Out32(REG_CTRL, CTRL_DIR | CTRL_MODE | CTRL_CONT);

    r_ctrl = Xil_In32(REG_CTRL);
    r_spd  = Xil_In32(REG_SPEED);
    r_stp  = Xil_In32(REG_STEPS);

    xil_printf("REG_CTRL  ghi=0x0000000e doc=0x%08x\r\n", (unsigned int)r_ctrl);
    xil_printf("REG_SPEED ghi=0x0001e240 doc=0x%08x\r\n", (unsigned int)r_spd);
    xil_printf("REG_STEPS ghi=0x00000400 doc=0x%08x\r\n", (unsigned int)r_stp);
    motor_stop();
}

/* TC2: Quan sat truc quan chuoi xung tren 4 LED A/B/C/D o 5 Hz */
static void tc2_led_sequence(void) {
    xil_printf("\r\n=== TC2: Chuoi xung LED 5 Hz (quan sat LED A/B/C/D) ===\r\n");
    run_steps("mode=0 (16 buoc, 200ms/buoc)", 0x00U, DIV_LED_5HZ, 16U, 10000U);
    sleep(1);
    run_steps("mode=1 (16 buoc, 200ms/buoc)", CTRL_MODE, DIV_LED_5HZ, 16U, 10000U);
}

/* TC3: Do goc quay mode=0 (90, 180, 360 do theo Full-step 2048 buoc/vong) */
static void tc3_angle_mode0(void) {
    xil_printf("\r\n=== TC3: Kiem tra goc mode=0 (Full-step: 512/1024/2048) ===\r\n");
    run_steps("512 buoc (~90 do)", 0x00U, DIV_200HZ, 512U, 10000U);
    sleep(1);
    run_steps("1024 buoc (~180 do)", 0x00U, DIV_200HZ, 1024U, 15000U);
    sleep(1);
    run_steps("2048 buoc (~360 do)", 0x00U, DIV_200HZ, 2048U, 20000U);
}

/* TC4: Do goc quay mode=1 (90, 180, 360 do theo Half-step 4096 buoc/vong) */
static void tc4_angle_mode1(void) {
    xil_printf("\r\n=== TC4: Kiem tra goc mode=1 (Half-step: 1024/2048/4096) ===\r\n");
    run_steps("1024 buoc (~90 do)", CTRL_MODE, DIV_200HZ, 1024U, 15000U);
    sleep(1);
    run_steps("2048 buoc (~180 do)", CTRL_MODE, DIV_200HZ, 2048U, 20000U);
    sleep(1);
    run_steps("4096 buoc (~360 do)", CTRL_MODE, DIV_200HZ, 4096U, 35000U);
}

/* TC5: Dao chieu va kiem tra quay ve dung vach 0 ban dau */
static void tc5_reverse(void) {
    xil_printf("\r\n=== TC5: Dao chieu dir=0 roi dir=1 (2048 buoc) ===\r\n");
    run_steps("Chieu thuan (dir=0)", 0x00U, DIV_200HZ, 2048U, 20000U);
    sleep(1);
    run_steps("Chieu nguoc (dir=1)", CTRL_DIR, DIV_200HZ, 2048U, 20000U);
}

/* TC6: Quet toc do tu 100 Hz den 1000 Hz (bam gio so sanh thoi gian & mat buoc) */
static void tc6_speed_sweep(void) {
    const u32 divs[4] = { DIV_100HZ, DIV_200HZ, DIV_500HZ, DIV_1000HZ };
    const char *labels[4] = {
        "100 Hz (ly thuyet 20.48s)",
        "200 Hz (ly thuyet 10.24s)",
        "500 Hz (ly thuyet 4.096s)",
        "1000 Hz (ly thuyet 2.048s - xem co rung/mat buoc khong)"
    };
    int i;
    xil_printf("\r\n=== TC6: Quet toc do (2048 buoc, mode=0) ===\r\n");
    for (i = 0; i < 4; i++) {
        run_steps(labels[i], 0x00U, divs[i], 2048U, 30000U);
        sleep(1);
    }
}

/* TC7: Che do chay lien tuc (cont=1) */
static void tc7_continuous(void) {
    xil_printf("\r\n=== TC7: Che do lien tuc (cont=1, mode=0, 200 Hz) ===\r\n");
    motor_stop();
    Xil_Out32(REG_SPEED, DIV_200HZ);
    Xil_Out32(REG_STEPS, 100U); /* Muc tieu nho de chung minh cont=1 bo qua target_steps */
    Xil_Out32(REG_CTRL, CTRL_EN | CTRL_CONT);

    sleep(3);
    print_status("CONT_3S");
    xil_printf("Nhan phim bat ky tren Tera Term de DUNG...\r\n");
    (void)inbyte();
    motor_stop();
    print_status("CONT_STOP");
}

/* TC8: Dung giua chung khi dang chay huu han */
static void tc8_abort_midrun(void) {
    xil_printf("\r\n=== TC8: Dung giua chung (dat 4096 buoc, cat EN sau 2 giay) ===\r\n");
    motor_stop();
    Xil_Out32(REG_SPEED, DIV_200HZ);
    Xil_Out32(REG_STEPS, 4096U);
    Xil_Out32(REG_CTRL, CTRL_EN);

    sleep(2);
    print_status("BEFORE_STOP");
    motor_stop();
    print_status("AFTER_STOP ");
}

/* TC9: Truong hop bien (target_steps=0 va xoa co done khi chay lan 2) */
static void tc9_edge_cases(void) {
    xil_printf("\r\n=== TC9: Truong hop bien ===\r\n");
    /* 9a: target_steps = 0 voi cont = 0 (timeout 2s de khong treo) */
    run_steps("9a: target_steps=0, cont=0", 0x00U, DIV_200HZ, 0U, 2000U);
    sleep(1);
    /* 9b: Kiem tra reset co done va step_cnt giua 2 lan chay lien tiep */
    run_steps("9b-1: 256 buoc lan 1", 0x00U, DIV_200HZ, 256U, 5000U);
    print_status("AFTER_STOP1");
    run_steps("9b-2: 128 buoc lan 2", 0x00U, DIV_200HZ, 128U, 5000U);
}

/* TC10: Kiem tra do ben / lap lai 5 chu ky thuan-nguoc */
static void tc10_endurance(void) {
    int k;
    xil_printf("\r\n=== TC10: Lap lai 5 chu ky thuan-nguoc (2048 buoc, ~333 Hz) ===\r\n");
    for (k = 1; k <= 5; k++) {
        xil_printf("\r\n--- Chu ky %d/5 ---\r\n", k);
        run_steps("Thuan", 0x00U, DIV_333HZ, 2048U, 15000U);
        usleep(300000);
        run_steps("Nguoc", CTRL_DIR, DIV_333HZ, 2048U, 15000U);
        usleep(300000);
    }
    xil_printf("Kiem tra lai vach 0 va do am vo motor/ULN2003.\r\n");
}

static void print_menu(void) {
    xil_printf("\r\n================================================\r\n");
    xil_printf(" MENU TEST STEPPER_IP (ARTY A7-35T + ULN2003)\r\n");
    xil_printf(" 1: TC1  - Doc/ghi thanh ghi AXI4-Lite\r\n");
    xil_printf(" 2: TC2  - Chuoi xung LED 5 Hz (mode=0 vs mode=1)\r\n");
    xil_printf(" 3: TC3  - Goc mode=0 (512 / 1024 / 2048 buoc)\r\n");
    xil_printf(" 4: TC4  - Goc mode=1 (1024 / 2048 / 4096 buoc)\r\n");
    xil_printf(" 5: TC5  - Dao chieu & quay ve vach 0\r\n");
    xil_printf(" 6: TC6  - Quet toc do (100/200/500/1000 Hz)\r\n");
    xil_printf(" 7: TC7  - Chay lien tuc (cont=1)\r\n");
    xil_printf(" 8: TC8  - Dung giua chung (abort)\r\n");
    xil_printf(" 9: TC9  - Truong hop bien (steps=0, reset done)\r\n");
    xil_printf(" 0: TC10 - Do ben 5 chu ky thuan-nguoc\r\n");
    xil_printf(" s: Doc thanh ghi STATUS hien tai\r\n");
    xil_printf(" x: Dung khan cap (CTRL = 0)\r\n");
    xil_printf(" m: Hien lai menu\r\n");
    xil_printf("================================================\r\n");
    xil_printf("Chon phim: ");
}

int main(void) {
    char c;

    motor_stop();
    xil_printf("\r\nKhoi dong test stepper_ip tai BASEADDR=0x%08x\r\n",
               (unsigned int)STEPPER_BASEADDR);
    print_menu();

    while (1) {
        c = inbyte();
        if (c == '\r' || c == '\n') {
            continue;
        }
        xil_printf("%c\r\n", c);

        switch (c) {
            case '1': tc1_reg_rw();       break;
            case '2': tc2_led_sequence(); break;
            case '3': tc3_angle_mode0();  break;
            case '4': tc4_angle_mode1();  break;
            case '5': tc5_reverse();      break;
            case '6': tc6_speed_sweep();  break;
            case '7': tc7_continuous();   break;
            case '8': tc8_abort_midrun(); break;
            case '9': tc9_edge_cases();   break;
            case '0': tc10_endurance();   break;
            case 's': print_status("NOW "); break;
            case 'x': motor_stop(); xil_printf("Da dung motor.\r\n"); break;
            case 'm': print_menu();       continue;
            default:  xil_printf("Phim khong hop le (bam m xem menu).\r\n"); break;
        }
        xil_printf("\r\nChon phim (m xem menu): ");
    }

    return 0;
}
