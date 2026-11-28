#ifndef _CPU_H
#define _CPU_H

#define CPU_ADC_INSTR           0x61
#define CPU_ADC_INSTR_MASK      0b11100011

#define CPU_CLK_MODE_NTSC       12          /* 2A03 */
#define CPU_CLK_MODE_PAL        16          /* 2A07 */

#define CPU_CLK_MODE            2

#define LOG_ERROR(fmt, ...)     printf("[ERROR] %s:%d (%s): " fmt "\r\n", __FILE__, __LINE__, __func__, ##__VA_ARGS__)
#define LOG_PRINT_DEBUG(fmt, ...)     /*printf(fmt, ##__VA_ARGS__)*/

void CpuPoll(void *cpu_io_ptr);
void* CpuGetDev(void);
// void CpuInit(void);
// uint8_t CpuSetValToMem(uint8_t addr_h, uint8_t addr_l, uint8_t val);
// uint8_t CpuGetValFromMem(uint8_t addr_h, uint8_t addr_l, uint8_t *val);

#endif /* _CPU_H */
