#ifndef _CPU_PRV_H
#define _CPU_PRV_H

#define CPU_FLAG_C_MASK         0b00000001
#define CPU_FLAG_Z_MASK         0b00000010
#define CPU_FLAG_I_MASK         0b00000100
#define CPU_FLAG_D_MASK         0b00001000
#define CPU_FLAG_B_MASK         0b00010000
#define CPU_FLAG_1_MASK         0b00100000
#define CPU_FLAG_V_MASK         0b01000000
#define CPU_FLAG_N_MASK         0b10000000

#define CPU_IS_SET_FLAG_C(_fl)  ( ((_fl) & CPU_FLAG_C_MASK) == 0 ? false : true )
#define CPU_IS_SET_FLAG_Z(_fl)  ( ((_fl) & CPU_FLAG_Z_MASK) == 0 ? false : true )
#define CPU_IS_SET_FLAG_N(_fl)  ( ((_fl) & CPU_FLAG_N_MASK) == 0 ? false : true )
#define CPU_IS_SET_FLAG_V(_fl)  ( ((_fl) & CPU_FLAG_V_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_V(_fl)     ( _fl = _fl | CPU_FLAG_V_MASK )
#define CPU_CLR_FLAG_V(_fl)     ( _fl = _fl & ~(CPU_FLAG_V_MASK) )

#define CPU_SET_FLAG_N(_fl)     ( _fl = _fl | CPU_FLAG_N_MASK )
#define CPU_CLR_FLAG_N(_fl)     ( _fl = _fl & ~(CPU_FLAG_N_MASK) )

#define CPU_SET_FLAG_C(_fl)     ( _fl = _fl | CPU_FLAG_C_MASK )
#define CPU_CLR_FLAG_C(_fl)     ( _fl = _fl & ~(CPU_FLAG_C_MASK) )

#define CPU_SET_FLAG_I(_fl)     ( _fl = _fl | CPU_FLAG_I_MASK )
#define CPU_CLR_FLAG_I(_fl)     ( _fl = _fl & ~(CPU_FLAG_I_MASK) )

#define CPU_SET_FLAG_D(_fl)     ( _fl = _fl | CPU_FLAG_D_MASK )
#define CPU_CLR_FLAG_D(_fl)     ( _fl = _fl & ~(CPU_FLAG_D_MASK) )



/*
 *  Pin out
 *         .--\/--.
 *  AD1 <- |01  40| -- +5V
 *  AD2 <- |02  39| -> OUT0
 * /RST -> |03  38| -> OUT1
 *  A00 <- |04  37| -> OUT2
 *  A01 <- |05  36| -> /OE1
 *  A02 <- |06  35| -> /OE2
 *  A03 <- |07  34| -> R/W
 *  A04 <- |08  33| <- /NMI
 *  A05 <- |09  32| <- /IRQ
 *  A06 <- |10  31| -> M2
 *  A07 <- |11  30| <- TST (usually GND)
 *  A08 <- |12  29| <- CLK
 *  A09 <- |13  28| <> D0
 *  A10 <- |14  27| <> D1
 *  A11 <- |15  26| <> D2
 *  A12 <- |16  25| <> D3
 *  A13 <- |17  24| <> D4
 *  A14 <- |18  23| <> D5
 *  A15 <- |19  22| <> D6
 *  GND -- |20  21| <> D7
 *         `------'
 */
typedef struct
{
    uint16_t    ad1;
    uint16_t    ad2;
    bool        nRst;
    bool        out0;
    bool        out1;
    bool        out2;
    bool        nOe1;
    bool        nOe2;
    bool        rw;
    bool        nNMI;
    bool        nIRQ;
    bool        m2;
    bool        tst;
    bool        clk;
    uint16_t    addr;
    uint8_t     data;
} cpu_interface_t;

typedef enum
{
    CLK_EDGE_NONE = 0,
    CLK_EDGE_RISING,
    CLK_EDGE_FALLING
} cpu_clk_edge_t;

typedef struct
{
    bool            prev_clk;
    uint8_t         ticks;
    uint8_t         cur_cycles_instr;
} cpu_clk_t;

