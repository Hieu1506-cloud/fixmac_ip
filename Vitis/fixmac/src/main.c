
/* De tai 7 - FIXMAC Q16.16
 * MicroBlaze - Vitis 2022.2
 * BRAM optimized - UART interactive
 */

#include "platform.h"
#include "xparameters.h"
#include "xil_io.h"
#include "xil_printf.h"
#include <stdint.h>

extern char inbyte(void);

#ifdef XPAR_FIXMAC_IP_0_S_AXI_BASEADDR
#define BASE XPAR_FIXMAC_IP_0_S_AXI_BASEADDR
#elif defined(XPAR_FIXMAC_IP_0_BASEADDR)
#define BASE XPAR_FIXMAC_IP_0_BASEADDR
#else
#define BASE 0xC0000000U
#endif

#define CTRL   (BASE + 0x00U)
#define REG_A  (BASE + 0x04U)
#define REG_B  (BASE + 0x08U)
#define ACC    (BASE + 0x0CU)
#define STATUS (BASE + 0x10U)

#define START 1U
#define CLEAR 2U
#define BUSY  1U
#define DONE  2U
#define SAT   4U

#define LIMIT 1000000U
#define RX_SIZE 64

/* In gia tri Q16.16 */
static void print_q(uint32_t raw)
{
    uint32_t mag = raw;

    if (raw & 0x80000000U) {
        xil_printf("-");
        mag = 0U - raw;
    }

    xil_printf("%d.%04d",
        (int)(mag >> 16),
        (int)(((mag & 65535U) * 10000U) >> 16));
}

/* Xoa ACC */
static int clear_acc(void)
{
    Xil_Out32(CTRL, CLEAR);

    for (unsigned i = 0; i < LIMIT; i++) {

        if ((Xil_In32(STATUS) &
             (BUSY | DONE | SAT)) == 0U &&
             Xil_In32(ACC) == 0U)
            return 1;
    }

    return 0;
}

/* Thuc hien MAC */
static int mac(int32_t a, int32_t b,
               uint32_t *result,
               uint32_t *status)
{
    Xil_Out32(REG_A, (uint32_t)a);
    Xil_Out32(REG_B, (uint32_t)b);
    Xil_Out32(CTRL, START);

    for (unsigned i = 0; i < LIMIT; i++) {

        *status = Xil_In32(STATUS);

        if ((*status & (BUSY | DONE)) == DONE) {

            *result = Xil_In32(ACC);
            return 1;
        }
    }

    return 0;
}

/* Cau truc test */
typedef struct {
    int reset_acc;
    int32_t a;
    int32_t b;
    int32_t expected;
    int sat;
} Test;

/* 9 test goc, dung hang so nguyen Q16.16 */
static const Test tests[] = {

    {1, 163840,  196608, 491520,  0},
    {0, 98304,   131072, 688128,  0},
    {0, -262144, 196608, -98304,  0},
    {0, -131072,-131072, 163840,  0},
    {0, 0,       786432, 163840,  0},
    {1, 32768,   16384,  8192,    0},
    {1, 1966080000, 131072, INT32_MAX, 1},
    {1,-1966080000, 131072, INT32_MIN, 1},
    {1, 65536,   65536,  65536,   0}
};

/* Chay lai 9 test */
static void run_tests(void)
{
    int passed = 0;
    const int count =
        sizeof(tests) / sizeof(tests[0]);

    xil_printf("\r\n===== AUTO TEST =====\r\n");

    for (int i = 0; i < count; i++) {

        const Test *t = &tests[i];

        uint32_t value = 0;
        uint32_t status = 0;

        if (t->reset_acc && !clear_acc()) {

            xil_printf("FAIL CLEAR\r\n");
            break;
        }

        if (!mac(t->a, t->b, &value, &status)) {

            xil_printf("MAC TIMEOUT\r\n");
            break;
        }

        int sat = (status & SAT) != 0U;

        int ok =
            (value == (uint32_t)t->expected &&
             sat == t->sat);

        xil_printf("[%d] %s A=",
            i + 1,
            t->reset_acc ? "CLEAR" : "KEEP");

        print_q((uint32_t)t->a);

        xil_printf(" B=");
        print_q((uint32_t)t->b);

        xil_printf(" ACC=");
        print_q(value);

        xil_printf(" (0x%08x) SAT=%d %s\r\n",
            (unsigned)value,
            sat,
            ok ? "PASS" : "FAIL");

        passed += ok;
    }

    xil_printf("RESULT %d/%d\r\n",
               passed, count);
}

