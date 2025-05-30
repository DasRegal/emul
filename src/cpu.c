#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>

#include "cpu.h"

#define CPU_SET_FLAG_C(_fl)     ( _fl = _fl | CPU_FLAG_C_MASK )
#define CPU_CLR_FLAG_C(_fl)     ( _fl = _fl & ~(CPU_FLAG_C_MASK) )
#define CPU_IS_SET_FLAG_C(_fl)  ( (_fl & CPU_FLAG_C_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_Z(_fl)     ( _fl = _fl | CPU_FLAG_Z_MASK )
#define CPU_CLR_FLAG_Z(_fl)     ( _fl = _fl & ~(CPU_FLAG_Z_MASK) )
#define CPU_IS_SET_FLAG_Z(_fl)  ( (_fl & CPU_FLAG_Z_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_I(_fl)     ( _fl = _fl | CPU_FLAG_I_MASK )
#define CPU_CLR_FLAG_I(_fl)     ( _fl = _fl & ~(CPU_FLAG_I_MASK) )
#define CPU_IS_SET_FLAG_I(_fl)  ( (_fl & CPU_FLAG_I_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_D(_fl)     ( _fl = _fl | CPU_FLAG_D_MASK )
#define CPU_CLR_FLAG_D(_fl)     ( _fl = _fl & ~(CPU_FLAG_D_MASK) )
#define CPU_IS_SET_FLAG_D(_fl)  ( (_fl & CPU_FLAG_D_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_B(_fl)     ( _fl = _fl | CPU_FLAG_B_MASK )
#define CPU_CLR_FLAG_B(_fl)     ( _fl = _fl & ~(CPU_FLAG_B_MASK) )
#define CPU_IS_SET_FLAG_B(_fl)  ( (_fl & CPU_FLAG_B_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_1(_fl)     ( _fl = _fl | CPU_FLAG_1_MASK )
#define CPU_CLR_FLAG_1(_fl)
#define CPU_IS_SET_FLAG_1(_fl)  ( (_fl & CPU_FLAG_1_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_V(_fl)     ( _fl = _fl | CPU_FLAG_V_MASK )
#define CPU_CLR_FLAG_V(_fl)     ( _fl = _fl & ~(CPU_FLAG_V_MASK) )
#define CPU_IS_SET_FLAG_V(_fl)  ( (_fl & CPU_FLAG_V_MASK) == 0 ? false : true )

#define CPU_SET_FLAG_N(_fl)     ( _fl = _fl | CPU_FLAG_N_MASK )
#define CPU_CLR_FLAG_N(_fl)     ( _fl = _fl & ~(CPU_FLAG_N_MASK) )
#define CPU_IS_SET_FLAG_N(_fl)  ( (_fl & CPU_FLAG_N_MASK) == 0 ? false : true )

#define CPU_INTERNAL_RAM_SIZE               0x800
#define CPU_PPU_MEM_SIZE                    0x8
#define CPU_APU_MEM_SIZE                    0x18

#define CPU_MEM_INTERNAL_RAM_BASE_ADDR      ( 0x0000 )
#define CPU_MEM_MIRROR_INT_RAM_BASE_ADDR    ( 0x0800 )
#define CPU_MEM_PPU_REGS_BASE_ADDR          ( 0x2000 )
#define CPU_MEM_MIRROR_PPU_REGS_BASE_ADDR   ( 0x2008 )
#define CPU_MEM_APU_IO_REGS_BASE_ADDR       ( 0x4000 )
#define CPU_MEM_EXP_BASE_ADDR               ( 0x4018 )

#define CPU_MEM_MIRROR_RAM_ADDR_MASK        0x1800
#define CPU_MEM_MIRROR_PPU_ADDR_MASK        0x3FF8
#define CPU_MEM_APU_ADDR_MASK               0x1F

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
    uint8_t  int_RAM[CPU_INTERNAL_RAM_SIZE];
    uint8_t  reg_PPU[CPU_PPU_MEM_SIZE];
    uint8_t  reg_APU[CPU_APU_MEM_SIZE];
} cpu_mem_t;

typedef struct
{
    cpu_regs_t  regs;
    cpu_mem_t   mem;
} cpu_dev_t;

static cpu_dev_t cpu_dev =
{
    .regs =
    {
        .reg_P  = CPU_FLAG_1_MASK | CPU_FLAG_B_MASK,
        .reg_A  = 0,
        .reg_X  = 0,
        .reg_Y  = 0,
        .reg_PC = 0,
        .reg_S  = 0
    }
};