typedef enum
{
    ADDR_MODE_NONE,
    ADDR_MODE_A,
    ADDR_MODE_ABS,
    ADDR_MODE_ABS_X,
    ADDR_MODE_ABS_Y,
    ADDR_MODE_IMM,
    ADDR_MODE_IMPL,
    ADDR_MODE_IND,
    ADDR_MODE_X_IND,
    ADDR_MODE_IND_Y,
    ADDR_MODE_REL,
    ADDR_MODE_ZPG,
    ADDR_MODE_ZPG_X,
    ADDR_MODE_ZPG_Y,
    ADDR_MODE_ZPG_IND,
    ADDR_MODE_ABS_X_IND
} cpu_addr_mode_t;

typedef struct
{
    uint8_t  reg_A;     /* Accumulator */
    uint8_t  reg_P;     /* Status Register */
    uint16_t reg_PC;    /* Program Counter */
    uint8_t  reg_S;     /* Stack Pointer */
    uint8_t  reg_X;     /* X Index */
    uint8_t  reg_Y;     /* Y Index */
} cpu_regs_t;

typedef struct
{
    cpu_regs_t      regs;
    cpu_clk_t       clk;
    // uint8_t         pd_register;    /* Predecode register (PD) */
    uint8_t         ir_register;    /* Instruction register (IR) */
    uint8_t         t_state;
    uint8_t         abh_register;   /* Address bus high register (ABH) */
    uint8_t         abl_register;   /* Address bus low register (ABL) */
    uint8_t         dl_register;    /* Input Data Latch (DL) */
    bool            rw;
    bool            is_reset;
} cpu_dev_t;

typedef void (*cpu_op_func_t)(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);

typedef struct
{
    const char      *mnemonic;
    cpu_addr_mode_t addr_mode;
    bool            is_rmw;
    cpu_op_func_t   execute;
} cpu_instr_t;

