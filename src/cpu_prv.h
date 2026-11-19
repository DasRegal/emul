#ifndef _CPU_PRV_H
#define _CPU_PRV_H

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
    char            name[4];
    cpu_addr_mode_t addr_mode;
    uint8_t         bytes;
    uint8_t         cycles;
} cpu_instr_t;

cpu_instr_t cpu_instr[][] =
{
    /*  _0                             _1                              _2                                _3                             _4                              _5                              _6                              _7                            _8                             _9                              _A                             _B                             _C                                  _D                              _E                              _F                        */
    { {"BRK", ADDR_MODE_IMPL, 1, 7}, {"ORA", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"TSB", ADDR_MODE_ZPG,   2, 5}, {"ORA", ADDR_MODE_ZPG,   2, 3}, {"ASL", ADDR_MODE_ZPG,   2, 5}, {"RB0", ADDR_MODE_ZPG, 2, 5}, {"PHP", ADDR_MODE_IMPL, 1, 3}, {"ORA", ADDR_MODE_IMM,   2, 2}, {"ASL", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"TSB", ADDR_MODE_ABS,       3, 6}, {"ORA", ADDR_MODE_ABS,   3, 4}, {"ASL", ADDR_MODE_ABS,   3, 6}, {"BR0", ADDR_MODE_REL, 2, 5} },
    { {"BPL", ADDR_MODE_REL,  2, 2}, {"ORA", ADDR_MODE_IND_Y, 2, 5}, {"ORA", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"TRB", ADDR_MODE_ZPG,   2, 5}, {"ORA", ADDR_MODE_ZPG_X, 2, 4}, {"ASL", ADDR_MODE_ZPG_X, 2, 6}, {"RB1", ADDR_MODE_ZPG, 2, 5}, {"CLC", ADDR_MODE_IMPL, 1, 2}, {"ORA", ADDR_MODE_ABS_Y, 3, 4}, {"INC", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"TRB", ADDR_MODE_ABS,       3, 6}, {"ORA", ADDR_MODE_ABS_X, 3, 4}, {"ASL", ADDR_MODE_ABS_X, 3, 7}, {"BR1", ADDR_MODE_REL, 2, 5} },
    { {"JSR", ADDR_MODE_ABS,  3, 6}, {"AND", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ZPG,   2, 3}, {"AND", ADDR_MODE_ZPG,   2, 3}, {"ROL", ADDR_MODE_ZPG,   2, 5}, {"RB2", ADDR_MODE_ZPG, 2, 5}, {"PLP", ADDR_MODE_IMPL, 1, 4}, {"AND", ADDR_MODE_IMM,   2, 2}, {"ROL", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ABS,       3, 4}, {"AND", ADDR_MODE_ABS,   3, 4}, {"ROL", ADDR_MODE_ABS,   3, 6}, {"BR2", ADDR_MODE_REL, 2, 5} },
    { {"BMI", ADDR_MODE_REL,  2, 2}, {"AND", ADDR_MODE_IND_Y, 2, 5}, {"AND", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ZPG_X, 2, 4}, {"AND", ADDR_MODE_ZPG_X, 2, 4}, {"ROL", ADDR_MODE_ZPG_X, 2, 6}, {"RB3", ADDR_MODE_ZPG, 2, 5}, {"SEC", ADDR_MODE_IMPL, 1, 2}, {"AND", ADDR_MODE_ABS_Y, 3, 4}, {"DEC", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"BIT", ADDR_MODE_ABS_X,     3, 4}, {"AND", ADDR_MODE_ABS_X, 3, 4}, {"ROL", ADDR_MODE_ABS_X, 3, 7}, {"BR3", ADDR_MODE_REL, 2, 5} },
    { {"RTI", ADDR_MODE_IMPL, 1, 6}, {"EOR", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"EOR", ADDR_MODE_ZPG,   2, 3}, {"LSR", ADDR_MODE_ZPG,   2, 5}, {"RB4", ADDR_MODE_ZPG, 2, 5}, {"PHA", ADDR_MODE_IMPL, 1, 3}, {"EOR", ADDR_MODE_IMM,   2, 2}, {"LSR", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"JMP", ADDR_MODE_ABS,       3, 3}, {"EOR", ADDR_MODE_ABS,   3, 4}, {"LSR", ADDR_MODE_ABS,   3, 6}, {"BR4", ADDR_MODE_REL, 2, 5} },
    { {"BVC", ADDR_MODE_REL,  2, 2}, {"EOR", ADDR_MODE_IND_Y, 2, 5}, {"EOR", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"EOR", ADDR_MODE_ZPG_X, 2, 4}, {"LSR", ADDR_MODE_ZPG_X, 2, 6}, {"RB5", ADDR_MODE_ZPG, 2, 5}, {"CLI", ADDR_MODE_IMPL, 1, 2}, {"EOR", ADDR_MODE_ABS_Y, 3, 4}, {"PHY", ADDR_MODE_IMPL, 1, 3}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,      0, 0}, {"EOR", ADDR_MODE_ABS_X, 3, 4}, {"LSR", ADDR_MODE_ABS_X, 3, 7}, {"BR5", ADDR_MODE_REL, 2, 5} },
    { {"RTS", ADDR_MODE_IMPL, 1, 6}, {"ADC", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"STZ", ADDR_MODE_ZPG,   2, 3}, {"ADC", ADDR_MODE_ZPG,   2, 3}, {"ROR", ADDR_MODE_ZPG,   2, 5}, {"RB6", ADDR_MODE_ZPG, 2, 5}, {"PLA", ADDR_MODE_IMPL, 1, 4}, {"ADC", ADDR_MODE_IMM,   2, 2}, {"ROR", ADDR_MODE_A,    1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"JMP", ADDR_MODE_IND,       3, 5}, {"ADC", ADDR_MODE_ABS,   3, 4}, {"ROR", ADDR_MODE_ABS,   3, 6}, {"BR6", ADDR_MODE_REL, 2, 5} },
    { {"BVS", ADDR_MODE_REL,  2, 2}, {"ADC", ADDR_MODE_IND_Y, 2, 5}, {"ADC", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"STZ", ADDR_MODE_ZPG_X, 2, 4}, {"ADC", ADDR_MODE_ZPG_X, 2, 4}, {"ROR", ADDR_MODE_ZPG_X, 2, 6}, {"RB7", ADDR_MODE_ZPG, 2, 5}, {"SEI", ADDR_MODE_IMPL, 1, 2}, {"ADC", ADDR_MODE_ABS_Y, 3, 4}, {"PLY", ADDR_MODE_IMPL, 1, 4}, {"???", ADDR_MODE_NONE, 0, 0}, {"JMP", ADDR_MODE_ABS_X_IND, 3, 6}, {"ADC", ADDR_MODE_ABS_X, 3, 4}, {"ROR", ADDR_MODE_ABS_X, 3, 7}, {"BR7", ADDR_MODE_REL, 2, 5} },
    { {"BRA", ADDR_MODE_REL,  2, 3}, {"STA", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"STY", ADDR_MODE_ZPG,   2, 3}, {"STA", ADDR_MODE_ZPG,   2, 3}, {"STX", ADDR_MODE_ZPG,   2, 3}, {"SB0", ADDR_MODE_ZPG, 2, 5}, {"DEY", ADDR_MODE_IMPL, 1, 2}, {"BIT", ADDR_MODE_IMM,   3, 2}, {"TXA", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"STY", ADDR_MODE_ABS,       3, 4}, {"STA", ADDR_MODE_ABS,   3, 4}, {"STX", ADDR_MODE_ABS,   3, 4}, {"BS0", ADDR_MODE_REL, 2, 5} },
    { {"BCC", ADDR_MODE_REL,  2, 2}, {"STA", ADDR_MODE_IND_Y, 2, 6}, {"STA", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"STY", ADDR_MODE_ZPG_X, 2, 4}, {"STA", ADDR_MODE_ZPG_X, 2, 4}, {"STX", ADDR_MODE_ZPG_Y, 2, 4}, {"SB1", ADDR_MODE_ZPG, 2, 5}, {"TYA", ADDR_MODE_IMPL, 1, 2}, {"STA", ADDR_MODE_ABS_Y, 3, 5}, {"TXS", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"STZ", ADDR_MODE_ABS,       3, 4}, {"STA", ADDR_MODE_ABS_X, 3, 5}, {"STZ", ADDR_MODE_ABS_X, 3, 4}, {"BS1", ADDR_MODE_REL, 2, 5} },
    { {"LDY", ADDR_MODE_IMM,  2, 2}, {"LDA", ADDR_MODE_X_IND, 2, 6}, {"LDX", ADDR_MODE_IMM,     2, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ZPG,   2, 3}, {"LDA", ADDR_MODE_ZPG,   2, 3}, {"LDX", ADDR_MODE_ZPG,   2, 3}, {"SB2", ADDR_MODE_ZPG, 2, 5}, {"TAY", ADDR_MODE_IMPL, 1, 2}, {"LDA", ADDR_MODE_IMM,   2, 2}, {"TAX", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ABS,       3, 4}, {"LDA", ADDR_MODE_ABS,   3, 4}, {"LDX", ADDR_MODE_ABS,   3, 4}, {"BS2", ADDR_MODE_REL, 2, 5} },
    { {"BCS", ADDR_MODE_REL,  2, 2}, {"LDA", ADDR_MODE_IND_Y, 2, 5}, {"LDA", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ZPG_X, 2, 4}, {"LDA", ADDR_MODE_ZPG_X, 2, 4}, {"LDX", ADDR_MODE_ZPG_Y, 2, 4}, {"SB3", ADDR_MODE_ZPG, 2, 5}, {"CLV", ADDR_MODE_IMPL, 1, 2}, {"LDA", ADDR_MODE_ABS_Y, 3, 4}, {"TSX", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"LDY", ADDR_MODE_ABS_X,     3, 4}, {"LDA", ADDR_MODE_ABS_X, 3, 4}, {"LDX", ADDR_MODE_ABS_Y, 3, 4}, {"BS3", ADDR_MODE_REL, 2, 5} },
    { {"CPY", ADDR_MODE_IMM,  2, 2}, {"CMP", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"CPY", ADDR_MODE_ZPG,   2, 3}, {"CMP", ADDR_MODE_ZPG,   2, 3}, {"DEC", ADDR_MODE_ZPG,   2, 5}, {"SB4", ADDR_MODE_ZPG, 2, 5}, {"INY", ADDR_MODE_IMPL, 1, 2}, {"CMP", ADDR_MODE_IMM,   2, 2}, {"DEX", ADDR_MODE_IMPL, 1, 2}, {"WAI", ADDR_MODE_IMPL, 1, 3}, {"CPY", ADDR_MODE_ABS,       3, 4}, {"CMP", ADDR_MODE_ABS,   3, 4}, {"DEC", ADDR_MODE_ABS,   3, 6}, {"BS4", ADDR_MODE_REL, 2, 5} },
    { {"BNE", ADDR_MODE_REL,  2, 2}, {"CMP", ADDR_MODE_IND_Y, 2, 5}, {"CMP", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"CMP", ADDR_MODE_ZPG_X, 2, 4}, {"DEC", ADDR_MODE_ZPG_X, 2, 6}, {"SB5", ADDR_MODE_ZPG, 2, 5}, {"CLD", ADDR_MODE_IMPL, 1, 2}, {"CMP", ADDR_MODE_ABS_Y, 3, 4}, {"PHX", ADDR_MODE_IMPL, 1, 3}, {"STP", ADDR_MODE_IMPL, 1, 3}, {"???", ADDR_MODE_NONE,      0, 0}, {"CMP", ADDR_MODE_ABS_X, 3, 4}, {"DEC", ADDR_MODE_ABS_X, 3, 7}, {"BS5", ADDR_MODE_REL, 2, 5} },
    { {"CPX", ADDR_MODE_IMM,  2, 2}, {"SBC", ADDR_MODE_X_IND, 2, 6}, {"???", ADDR_MODE_NONE,    0, 0}, {"???", ADDR_MODE_NONE, 0, 0}, {"CPX", ADDR_MODE_ZPG,   2, 3}, {"SBC", ADDR_MODE_ZPG,   2, 3}, {"INC", ADDR_MODE_ZPG,   2, 5}, {"SB6", ADDR_MODE_ZPG, 2, 5}, {"INX", ADDR_MODE_IMPL, 1, 2}, {"SBC", ADDR_MODE_IMM,   2, 2}, {"NOP", ADDR_MODE_IMPL, 1, 2}, {"???", ADDR_MODE_NONE, 0, 0}, {"CPX", ADDR_MODE_ABS,       3, 4}, {"SBC", ADDR_MODE_ABS,   3, 4}, {"INC", ADDR_MODE_ABS,   3, 6}, {"BS6", ADDR_MODE_REL, 2, 5} },
    { {"BEQ", ADDR_MODE_REL,  2, 2}, {"SBC", ADDR_MODE_IND_Y, 2, 5}, {"SBC", ADDR_MODE_ZPG_IND, 2, 5}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,  0, 0}, {"SBC", ADDR_MODE_ZPG_X, 2, 4}, {"INC", ADDR_MODE_ZPG_X, 2, 6}, {"SB7", ADDR_MODE_ZPG, 2, 5}, {"SED", ADDR_MODE_IMPL, 1, 2}, {"SBC", ADDR_MODE_ABS_Y, 3, 4}, {"PLX", ADDR_MODE_IMPL, 1, 4}, {"???", ADDR_MODE_NONE, 0, 0}, {"???", ADDR_MODE_NONE,      0, 0}, {"SBC", ADDR_MODE_ABS_X, 3, 4}, {"INC", ADDR_MODE_ABS_X, 3, 7}, {"BS7", ADDR_MODE_REL, 2, 5} },
}

#endif /* _CPU_PRV_H */