/* So sanh hai chuoi, khong dung strcmp */
static int str_equal(const char *a,
                     const char *b)
{
    while (*a && *b) {

        if (*a != *b)
            return 0;

        a++;
        b++;
    }

    return *a == *b;
}

/* Kiem tra ky tu so */
static int is_digit(char c)
{
    return c >= '0' && c <= '9';
}

/* Bo qua khoang trang */
static const char *skip_space(const char *p)
{
    while (*p == ' ' || *p == '\t')
        p++;

    return p;
}

/* Chuyen chuoi thap phan sang Q16.16.
 * Khong dung float, double, strtod.
 * Chap nhan toi da 9 chu so sau dau cham.
 */
static int parse_q(const char **input,
                   int32_t *result)
{
    const char *p = skip_space(*input);

    uint32_t integer = 0;
    uint32_t fraction = 0;
    uint32_t scale = 1;
    uint32_t frac_q = 0;
    uint32_t raw;

    int negative = 0;
    int digits = 0;
    int frac_digits = 0;

    if (*p == '-') {
        negative = 1;
        p++;
    }
    else if (*p == '+') {
        p++;
    }

    /* Phan nguyen */
    while (is_digit(*p)) {

        uint32_t d = (uint32_t)(*p - '0');

        if (integer > 3276U)
            return 0;

        integer = integer * 10U + d;

        if (integer > 32768U)
            return 0;

        digits++;
        p++;
    }

    /* Phan thap phan */
    if (*p == '.') {

        p++;

        while (is_digit(*p)) {

            if (frac_digits >= 9)
                return 0;

            fraction =
                fraction * 10U +
                (uint32_t)(*p - '0');

            scale *= 10U;

            frac_digits++;
            digits++;
            p++;
        }
    }

    if (digits == 0)
        return 0;

    if (*p != '\0' &&
        *p != ' ' &&
        *p != '\t')
        return 0;

    /* Kiem tra gioi han Q16.16 */
    if (integer == 32768U) {

        if (!negative || fraction != 0U)
            return 0;
    }

    /* Gioi han duong chinh xac:
       32767 + 65535/65536 */
    if (!negative && integer == 32767U) {

        if ((scale - fraction) <
            ((scale + 65535U) >> 16))
            return 0;
    }

    /* Chuyen phan le thanh 16 bit nhi phan.
       Khong can phep chia 64 bit. */
    for (int i = 0; i < 16; i++) {

        fraction <<= 1;
        frac_q <<= 1;

        if (fraction >= scale) {

            fraction -= scale;
            frac_q |= 1U;
        }
    }

    raw = (integer << 16) | frac_q;

    if (negative)
        raw = 0U - raw;

    *result = (int32_t)raw;
    *input = p;

    return 1;
}

/* Hien thi ACC */
static void show_acc(void)
{
    uint32_t value = Xil_In32(ACC);
    uint32_t status = Xil_In32(STATUS);

    xil_printf("ACC = ");

    print_q(value);

    xil_printf(" (0x%08x) SAT=%d\r\n",
        (unsigned)value,
        (status & SAT) ? 1 : 0);
}

/* Hien thi STATUS */
static void show_status(void)
{
    uint32_t s = Xil_In32(STATUS);

    xil_printf("STATUS = 0x%08x\r\n",
               (unsigned)s);

    xil_printf("BUSY = %d\r\n",
               (s & BUSY) ? 1 : 0);

    xil_printf("DONE = %d\r\n",
               (s & DONE) ? 1 : 0);

    xil_printf("SAT  = %d\r\n",
               (s & SAT) ? 1 : 0);
}