void CpuOpAdc(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpAnd(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpAsl(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpBcx(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpBit(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpBrk(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpClx(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpCmp(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpDec(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
void CpuOpDex(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);

/*
 * cpu_instr_t cpu_instr_wcd_65c02[0xFF] =
 * {
 *     *  _0                             _1                              _2                                _3                             _4                              _5                              _6                              _7                            _8                             _9                              _A                             _B                             _C                                  _D                              _E                              _F                     *
 *     {"BRK", ADDR_MODE_IMPL, 1, 7}, {"ORA", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"TSB", ADDR_MODE_ZPG,   2, 5}, {"ORA", ADDR_MODE_ZPG,   2, 3}, {"ASL", ADDR_MODE_ZPG,   2, 5}, {"RB0", ADDR_MODE_ZPG, 2, 5}, {"PHP", ADDR_MODE_IMPL, 1, 3}, {"ORA", ADDR_MODE_IMM,   2, 2}, {"ASL", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"TSB", ADDR_MODE_ABS,       3, 6}, {"ORA", ADDR_MODE_ABS,   3, 4}, {"ASL", ADDR_MODE_ABS,   3, 6}, {"BR0", ADDR_MODE_REL, 2, 5},
 *     {"BPL", ADDR_MODE_REL,  2, 2}, {"ORA", ADDR_MODE_IND_Y, 2, 5}, {"ORA", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"TRB", ADDR_MODE_ZPG,   2, 5}, {"ORA", ADDR_MODE_ZPG_X, 2, 4}, {"ASL", ADDR_MODE_ZPG_X, 2, 6}, {"RB1", ADDR_MODE_ZPG, 2, 5}, {"CLC", ADDR_MODE_IMPL, 1, 2}, {"ORA", ADDR_MODE_ABS_Y, 3, 4}, {"INC", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"TRB", ADDR_MODE_ABS,       3, 6}, {"ORA", ADDR_MODE_ABS_X, 3, 4}, {"ASL", ADDR_MODE_ABS_X, 3, 7}, {"BR1", ADDR_MODE_REL, 2, 5},
 *     {"JSR", ADDR_MODE_ABS,  3, 6}, {"AND", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ZPG,   2, 3}, {"AND", ADDR_MODE_ZPG,   2, 3}, {"ROL", ADDR_MODE_ZPG,   2, 5}, {"RB2", ADDR_MODE_ZPG, 2, 5}, {"PLP", ADDR_MODE_IMPL, 1, 4}, {"AND", ADDR_MODE_IMM,   2, 2}, {"ROL", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ABS,       3, 4}, {"AND", ADDR_MODE_ABS,   3, 4}, {"ROL", ADDR_MODE_ABS,   3, 6}, {"BR2", ADDR_MODE_REL, 2, 5},
 *     {"BMI", ADDR_MODE_REL,  2, 2}, {"AND", ADDR_MODE_IND_Y, 2, 5}, {"AND", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ZPG_X, 2, 4}, {"AND", ADDR_MODE_ZPG_X, 2, 4}, {"ROL", ADDR_MODE_ZPG_X, 2, 6}, {"RB3", ADDR_MODE_ZPG, 2, 5}, {"SEC", ADDR_MODE_IMPL, 1, 2}, {"AND", ADDR_MODE_ABS_Y, 3, 4}, {"DEC", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ABS_X,     3, 4}, {"AND", ADDR_MODE_ABS_X, 3, 4}, {"ROL", ADDR_MODE_ABS_X, 3, 7}, {"BR3", ADDR_MODE_REL, 2, 5},
 *     {"RTI", ADDR_MODE_IMPL, 1, 6}, {"EOR", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"EOR", ADDR_MODE_ZPG,   2, 3}, {"LSR", ADDR_MODE_ZPG,   2, 5}, {"RB4", ADDR_MODE_ZPG, 2, 5}, {"PHA", ADDR_MODE_IMPL, 1, 3}, {"EOR", ADDR_MODE_IMM,   2, 2}, {"LSR", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"JMP", ADDR_MODE_ABS,       3, 3}, {"EOR", ADDR_MODE_ABS,   3, 4}, {"LSR", ADDR_MODE_ABS,   3, 6}, {"BR4", ADDR_MODE_REL, 2, 5},
 *     {"BVC", ADDR_MODE_REL,  2, 2}, {"EOR", ADDR_MODE_IND_Y, 2, 5}, {"EOR", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"EOR", ADDR_MODE_ZPG_X, 2, 4}, {"LSR", ADDR_MODE_ZPG_X, 2, 6}, {"RB5", ADDR_MODE_ZPG, 2, 5}, {"CLI", ADDR_MODE_IMPL, 1, 2}, {"EOR", ADDR_MODE_ABS_Y, 3, 4}, {"PHY", ADDR_MODE_IMPL, 1, 3}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,      0, 0}, {"EOR", ADDR_MODE_ABS_X, 3, 4}, {"LSR", ADDR_MODE_ABS_X, 3, 7}, {"BR5", ADDR_MODE_REL, 2, 5},
 *     {"RTS", ADDR_MODE_IMPL, 1, 6}, {"ADC", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"STZ", ADDR_MODE_ZPG,   2, 3}, {"ADC", ADDR_MODE_ZPG,   2, 3}, {"ROR", ADDR_MODE_ZPG,   2, 5}, {"RB6", ADDR_MODE_ZPG, 2, 5}, {"PLA", ADDR_MODE_IMPL, 1, 4}, {"ADC", ADDR_MODE_IMM,   2, 2}, {"ROR", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"JMP", ADDR_MODE_IND,       3, 5}, {"ADC", ADDR_MODE_ABS,   3, 4}, {"ROR", ADDR_MODE_ABS,   3, 6}, {"BR6", ADDR_MODE_REL, 2, 5},
 *     {"BVS", ADDR_MODE_REL,  2, 2}, {"ADC", ADDR_MODE_IND_Y, 2, 5}, {"ADC", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"STZ", ADDR_MODE_ZPG_X, 2, 4}, {"ADC", ADDR_MODE_ZPG_X, 2, 4}, {"ROR", ADDR_MODE_ZPG_X, 2, 6}, {"RB7", ADDR_MODE_ZPG, 2, 5}, {"SEI", ADDR_MODE_IMPL, 1, 2}, {"ADC", ADDR_MODE_ABS_Y, 3, 4}, {"PLY", ADDR_MODE_IMPL, 1, 4}, {"???", ADDR_MODE_NONE, 0, 0}, {"JMP", ADDR_MODE_ABS_X_IND, 3, 6}, {"ADC", ADDR_MODE_ABS_X, 3, 4}, {"ROR", ADDR_MODE_ABS_X, 3, 7}, {"BR7", ADDR_MODE_REL, 2, 5},
 *     {"BRA", ADDR_MODE_REL,  2, 3}, {"STA", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"STY", ADDR_MODE_ZPG,   2, 3}, {"STA", ADDR_MODE_ZPG,   2, 3}, {"STX", ADDR_MODE_ZPG,   2, 3}, {"SB0", ADDR_MODE_ZPG, 2, 5}, {"DEY", ADDR_MODE_IMPL, 1, 2}, {"BIT", ADDR_MODE_IMM,   3, 2}, {"TXA", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"STY", ADDR_MODE_ABS,       3, 4}, {"STA", ADDR_MODE_ABS,   3, 4}, {"STX", ADDR_MODE_ABS,   3, 4}, {"BS0", ADDR_MODE_REL, 2, 5},
 *     {"BCC", ADDR_MODE_REL,  2, 2}, {"STA", ADDR_MODE_IND_Y, 2, 6}, {"STA", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"STY", ADDR_MODE_ZPG_X, 2, 4}, {"STA", ADDR_MODE_ZPG_X, 2, 4}, {"STX", ADDR_MODE_ZPG_Y, 2, 4}, {"SB1", ADDR_MODE_ZPG, 2, 5}, {"TYA", ADDR_MODE_IMPL, 1, 2}, {"STA", ADDR_MODE_ABS_Y, 3, 5}, {"TXS", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"STZ", ADDR_MODE_ABS,       3, 4}, {"STA", ADDR_MODE_ABS_X, 3, 5}, {"STZ", ADDR_MODE_ABS_X, 3, 4}, {"BS1", ADDR_MODE_REL, 2, 5},
 *     {"LDY", ADDR_MODE_IMM,  2, 2}, {"LDA", ADDR_MODE_X_IND, 2, 6}, {"LDX", ADDR_MODE_IMM,     2, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ZPG,   2, 3}, {"LDA", ADDR_MODE_ZPG,   2, 3}, {"LDX", ADDR_MODE_ZPG,   2, 3}, {"SB2", ADDR_MODE_ZPG, 2, 5}, {"TAY", ADDR_MODE_IMPL, 1, 2}, {"LDA", ADDR_MODE_IMM,   2, 2}, {"TAX", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ABS,       3, 4}, {"LDA", ADDR_MODE_ABS,   3, 4}, {"LDX", ADDR_MODE_ABS,   3, 4}, {"BS2", ADDR_MODE_REL, 2, 5},
 *     {"BCS", ADDR_MODE_REL,  2, 2}, {"LDA", ADDR_MODE_IND_Y, 2, 5}, {"LDA", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ZPG_X, 2, 4}, {"LDA", ADDR_MODE_ZPG_X, 2, 4}, {"LDX", ADDR_MODE_ZPG_Y, 2, 4}, {"SB3", ADDR_MODE_ZPG, 2, 5}, {"CLV", ADDR_MODE_IMPL, 1, 2}, {"LDA", ADDR_MODE_ABS_Y, 3, 4}, {"TSX", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ABS_X,     3, 4}, {"LDA", ADDR_MODE_ABS_X, 3, 4}, {"LDX", ADDR_MODE_ABS_Y, 3, 4}, {"BS3", ADDR_MODE_REL, 2, 5},
 *     {"CPY", ADDR_MODE_IMM,  2, 2}, {"CMP", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"CPY", ADDR_MODE_ZPG,   2, 3}, {"CMP", ADDR_MODE_ZPG,   2, 3}, {"DEC", ADDR_MODE_ZPG,   2, 5}, {"SB4", ADDR_MODE_ZPG, 2, 5}, {"INY", ADDR_MODE_IMPL, 1, 2}, {"CMP", ADDR_MODE_IMM,   2, 2}, {"DEX", ADDR_MODE_IMPL, 1, 2}, {"WAI", ADDR_MODE_IMPL, 1, 3}, {"CPY", ADDR_MODE_ABS,       3, 4}, {"CMP", ADDR_MODE_ABS,   3, 4}, {"DEC", ADDR_MODE_ABS,   3, 6}, {"BS4", ADDR_MODE_REL, 2, 5},
 *     {"BNE", ADDR_MODE_REL,  2, 2}, {"CMP", ADDR_MODE_IND_Y, 2, 5}, {"CMP", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"CMP", ADDR_MODE_ZPG_X, 2, 4}, {"DEC", ADDR_MODE_ZPG_X, 2, 6}, {"SB5", ADDR_MODE_ZPG, 2, 5}, {"CLD", ADDR_MODE_IMPL, 1, 2}, {"CMP", ADDR_MODE_ABS_Y, 3, 4}, {"PHX", ADDR_MODE_IMPL, 1, 3}, {"STP", ADDR_MODE_IMPL, 1, 3}, {"???", ADDR_MODE_NONE,      0, 0}, {"CMP", ADDR_MODE_ABS_X, 3, 4}, {"DEC", ADDR_MODE_ABS_X, 3, 7}, {"BS5", ADDR_MODE_REL, 2, 5},
 *     {"CPX", ADDR_MODE_IMM,  2, 2}, {"SBC", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"CPX", ADDR_MODE_ZPG,   2, 3}, {"SBC", ADDR_MODE_ZPG,   2, 3}, {"INC", ADDR_MODE_ZPG,   2, 5}, {"SB6", ADDR_MODE_ZPG, 2, 5}, {"INX", ADDR_MODE_IMPL, 1, 2}, {"SBC", ADDR_MODE_IMM,   2, 2}, {"NOP", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"CPX", ADDR_MODE_ABS,       3, 4}, {"SBC", ADDR_MODE_ABS,   3, 4}, {"INC", ADDR_MODE_ABS,   3, 6}, {"BS6", ADDR_MODE_REL, 2, 5},
 *     {"BEQ", ADDR_MODE_REL,  2, 2}, {"SBC", ADDR_MODE_IND_Y, 2, 5}, {"SBC", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"SBC", ADDR_MODE_ZPG_X, 2, 4}, {"INC", ADDR_MODE_ZPG_X, 2, 6}, {"SB7", ADDR_MODE_ZPG, 2, 5}, {"SED", ADDR_MODE_IMPL, 1, 2}, {"SBC", ADDR_MODE_ABS_Y, 3, 4}, {"PLX", ADDR_MODE_IMPL, 1, 4}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,      0, 0}, {"SBC", ADDR_MODE_ABS_X, 3, 4}, {"INC", ADDR_MODE_ABS_X, 3, 7}, {"BS7", ADDR_MODE_REL, 2, 5},
 * }
 */

const cpu_instr_t cpu_instr_nmos[256] =
{
    [0x69] = {"ADC", ADDR_MODE_IMM,   false, CpuOpAdc},
    [0x65] = {"ADC", ADDR_MODE_ZPG,   false, CpuOpAdc},
    [0x75] = {"ADC", ADDR_MODE_ZPG_X, false, CpuOpAdc},
    [0x6D] = {"ADC", ADDR_MODE_ABS,   false, CpuOpAdc},
    [0x7D] = {"ADC", ADDR_MODE_ABS_X, false, CpuOpAdc},
    [0x79] = {"ADC", ADDR_MODE_ABS_Y, false, CpuOpAdc},
    [0x61] = {"ADC", ADDR_MODE_X_IND, false, CpuOpAdc},
    [0x71] = {"ADC", ADDR_MODE_IND_Y, false, CpuOpAdc},

    [0xE9] = {"SBC", ADDR_MODE_IMM,   false, CpuOpAdc},
    [0xE5] = {"SBC", ADDR_MODE_ZPG,   false, CpuOpAdc},
    [0xF5] = {"SBC", ADDR_MODE_ZPG_X, false, CpuOpAdc},
    [0xED] = {"SBC", ADDR_MODE_ABS,   false, CpuOpAdc},
    [0xFD] = {"SBC", ADDR_MODE_ABS_X, false, CpuOpAdc},
    [0xF9] = {"SBC", ADDR_MODE_ABS_Y, false, CpuOpAdc},
    [0xE1] = {"SBC", ADDR_MODE_X_IND, false, CpuOpAdc},
    [0xF1] = {"SBC", ADDR_MODE_IND_Y, false, CpuOpAdc},

    [0x29] = {"AND", ADDR_MODE_IMM,   false, CpuOpAnd},
    [0x25] = {"AND", ADDR_MODE_ZPG,   false, CpuOpAnd},
    [0x35] = {"AND", ADDR_MODE_ZPG_X, false, CpuOpAnd},
    [0x2D] = {"AND", ADDR_MODE_ABS,   false, CpuOpAnd},
    [0x3D] = {"AND", ADDR_MODE_ABS_X, false, CpuOpAnd},
    [0x39] = {"AND", ADDR_MODE_ABS_Y, false, CpuOpAnd},
    [0x21] = {"AND", ADDR_MODE_X_IND, false, CpuOpAnd},
    [0x31] = {"AND", ADDR_MODE_IND_Y, false, CpuOpAnd},

    [0x49] = {"EOR", ADDR_MODE_IMM,   false, CpuOpAnd},
    [0x45] = {"EOR", ADDR_MODE_ZPG,   false, CpuOpAnd},
    [0x55] = {"EOR", ADDR_MODE_ZPG_X, false, CpuOpAnd},
    [0x4D] = {"EOR", ADDR_MODE_ABS,   false, CpuOpAnd},
    [0x5D] = {"EOR", ADDR_MODE_ABS_X, false, CpuOpAnd},
    [0x59] = {"EOR", ADDR_MODE_ABS_Y, false, CpuOpAnd},
    [0x41] = {"EOR", ADDR_MODE_X_IND, false, CpuOpAnd},
    [0x51] = {"EOR", ADDR_MODE_IND_Y, false, CpuOpAnd},

    [0x09] = {"ORA", ADDR_MODE_IMM,   false, CpuOpAnd},
    [0x05] = {"ORA", ADDR_MODE_ZPG,   false, CpuOpAnd},
    [0x15] = {"ORA", ADDR_MODE_ZPG_X, false, CpuOpAnd},
    [0x0D] = {"ORA", ADDR_MODE_ABS,   false, CpuOpAnd},
    [0x1D] = {"ORA", ADDR_MODE_ABS_X, false, CpuOpAnd},
    [0x19] = {"ORA", ADDR_MODE_ABS_Y, false, CpuOpAnd},
    [0x01] = {"ORA", ADDR_MODE_X_IND, false, CpuOpAnd},
    [0x11] = {"ORA", ADDR_MODE_IND_Y, false, CpuOpAnd},

    [0x0A] = {"ASL", ADDR_MODE_A,     false, CpuOpAsl},
    [0x06] = {"ASL", ADDR_MODE_ZPG,   true,  CpuOpAsl},
    [0x16] = {"ASL", ADDR_MODE_ZPG_X, true,  CpuOpAsl},
    [0x0E] = {"ASL", ADDR_MODE_ABS,   true,  CpuOpAsl},
    [0x1E] = {"ASL", ADDR_MODE_ABS_X, true,  CpuOpAsl},

    [0x4A] = {"LSR", ADDR_MODE_A,     false, CpuOpAsl},
    [0x46] = {"LSR", ADDR_MODE_ZPG,   true,  CpuOpAsl},
    [0x56] = {"LSR", ADDR_MODE_ZPG_X, true,  CpuOpAsl},
    [0x4E] = {"LSR", ADDR_MODE_ABS,   true,  CpuOpAsl},
    [0x5E] = {"LSR", ADDR_MODE_ABS_X, true,  CpuOpAsl},

    [0x2A] = {"ROL", ADDR_MODE_A,     false, CpuOpAsl},
    [0x26] = {"ROL", ADDR_MODE_ZPG,   true,  CpuOpAsl},
    [0x36] = {"ROL", ADDR_MODE_ZPG_X, true,  CpuOpAsl},
    [0x2E] = {"ROL", ADDR_MODE_ABS,   true,  CpuOpAsl},
    [0x3E] = {"ROL", ADDR_MODE_ABS_X, true,  CpuOpAsl},

    [0x6A] = {"ROR", ADDR_MODE_A,     false, CpuOpAsl},
    [0x66] = {"ROR", ADDR_MODE_ZPG,   true,  CpuOpAsl},
    [0x76] = {"ROR", ADDR_MODE_ZPG_X, true,  CpuOpAsl},
    [0x6E] = {"ROR", ADDR_MODE_ABS,   true,  CpuOpAsl},
    [0x7E] = {"ROR", ADDR_MODE_ABS_X, true,  CpuOpAsl},

    [0x90] = {"BCC", ADDR_MODE_REL,   false, CpuOpBcx},
    [0xB0] = {"BCS", ADDR_MODE_REL,   false, CpuOpBcx},
    [0xF0] = {"BEQ", ADDR_MODE_REL,   false, CpuOpBcx},
    [0x30] = {"BMI", ADDR_MODE_REL,   false, CpuOpBcx},
    [0xD0] = {"BNE", ADDR_MODE_REL,   false, CpuOpBcx},
    [0x10] = {"BPL", ADDR_MODE_REL,   false, CpuOpBcx},
    [0x50] = {"BVC", ADDR_MODE_REL,   false, CpuOpBcx},
    [0x70] = {"BVS", ADDR_MODE_REL,   false, CpuOpBcx},

    [0x24] = {"BIT", ADDR_MODE_ZPG,   false, CpuOpBit},
    [0x2C] = {"BIT", ADDR_MODE_ABS,   false, CpuOpBit},

    [0x18] = {"CLC", ADDR_MODE_IMPL,  false, CpuOpClx},
    [0xD8] = {"CLD", ADDR_MODE_IMPL,  false, CpuOpClx},
    [0x58] = {"CLI", ADDR_MODE_IMPL,  false, CpuOpClx},
    [0xB8] = {"CLV", ADDR_MODE_IMPL,  false, CpuOpClx},
    [0x38] = {"SEC", ADDR_MODE_IMPL,  false, CpuOpClx},
    [0xF8] = {"SED", ADDR_MODE_IMPL,  false, CpuOpClx},
    [0x78] = {"SEI", ADDR_MODE_IMPL,  false, CpuOpClx},

    [0xC9] = {"CMP", ADDR_MODE_IMM,   false, CpuOpCmp},
    [0xC5] = {"CMP", ADDR_MODE_ZPG,   false, CpuOpCmp},
    [0xD5] = {"CMP", ADDR_MODE_ZPG_X, false, CpuOpCmp},
    [0xCD] = {"CMP", ADDR_MODE_ABS,   false, CpuOpCmp},
    [0xDD] = {"CMP", ADDR_MODE_ABS_X, false, CpuOpCmp},
    [0xD9] = {"CMP", ADDR_MODE_ABS_Y, false, CpuOpCmp},
    [0xC1] = {"CMP", ADDR_MODE_X_IND, false, CpuOpCmp},
    [0xD1] = {"CMP", ADDR_MODE_IND_Y, false, CpuOpCmp},

    [0xE0] = {"CPX", ADDR_MODE_IMM,   false, CpuOpCmp},
    [0xE4] = {"CPX", ADDR_MODE_ZPG,   false, CpuOpCmp},
    [0xEC] = {"CPX", ADDR_MODE_ABS,   false, CpuOpCmp},

    [0xC0] = {"CPY", ADDR_MODE_IMM,   false, CpuOpCmp},
    [0xC4] = {"CPY", ADDR_MODE_ZPG,   false, CpuOpCmp},
    [0xCC] = {"CPY", ADDR_MODE_ABS,   false, CpuOpCmp},

    [0xC6] = {"DEC", ADDR_MODE_ZPG,   true,  CpuOpDec},
    [0xD6] = {"DEC", ADDR_MODE_ZPG_X, true,  CpuOpDec},
    [0xCE] = {"DEC", ADDR_MODE_ABS,   true,  CpuOpDec},
    [0xDE] = {"DEC", ADDR_MODE_ABS_X, true,  CpuOpDec},

    [0xE6] = {"INC", ADDR_MODE_ZPG,   true,  CpuOpDec},
    [0xF6] = {"INC", ADDR_MODE_ZPG_X, true,  CpuOpDec},
    [0xEE] = {"INC", ADDR_MODE_ABS,   true,  CpuOpDec},
    [0xFE] = {"INC", ADDR_MODE_ABS_X, true,  CpuOpDec},

    [0xCA] = {"DEX", ADDR_MODE_IMPL,  false, CpuOpDex},
    [0x88] = {"DEY", ADDR_MODE_IMPL,  false, CpuOpDex},
    [0xE8] = {"INX", ADDR_MODE_IMPL,  false, CpuOpDex},
    [0xC8] = {"INY", ADDR_MODE_IMPL,  false, CpuOpDex},


    [0x00] = {"BRK", ADDR_MODE_IMPL,  false, CpuOpBrk}
};

#endif /* _CPU_PRV_H */
