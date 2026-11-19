#ifndef _CPU_H
#define _CPU_H

#define CPU_FLAG_C_MASK         0b00000001
#define CPU_FLAG_Z_MASK         0b00000010
#define CPU_FLAG_I_MASK         0b00000100
#define CPU_FLAG_D_MASK         0b00001000
#define CPU_FLAG_B_MASK         0b00010000
#define CPU_FLAG_1_MASK         0b00100000
#define CPU_FLAG_V_MASK         0b01000000
#define CPU_FLAG_N_MASK         0b10000000

#define CPU_ADC_INSTR           0x61
#define CPU_ADC_INSTR_MASK      0b11100011

void CpuInit(void);
uint8_t CpuSetValToMem(uint8_t addr_h, uint8_t addr_l, uint8_t val);
uint8_t CpuGetValFromMem(uint8_t addr_h, uint8_t addr_l, uint8_t *val);

#endif /* _CPU_H */