/* Danh sach lenh */
static void show_help(void)
{
    xil_printf("\r\n===== COMMANDS =====\r\n");
    xil_printf("mac A B : ACC = ACC + A*B\r\n");
    xil_printf("clear   : Clear ACC\r\n");
    xil_printf("acc     : Read ACC\r\n");
    xil_printf("status  : Read STATUS\r\n");
    xil_printf("test    : Run auto tests\r\n");
    xil_printf("help    : Show commands\r\n");
}

/* Nhan lenh tu UART */
static void uart_readline(char *buf)
{
    int index = 0;
    int overflow = 0;

    while (1) {

        char c = inbyte();

        if (c == '\r' || c == '\n') {

            if (index == 0 && !overflow)
                continue;

            xil_printf("\r\n");

            if (overflow) {

                buf[0] = '\0';
                xil_printf("Command too long\r\n");
            }
            else {
                buf[index] = '\0';
            }

            return;
        }

        if (c == 8 || c == 127) {

            if (index > 0 && !overflow) {

                index--;
                xil_printf("\b \b");
            }

            continue;
        }

        if (c >= 32 && c <= 126) {

            if (index < RX_SIZE - 1 &&
                !overflow) {

                buf[index++] = c;
                xil_printf("%c", c);
            }
            else {
                overflow = 1;
            }
        }
    }
}

/* Xu ly lenh */
static void process_command(char *cmd)
{
    const char *p;
    char *end = cmd;

    /* Bo khoang trang cuoi dong */
    while (*end)
        end++;

    while (end > cmd &&
          (end[-1] == ' ' || end[-1] == '\t')) {

        *--end = '\0';
    }

    p = skip_space(cmd);

    if (*p == '\0')
        return;

    if (str_equal(p, "clear")) {

        if (clear_acc()) {

            xil_printf("ACC cleared\r\n");
            show_acc();
        }
        else {
            xil_printf("CLEAR TIMEOUT\r\n");
        }
    }

    else if (str_equal(p, "acc")) {

        show_acc();
    }

    else if (str_equal(p, "status")) {

        show_status();
    }

    else if (str_equal(p, "test")) {

        run_tests();

        if (!clear_acc())
            xil_printf("CLEAR TIMEOUT\r\n");
    }

    else if (str_equal(p, "help")) {

        show_help();
    }

    else if (p[0] == 'm' &&
             p[1] == 'a' &&
             p[2] == 'c' &&
             (p[3] == ' ' || p[3] == '\t')) {

        int32_t a, b;
        uint32_t value = 0;
        uint32_t status = 0;

        p += 3;

        if (!parse_q(&p, &a) ||
            !parse_q(&p, &b)) {

            xil_printf("Invalid A or B\r\n");
            xil_printf("Usage: mac 3.5 4\r\n");
            return;
        }

        p = skip_space(p);

        if (*p != '\0') {

            xil_printf("Usage: mac A B\r\n");
            return;
        }

        if (!mac(a, b, &value, &status)) {

            xil_printf("MAC TIMEOUT\r\n");
            return;
        }

        xil_printf("A = ");
        print_q((uint32_t)a);

        xil_printf("\r\nB = ");
        print_q((uint32_t)b);

        xil_printf("\r\nACC = ");
        print_q(value);

        xil_printf(" (0x%08x) SAT=%d\r\n",
            (unsigned)value,
            (status & SAT) ? 1 : 0);
    }

    else {

        xil_printf("Unknown command\r\n");
        xil_printf("Type help\r\n");
    }
}

/* MAIN */
int main(void)
{
    char rx_buffer[RX_SIZE];

    init_platform();

    xil_printf("\r\nFIXMAC Q16.16\r\n");

    xil_printf("BASE = 0x%08x\r\n",
               (unsigned)BASE);

    run_tests();

    if (!clear_acc())
        xil_printf("CLEAR TIMEOUT\r\n");

    show_help();

    xil_printf("\r\nREADY FOR USER INPUT\r\n");

    while (1) {

        xil_printf("\r\nFIXMAC> ");

        uart_readline(rx_buffer);

        process_command(rx_buffer);
    }
}