void CpuDebugPrintMemory(uint16_t start_addr, uint16_t finish_addr);
static void CpuCheckAndChangeStatusReg(uint16_t res, uint8_t mem, uint8_t flags);

void CpuReset(void)
{
    cpu_dev.regs.reg_P  = CPU_FLAG_1_MASK | CPU_FLAG_B_MASK;
    cpu_dev.regs.reg_A  = 0;
    cpu_dev.regs.reg_X  = 0;
    cpu_dev.regs.reg_Y  = 0;
    cpu_dev.regs.reg_PC = 0;
    cpu_dev.regs.reg_S  = 0;
}

uint8_t CpuGetStatusReg(void)
{
    return cpu_dev.regs.reg_P;
}

uint8_t CpuGetAReg(void)
{
    return cpu_dev.regs.reg_A;
}

void CpuAdcInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2)
{
    uint16_t res;
    uint8_t  mem;

    /* A = A + mem + C */
    res = cpu_dev.regs.reg_A;
    if (CPU_IS_SET_FLAG_C(cpu_dev.regs.reg_P))
    {
        res++;
    }

    switch(op_code)
    {
        /* IMM */
        case 0x69:
            mem = arg1;
            break;
        /* ZP */
        case 0x65:
            CpuGetValFromMem(0x00, arg1, &mem);
            break;
        default:
            return;
    }

    res += mem;

    CpuCheckAndChangeStatusReg(res, mem, CPU_FLAG_C_MASK |
                                         CPU_FLAG_Z_MASK |
                                         CPU_FLAG_N_MASK |
                                         CPU_FLAG_V_MASK );

    cpu_dev.regs.reg_A = res;
}

static void CpuCheckAndChangeStatusReg(uint16_t res, uint8_t mem, uint8_t flags)
{
    /* Carry Flag */
    if (res > 0xFF)
    {
       cpu_dev.regs.reg_P |= flags & CPU_FLAG_C_MASK;
       res = res & 0xFF;
    }
    else
    {
        cpu_dev.regs.reg_P &= ~(flags & CPU_FLAG_C_MASK);
    }

    /* Zero Flag */
    if ((res & 0xFF) == 0)
    {
        cpu_dev.regs.reg_P |= flags & CPU_FLAG_Z_MASK;
    }
    else
    {
        cpu_dev.regs.reg_P &= ~(flags & CPU_FLAG_Z_MASK);
    }

    /* Negative Flag */
    if ((res & 0xFF) & 0x80)
    {
        cpu_dev.regs.reg_P |= flags & CPU_FLAG_N_MASK;
    }
    else
    {
        cpu_dev.regs.reg_P &= ~(flags & CPU_FLAG_N_MASK);
    }

    /* Overflow Flag  */
    if (((res & 0xFF) ^ cpu_dev.regs.reg_A) & ((res & 0xFF) ^ mem) & 0x80)
    {
        cpu_dev.regs.reg_P |= flags & CPU_FLAG_V_MASK;
    }
    else
    {
        cpu_dev.regs.reg_P &= ~(flags & CPU_FLAG_V_MASK);
    }
}

void CpuInit(void)
{

    for(uint8_t i = 0; i < 0x18; i++)
    {
        CpuSetValToMem(0x40, i, i);
    }
    CpuDebugPrintMemory(0x4000 , 0x19);
}

void f_main(void)
{
    CpuSetValToMem(0x00, 0x00, 0xFF);
    CpuSetValToMem(0x08, 0x01, 0xAA);
    CpuSetValToMem(0x10, 0x02, 0xBB);
    CpuSetValToMem(0x18, 0x03, 0xCC);
    CpuDebugPrintMemory(0x0000 , 0x8);
    CpuDebugPrintMemory(0x0800 , 0x8);
    CpuDebugPrintMemory(0x1000 , 0x8);
    CpuDebugPrintMemory(0x1800 , 0x8);

    CpuSetValToMem(0x20, 0x00, 0xAA);
    CpuSetValToMem(0x20, 0x01, 0xBB);
    CpuSetValToMem(0x20, 0x02, 0xCC);
    CpuSetValToMem(0x20, 0x03, 0xDD);
    CpuSetValToMem(0x20, 0x04, 0xEE);
    CpuSetValToMem(0x20, 0x05, 0xFF);
    CpuSetValToMem(0x20, 0x06, 0x22);
    CpuSetValToMem(0x20, 0x07, 0x33);
    CpuDebugPrintMemory(0x2000 , 0x8);
    CpuDebugPrintMemory(0x2008 , 0xf);

    printf("\n");
    for(uint8_t i = 0; i < 0x18; i++)
    {
        CpuSetValToMem(0x40, i, i);
    }
    CpuDebugPrintMemory(0x4000 , 0x19);
}

uint8_t CpuGetValFromMem(uint8_t addr_h, uint8_t addr_l, uint8_t *val)
{
    uint16_t addr = addr_h << 8 | addr_l;

    /* Internal RAM */
    if (addr < CPU_MEM_PPU_REGS_BASE_ADDR)
    {
        /*
         * Convert Mirror addr to normal addr:
         * 0x0800-0x0FFF
         * 0x1000-0x17FF  => 0x000-0x07FF
         * 0x1800-0x1FFF
         */
        addr &= ~(CPU_MEM_MIRROR_RAM_ADDR_MASK);
        *val = cpu_dev.mem.int_RAM[addr];
        return 0;
    }

    /* PPU registers */
    if (addr < CPU_MEM_APU_IO_REGS_BASE_ADDR)
    {
        /*
         * Convert Mirror addr to normal addr:
         * 0x2008-0x3FFF  => 0x2000-0x2007
         */
        addr &= ~(CPU_MEM_MIRROR_PPU_ADDR_MASK);
        *val = cpu_dev.mem.reg_PPU[addr];
        return 0;
    }

    /* APU and I/O registers */
    if (addr < CPU_MEM_EXP_BASE_ADDR)
    {
        addr &= CPU_MEM_APU_ADDR_MASK;
        *val = cpu_dev.mem.reg_APU[addr];
        return 0;
    }

    /* TODO: add Expansion memory for mappers */

    return 1;
}

uint8_t CpuSetValToMem(uint8_t addr_h, uint8_t addr_l, uint8_t val)
{
    uint16_t addr = addr_h << 8 | addr_l;

    if (addr < CPU_MEM_PPU_REGS_BASE_ADDR)
    {
        /*
         * Convert Mirror addr to normal addr:
         * 0x0800-0x0FFF
         * 0x1000-0x17FF  => 0x000-0x07FF
         * 0x1800-0x1FFF
         */
        addr &= ~(CPU_MEM_MIRROR_RAM_ADDR_MASK);
        cpu_dev.mem.int_RAM[addr] = val;
        return 0;
    }

    /* PPU registers */
    if (addr < CPU_MEM_APU_IO_REGS_BASE_ADDR)
    {
        /*
         * Convert Mirror addr to normal addr:
         * 0x2008-0x3FFF  => 0x2000-0x2007
         */
        addr &= ~(CPU_MEM_MIRROR_PPU_ADDR_MASK);
        cpu_dev.mem.reg_PPU[addr] = val;
        return 0;
    }

    /* APU and I/O registers */
    if (addr < CPU_MEM_EXP_BASE_ADDR)
    {
        addr &= CPU_MEM_APU_ADDR_MASK;
        cpu_dev.mem.reg_APU[addr] = val;
        return 0;
    }

    /* TODO: add Expansion memory for mappers */

    return 1;
}

void CpuDebugPrintMemory(uint16_t start_addr, uint16_t size)
{
    uint8_t val;
    uint8_t res;

    for (uint16_t addr = start_addr; addr < start_addr + size; addr += 8)
    {
        printf("0x%04x: ", addr);
        for (uint8_t i = 0; i < 8; i++)
        {
            uint16_t tmp = addr + i;
            //printf("%x, %x, %x\n", tmp, tmp >> 8, tmp &0xFF);
            res = CpuGetValFromMem(tmp >> 8, tmp & 0xFF, &val);
            if (res != 1)
            {
                printf("0x%02x ", val);
            }
            else
            {
                printf("\n\nError: Out of range.");
                return;
            }
        }
        printf("\n");
    }
}

void CpuDebugPrintStatusReg(void)
{
    printf("NV-BDIZC\n");

    for (uint8_t i = 8; i > 0; i--)
    {
        printf("%d", (cpu_dev.regs.reg_P >> i - 1) & 0x01);
    }

    printf("\n");
}
