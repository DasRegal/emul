#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>

#include "cpu.h"
#include "cpu_prv.h"

static cpu_dev_t cpu_dev =
{
    .regs =
    {
        .reg_P  = CPU_FLAG_1_MASK | CPU_FLAG_I_MASK,
        // .reg_A  = 0,
        // .reg_X  = 0,
        // .reg_Y  = 0,
        // .reg_S  = 0xFD
    },
    .ir_register = 0x00
};

static cpu_clk_edge_t CpuClkChanged(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
static void CpuPhase1SetupAddress(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
static void CpuPhase2LatchData(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
static void CpuGetValByAddrMode(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr);
static void CpuCheckAndChangeStatusReg(cpu_dev_t *dev_ptr, uint16_t res, uint8_t mem, uint8_t flags);

void CpuPoll(void *cpu_io_ptr)
{
    cpu_interface_t*    cpu_bus_ptr = (cpu_interface_t*)cpu_io_ptr;
    cpu_clk_edge_t      clk_edge;

    if (cpu_bus_ptr == NULL)
    {
        LOG_ERROR("Null pointer passed! cpu_bus_ptr=%p", (void*)cpu_bus_ptr);
        return;
    }

    clk_edge = CpuClkChanged(&cpu_dev, cpu_bus_ptr);

    if (clk_edge != CLK_EDGE_RISING)
    {
        return;
    }
    
    if (cpu_bus_ptr->nRst == 0)
    {
        cpu_dev.is_reset = true;
        cpu_dev.clk.ticks = 0;
        cpu_bus_ptr->rw = true;
        cpu_dev.t_state = 0;
        return;
    }

    LOG_PRINT_DEBUG("\nNV1BDIZC\n");
    LOG_PRINT_DEBUG("%d%d%d%d%d%d%d%d\n", 
                    (cpu_dev.regs.reg_P & CPU_FLAG_N_MASK) ? 1 : 0,
                    (cpu_dev.regs.reg_P & CPU_FLAG_V_MASK) ? 1 : 0,
                    (cpu_dev.regs.reg_P & CPU_FLAG_1_MASK) ? 1 : 0,
                    (cpu_dev.regs.reg_P & CPU_FLAG_B_MASK) ? 1 : 0,
                    (cpu_dev.regs.reg_P & CPU_FLAG_D_MASK) ? 1 : 0,
                    (cpu_dev.regs.reg_P & CPU_FLAG_I_MASK) ? 1 : 0,
                    (cpu_dev.regs.reg_P & CPU_FLAG_Z_MASK) ? 1 : 0,
                    (cpu_dev.regs.reg_P & CPU_FLAG_C_MASK) ? 1 : 0
                    );

    cpu_bus_ptr->m2 = (cpu_dev.clk.ticks >= (CPU_CLK_MODE / 2));

    LOG_PRINT_DEBUG("Ticks: %d, T: %d\n", cpu_dev.clk.ticks, cpu_dev.t_state);

    if (cpu_dev.clk.ticks == 0)
    {
        /* Ф1. Start of Phi1 */
    }
    else if (cpu_dev.clk.ticks == (CPU_CLK_MODE - 1))
    {
        /* Ф2. End of Phi2 */
        if (cpu_dev.t_state == 0)
        {
            cpu_dev.ir_register = (cpu_dev.is_reset) ? 0x00 : cpu_bus_ptr->data;
        }

        LOG_PRINT_DEBUG("Opcode: 0x%x, PC=0x%x, SP=0x%x, ",
            cpu_dev.ir_register,
            cpu_dev.regs.reg_PC,
            cpu_dev.regs.reg_S
        );

        if (cpu_instr_nmos[cpu_dev.ir_register].execute != NULL)
        {
            LOG_PRINT_DEBUG("%s\n", cpu_instr_nmos[cpu_dev.ir_register].mnemonic);
            cpu_instr_nmos[cpu_dev.ir_register].execute(&cpu_dev, cpu_bus_ptr);
        }
        else
        {
            LOG_ERROR("Unknown Opcode 0x%x", cpu_dev.ir_register);
            return;
        }
    }

    cpu_dev.clk.ticks = (cpu_dev.clk.ticks < (CPU_CLK_MODE - 1)) ? cpu_dev.clk.ticks + 1 : 0;
}

static cpu_clk_edge_t CpuClkChanged(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return CLK_EDGE_NONE;
    }

    if (bus_ptr->clk == dev_ptr->clk.prev_clk)
    {
        return CLK_EDGE_NONE;
    }

    dev_ptr->clk.prev_clk = bus_ptr->clk;

    return bus_ptr->clk ? CLK_EDGE_RISING : CLK_EDGE_FALLING;
}

static void CpuGetValByAddrMode(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    cpu_addr_mode_t addr_mode;
    uint16_t        base_addr;
    uint8_t         temp;
    bool            is_rmw;

    addr_mode = cpu_instr_nmos[dev_ptr->ir_register].addr_mode;
    is_rmw    = cpu_instr_nmos[dev_ptr->ir_register].is_rmw;

    /* Read operand */
    if (dev_ptr->t_state == 0)
    {
        dev_ptr->regs.reg_PC++;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 1;
        return;
    }

    if (addr_mode == ADDR_MODE_A || addr_mode == ADDR_MODE_IMPL)
    {
        if (dev_ptr->t_state == 1)
        {
            dev_ptr->t_state = 7;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_REL)
    {
        if (dev_ptr->t_state == 1)
        {
            dev_ptr->t_state = 7;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_IMM)
    {
        /* Value in bus_ptr->data */
        if (dev_ptr->t_state == 1)
        {
            dev_ptr->t_state = 7;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_ZPG)
    {
        /* Read value from address */
        if (dev_ptr->t_state == 1)
        {
            bus_ptr->addr = bus_ptr->data;
            bus_ptr->rw = true;
            dev_ptr->t_state = 2;
            return;
        }

        /* Value in bus_ptr->data */
        if (dev_ptr->t_state == 2)
        {
            dev_ptr->t_state = 7;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_ZPG_X)
    {
        if (dev_ptr->t_state == 1)
        {
            dev_ptr->abl_register = bus_ptr->data;
            bus_ptr->addr = dev_ptr->abl_register;
            bus_ptr->rw = true;
            dev_ptr->t_state = 2;
            return;
        }

        if (dev_ptr->t_state == 2)
        {
            dev_ptr->abl_register += dev_ptr->regs.reg_X;
            bus_ptr->rw = true;
            bus_ptr->addr = dev_ptr->abl_register;
            dev_ptr->t_state = 3;
            return;
        }

        /* Value in bus_ptr->data */
        if (dev_ptr->t_state == 3)
        {
            dev_ptr->t_state = 7;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_ABS)
    {
        if (dev_ptr->t_state == 1)
        {
            dev_ptr->abl_register = bus_ptr->data;

            dev_ptr->regs.reg_PC++;
            bus_ptr->addr = dev_ptr->regs.reg_PC;
            bus_ptr->rw = true;
            dev_ptr->t_state = 2;
            return;
        }

        if (dev_ptr->t_state == 2)
        {
            dev_ptr->abh_register = bus_ptr->data;
            
            bus_ptr->addr = (dev_ptr->abh_register << 8) | dev_ptr->abl_register;
            bus_ptr->rw = true;
            dev_ptr->t_state = 3;
            return;
        }

        /* Value in bus_ptr->data */
        if (dev_ptr->t_state == 3)
        {
            dev_ptr->t_state = 7;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_ABS_X || addr_mode == ADDR_MODE_ABS_Y)
    {
        if (addr_mode == ADDR_MODE_ABS_X)
        {
            temp = dev_ptr->regs.reg_X;
        }
        else
        {
            temp = dev_ptr->regs.reg_Y;
        }

        if (dev_ptr->t_state == 1)
        {
            dev_ptr->abl_register = bus_ptr->data;

            dev_ptr->regs.reg_PC++;
            bus_ptr->addr = dev_ptr->regs.reg_PC;
            bus_ptr->rw = true;
            dev_ptr->t_state = 2;
            return;
        }

        if (dev_ptr->t_state == 2)
        {
            dev_ptr->abh_register = bus_ptr->data;
            base_addr = (dev_ptr->abh_register << 8) | dev_ptr->abl_register;
            uint16_t eff_addr  = base_addr + temp;

            /* Эффективный адрес нужен в такте 3 */
            dev_ptr->abl_register = eff_addr & 0x00FF;
            dev_ptr->abh_register = eff_addr >> 8;

            /* Сначала всегда нескорректированный адрес: старая страница + новый младший байт */
            bus_ptr->addr = (base_addr & 0xFF00) | (eff_addr & 0x00FF);
            bus_ptr->rw   = true;

            bool page_crossed = (eff_addr & 0xFF00) != (base_addr & 0xFF00);
            dev_ptr->t_state  = (page_crossed || is_rmw) ? 3 : 4;
            return;
        }

        /* Value in bus_ptr->data */
        if (dev_ptr->t_state == 4)
        {
            dev_ptr->t_state = 7;
            return;
        }

        if (dev_ptr->t_state == 3)
        {
            bus_ptr->addr = (dev_ptr->abh_register << 8) | dev_ptr->abl_register;
            bus_ptr->rw = true;
            dev_ptr->t_state = 4;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_X_IND)
    {
        if (dev_ptr->t_state == 1)
        {
            bus_ptr->addr = bus_ptr->data;
            bus_ptr->rw = true;
            dev_ptr->t_state = 2;
            return;
        }

        if (dev_ptr->t_state == 2)
        {
            bus_ptr->addr = (uint8_t)(bus_ptr->addr + dev_ptr->regs.reg_X);
            bus_ptr->rw = true;
            dev_ptr->t_state = 3;
            return;
        }

        if (dev_ptr->t_state == 3)
        {
            dev_ptr->abl_register = bus_ptr->data;
            bus_ptr->addr = (uint8_t)(bus_ptr->addr + 1);
            bus_ptr->rw = true;
            dev_ptr->t_state = 4;
            return;
        }

        if (dev_ptr->t_state == 4)
        {
            dev_ptr->abh_register = bus_ptr->data;
            bus_ptr->addr = (dev_ptr->abh_register << 8) | dev_ptr->abl_register;
            bus_ptr->rw = true;
            dev_ptr->t_state = 5;
            return;
        }

        if (dev_ptr->t_state == 5)
        {
            dev_ptr->t_state = 7;
            return;
        }
    }

    if (addr_mode == ADDR_MODE_IND_Y)
    {
        if (dev_ptr->t_state == 1)
        {
            bus_ptr->addr = bus_ptr->data;
            bus_ptr->rw = true;
            dev_ptr->t_state = 2;
            return;
        }

        if (dev_ptr->t_state == 2)
        {
            dev_ptr->abl_register = bus_ptr->data;
            bus_ptr->addr = (uint8_t)(bus_ptr->addr + 1);
            bus_ptr->rw = true;
            dev_ptr->t_state = 3;
            return;
        }

        if (dev_ptr->t_state == 3)
        {
            dev_ptr->abh_register = bus_ptr->data;
            base_addr = (dev_ptr->abh_register << 8) | dev_ptr->abl_register;
            bus_ptr->addr = base_addr + dev_ptr->regs.reg_Y;
            bus_ptr->rw = true;

            if ((bus_ptr->addr & 0xFF00) != (base_addr & 0xFF00))
            {
                bus_ptr->addr = ((bus_ptr->addr & 0xFF00) - 0x100) | (bus_ptr->addr & 0x00FF);
                dev_ptr->t_state = 4;
            }
            else
            {
                dev_ptr->t_state = 5;
            }

            return;
        }

        /* Value in bus_ptr->data */
        if (dev_ptr->t_state == 5)
        {
            dev_ptr->t_state = 7;
            return;
        }

        /* Cross paged */
        if (dev_ptr->t_state == 4)
        {
            bus_ptr->addr = ((bus_ptr->addr & 0xFF00) + 0x100) | (bus_ptr->addr & 0x00FF);
            bus_ptr->rw = true;
            dev_ptr->t_state = 5;
            return;
        }
    }
}
// static void CpuPhase1SetupAddress(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
// {
//     if (dev_ptr == NULL || bus_ptr == NULL )
//     {
//         LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
//         return CLK_EDGE_NONE;
//     }

//     // bus_ptr->addr = (dev_ptr->abh_register << 8) | dev_ptr->abl_register;
// }

// static void CpuPhase2LatchData(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
// {
//     if (dev_ptr == NULL || bus_ptr == NULL )
//     {
//         LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
//         return CLK_EDGE_NONE;
//     }

//     // if (!cpu_dev.is_reset)
//     // {
//     //     dev_ptr->regs.reg_PC++;
//     // }
// }

void CpuOpAdc(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        uint8_t mem = 0;
        uint8_t old_A = dev_ptr->regs.reg_A;
        uint8_t carry = CPU_IS_SET_FLAG_C(dev_ptr->regs.reg_P) ? 1 : 0;

        if (strncmp("ADC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            mem = bus_ptr->data;
        }
        else if (strncmp("SBC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            mem = (uint8_t)~bus_ptr->data;
        }

        uint16_t res = (uint16_t)old_A + (uint16_t)mem + (uint16_t)carry;

        CpuCheckAndChangeStatusReg(dev_ptr, res, mem, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_V_MASK);
        dev_ptr->regs.reg_A = (uint8_t)(res & 0xFF);

        dev_ptr->regs.reg_PC++;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
        return;
    }
}

void CpuOpAnd(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        uint8_t mem = bus_ptr->data;
        uint8_t old_A = dev_ptr->regs.reg_A;
        uint16_t res;

        if (strncmp("AND", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (uint16_t)old_A & (uint16_t)mem;
        }
        else if (strncmp("EOR", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (uint16_t)old_A ^ (uint16_t)mem;
        }
        else if (strncmp("ORA", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (uint16_t)old_A | (uint16_t)mem;
        }

        CpuCheckAndChangeStatusReg(dev_ptr, res, mem, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);
        dev_ptr->regs.reg_A = (uint8_t)(res & 0xFF);

        dev_ptr->regs.reg_PC++;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
        return;
    }
}

void CpuOpAsl(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    cpu_addr_mode_t addr_mode;
    uint8_t         mem;
    uint16_t        res = 0;
    uint8_t         carry = 0;

    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        carry = CPU_IS_SET_FLAG_C(dev_ptr->regs.reg_P) ? 1 : 0;
        addr_mode = cpu_instr_nmos[dev_ptr->ir_register].addr_mode;

        if (addr_mode == ADDR_MODE_A)
        {
            if (strncmp("ASL", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
            {
                res = (uint16_t)(dev_ptr->regs.reg_A << 1);
            }
            else if (strncmp("LSR", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
            {
                res = (dev_ptr->regs.reg_A >> 1) | ((dev_ptr->regs.reg_A & 1) << 8);
            }
            else if (strncmp("ROL", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
            {
                res = (dev_ptr->regs.reg_A << 1) | carry;
            }
            else if (strncmp("ROR", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
            {
                res = (dev_ptr->regs.reg_A >> 1) | (carry << 7) | ((dev_ptr->regs.reg_A & 1) << 8);
            }

            mem = (uint8_t)(res & 0xFF);
            CpuCheckAndChangeStatusReg(dev_ptr, res, mem, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_C_MASK);
            dev_ptr->regs.reg_A = mem;

            bus_ptr->addr = dev_ptr->regs.reg_PC;
            dev_ptr->t_state = 0;
            bus_ptr->rw = true;
            return;
        }

        dev_ptr->dl_register = bus_ptr->data;
        bus_ptr->data = dev_ptr->dl_register;
        bus_ptr->rw = false;
        dev_ptr->t_state = 8;
        return;
    }

    if (dev_ptr->t_state == 8)
    {
        carry = CPU_IS_SET_FLAG_C(dev_ptr->regs.reg_P) ? 1 : 0;
        res = (uint16_t)(dev_ptr->dl_register << 1);

        if (strncmp("ASL", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (uint16_t)(dev_ptr->dl_register << 1);
        }
        else if (strncmp("LSR", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (dev_ptr->dl_register >> 1) | ((dev_ptr->dl_register & 1) << 8);
        }
        else if (strncmp("ROL", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (dev_ptr->dl_register << 1) | carry;
        }
        else if (strncmp("ROR", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (dev_ptr->dl_register >> 1) | (carry << 7) | ((dev_ptr->dl_register & 1) << 8);
        }

        mem = (uint8_t)(res & 0xFF);

        CpuCheckAndChangeStatusReg(dev_ptr, res, mem, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_C_MASK);

        bus_ptr->data = mem;
        bus_ptr->rw = false;
        dev_ptr->t_state = 9;
        return;
    }

    if (dev_ptr->t_state == 9)
    {
        dev_ptr->regs.reg_PC++;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
    }
}

void CpuOpBcx(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    uint16_t base_addr;
    uint16_t eff_addr;
    bool     condition = false;

    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        dev_ptr->dl_register = bus_ptr->data;
        dev_ptr->regs.reg_PC++;

        if (strncmp("BCC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = CPU_IS_SET_FLAG_C(dev_ptr->regs.reg_P);
        }
        else if (strncmp("BCS", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = !(CPU_IS_SET_FLAG_C(dev_ptr->regs.reg_P));
        }
        else if (strncmp("BEQ", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = !(CPU_IS_SET_FLAG_Z(dev_ptr->regs.reg_P));
        }
        else if (strncmp("BNE", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = (CPU_IS_SET_FLAG_Z(dev_ptr->regs.reg_P));
        }
        else if (strncmp("BMI", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = !(CPU_IS_SET_FLAG_N(dev_ptr->regs.reg_P));
        }
        else if (strncmp("BPL", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = (CPU_IS_SET_FLAG_N(dev_ptr->regs.reg_P));
        }
        else if (strncmp("BVC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = (CPU_IS_SET_FLAG_V(dev_ptr->regs.reg_P));
        }
        else if (strncmp("BVS", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            condition = !(CPU_IS_SET_FLAG_V(dev_ptr->regs.reg_P));
        }

        if (condition)
        {
            bus_ptr->addr = dev_ptr->regs.reg_PC;
            bus_ptr->rw = true;
            dev_ptr->t_state = 0;
            return;
        }
        
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 8;
        return;
    }

    if (dev_ptr->t_state == 8)
    {
        base_addr = dev_ptr->regs.reg_PC;
        eff_addr = dev_ptr->regs.reg_PC + (int8_t)dev_ptr->dl_register;
        dev_ptr->regs.reg_PC = eff_addr;

        if ((eff_addr & 0xFF00) != (base_addr & 0xFF00))
        {
            /* Dummy read: старый PCH + новый PCL, PCH исправится в следующем такте */
            bus_ptr->addr = (base_addr & 0xFF00) | (eff_addr & 0x00FF);
            dev_ptr->t_state = 9;
        }
        else
        {
            /* Та же страница: сразу выборка опкода по адресу перехода */
            bus_ptr->addr = eff_addr;
            dev_ptr->t_state = 0;
        }

        bus_ptr->rw = true;
        return;
    }

    if (dev_ptr->t_state == 9)
    {
        bus_ptr->addr = dev_ptr->regs.reg_PC;

        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
        return;
    }
}

void CpuOpBit(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    cpu_addr_mode_t addr_mode;
    uint8_t        res;

    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
            res = (dev_ptr->regs.reg_A & bus_ptr->data);

            /* Z — по результату A & M */
            CpuCheckAndChangeStatusReg(dev_ptr, (uint16_t)res, 0, CPU_FLAG_Z_MASK);

            /* N и V — напрямую из битов 7 и 6 значения в памяти, а не из A & M */
            if (bus_ptr->data & 0x80)
            {
                CPU_SET_FLAG_N(dev_ptr->regs.reg_P);
            }
            else
            {
                CPU_CLR_FLAG_N(dev_ptr->regs.reg_P);
            }

            if (bus_ptr->data & 0x40)
            {
                CPU_SET_FLAG_V(dev_ptr->regs.reg_P);
            }
            else
            {
                CPU_CLR_FLAG_V(dev_ptr->regs.reg_P);
            }

            dev_ptr->regs.reg_PC++;
            bus_ptr->addr = dev_ptr->regs.reg_PC;
            bus_ptr->rw = true;
            dev_ptr->t_state = 0;
            return;

    }
}

void CpuOpClx(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        if (strncmp("CLC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            CPU_CLR_FLAG_C(dev_ptr->regs.reg_P);
        }
        else if (strncmp("CLD", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            CPU_CLR_FLAG_D(dev_ptr->regs.reg_P);
        }
        else if (strncmp("CLI", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            CPU_CLR_FLAG_I(dev_ptr->regs.reg_P);
        }
        else if (strncmp("CLV", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            CPU_CLR_FLAG_V(dev_ptr->regs.reg_P);
        }
        else if (strncmp("SEC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            CPU_SET_FLAG_C(dev_ptr->regs.reg_P);
        }
        else if (strncmp("SED", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            CPU_SET_FLAG_D(dev_ptr->regs.reg_P);
        }
        else if (strncmp("SEI", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            CPU_SET_FLAG_I(dev_ptr->regs.reg_P);
        }

        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
        return;
    }
}

void CpuOpCmp(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        uint8_t mem = bus_ptr->data;
        uint8_t old_reg;

        if (strncmp("CMP", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            old_reg = dev_ptr->regs.reg_A;
        }
        else if (strncmp("CPX", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            old_reg = dev_ptr->regs.reg_X;
        }
        else if (strncmp("CPY", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            old_reg = dev_ptr->regs.reg_Y;
        }

        uint16_t res = (uint16_t)(0x100 + old_reg - mem);

        CpuCheckAndChangeStatusReg(dev_ptr, res, mem, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_C_MASK);

        dev_ptr->regs.reg_PC++;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
        return;
    }
}

void CpuOpDex(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        uint8_t mem = bus_ptr->data;
        uint8_t old_reg;
        uint16_t res;

        if (strncmp("DEX", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            old_reg = dev_ptr->regs.reg_X;
            res = (uint16_t)(0x100 + old_reg - 1);
            dev_ptr->regs.reg_X = (uint8_t)(res & 0xFF);
        }
        else if (strncmp("DEY", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            old_reg = dev_ptr->regs.reg_Y;
            res = (uint16_t)(0x100 + old_reg - 1);
            dev_ptr->regs.reg_Y = (uint8_t)(res & 0xFF);
        }
        else if (strncmp("INX", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            old_reg = dev_ptr->regs.reg_X;
            res = (uint16_t)(0x100 + old_reg + 1);
            dev_ptr->regs.reg_X = (uint8_t)(res & 0xFF);
        }
        else if (strncmp("INY", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            old_reg = dev_ptr->regs.reg_Y;
            res = (uint16_t)(0x100 + old_reg + 1);
            dev_ptr->regs.reg_Y = (uint8_t)(res & 0xFF);
        }

        CpuCheckAndChangeStatusReg(dev_ptr, res, mem, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);

        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
        return;
    }
}

void CpuOpDec(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    CpuGetValByAddrMode(dev_ptr, bus_ptr);

    if (dev_ptr->t_state == 7)
    {
        dev_ptr->dl_register = bus_ptr->data;

        bus_ptr->rw = false;
        dev_ptr->t_state = 8;
        return;
    }

    if (dev_ptr->t_state == 8)
    {
        uint8_t mem = dev_ptr->dl_register;
        uint16_t res = 0;

        if (strncmp("INC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (uint16_t)(0x100 + mem + 1);
        }
        else if (strncmp("DEC", cpu_instr_nmos[dev_ptr->ir_register].mnemonic, 3) == 0)
        {
            res = (uint16_t)(0x100 + mem - 1);
        }
        
        CpuCheckAndChangeStatusReg(dev_ptr, res, mem, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);

        bus_ptr->data = (uint8_t)(res & 0xFF);

        bus_ptr->rw = false;
        dev_ptr->t_state = 9;
        return;
    }

    if (dev_ptr->t_state == 9)
    {
        dev_ptr->regs.reg_PC++;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 0;
        return;
    }
}

void CpuOpBrk(cpu_dev_t *dev_ptr, cpu_interface_t *bus_ptr)
{
    if (dev_ptr == NULL || bus_ptr == NULL )
    {
        LOG_ERROR("Null pointer passed! dev_ptr=%p, bus_ptr=%p", (void*)dev_ptr, (void*)bus_ptr);
        return;
    }

    if (dev_ptr->t_state == 0)
    {
        dev_ptr->regs.reg_PC += dev_ptr->is_reset ? 0 : 1;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        bus_ptr->rw = true;
        dev_ptr->t_state = 1;
        return;
    }

    if (dev_ptr->t_state == 1)
    {
        dev_ptr->regs.reg_PC += dev_ptr->is_reset ? 0 : 1;
        bus_ptr->addr = 0x0100 + dev_ptr->regs.reg_S;
        bus_ptr->data = (uint8_t)(dev_ptr->regs.reg_PC >> 8);
        bus_ptr->rw = dev_ptr->is_reset;
        dev_ptr->t_state = 2;
        return;
    }

    if (dev_ptr->t_state == 2)
    {
        dev_ptr->regs.reg_S--;
        bus_ptr->addr = 0x0100 + dev_ptr->regs.reg_S;
        bus_ptr->data = (uint8_t)(dev_ptr->regs.reg_PC & 0xFF);
        bus_ptr->rw = dev_ptr->is_reset;
        dev_ptr->t_state = 3;
        return;
    }
    
    if (dev_ptr->t_state == 3)
    {
        dev_ptr->regs.reg_S--;
        bus_ptr->addr = 0x0100 + dev_ptr->regs.reg_S;

        if (!dev_ptr->is_reset)
        {
            bus_ptr->data = dev_ptr->regs.reg_P | CPU_FLAG_B_MASK;
        }

        bus_ptr->rw = dev_ptr->is_reset;
        dev_ptr->t_state = 4;
        return;
    }

    if (dev_ptr->t_state == 4)
    {
        dev_ptr->regs.reg_S--;
        bus_ptr->addr = (dev_ptr->is_reset) ? 0xFFFC : 0xFFFE;
        bus_ptr->rw =  true;
        dev_ptr->t_state = 5;
        return;
    }

    if (dev_ptr->t_state == 5)
    {
        dev_ptr->regs.reg_PC = bus_ptr->data;
        bus_ptr->addr = (dev_ptr->is_reset) ? 0xFFFD : 0xFFFF;
        bus_ptr->rw =  true;
        dev_ptr->t_state = 6;
        return;
    }

    if (dev_ptr->t_state == 6)
    {
        dev_ptr->regs.reg_PC = (bus_ptr->data << 8) | dev_ptr->regs.reg_PC;
        bus_ptr->addr = dev_ptr->regs.reg_PC;
        dev_ptr->regs.reg_P |= CPU_FLAG_I_MASK;
        dev_ptr->is_reset = false;
        bus_ptr->rw =  true;
        dev_ptr->t_state = 0;
        return;
    }
}

void* CpuGetDev(void)
{
    return (void*)&cpu_dev;
}

// #define CPU_SET_FLAG_C(_fl)     ( _fl = _fl | CPU_FLAG_C_MASK )
// #define CPU_CLR_FLAG_C(_fl)     ( _fl = _fl & ~(CPU_FLAG_C_MASK) )
// #define CPU_IS_SET_FLAG_C(_fl)  ( (_fl & CPU_FLAG_C_MASK) == 0 ? false : true )

// #define CPU_SET_FLAG_Z(_fl)     ( _fl = _fl | CPU_FLAG_Z_MASK )
// #define CPU_CLR_FLAG_Z(_fl)     ( _fl = _fl & ~(CPU_FLAG_Z_MASK) )
// #define CPU_IS_SET_FLAG_Z(_fl)  ( (_fl & CPU_FLAG_Z_MASK) == 0 ? false : true )

// #define CPU_SET_FLAG_I(_fl)     ( _fl = _fl | CPU_FLAG_I_MASK )
// #define CPU_CLR_FLAG_I(_fl)     ( _fl = _fl & ~(CPU_FLAG_I_MASK) )
// #define CPU_IS_SET_FLAG_I(_fl)  ( (_fl & CPU_FLAG_I_MASK) == 0 ? false : true )

// #define CPU_SET_FLAG_D(_fl)     ( _fl = _fl | CPU_FLAG_D_MASK )
// #define CPU_CLR_FLAG_D(_fl)     ( _fl = _fl & ~(CPU_FLAG_D_MASK) )
// #define CPU_IS_SET_FLAG_D(_fl)  ( (_fl & CPU_FLAG_D_MASK) == 0 ? false : true )

// #define CPU_SET_FLAG_B(_fl)     ( _fl = _fl | CPU_FLAG_B_MASK )
// #define CPU_CLR_FLAG_B(_fl)     ( _fl = _fl & ~(CPU_FLAG_B_MASK) )
// #define CPU_IS_SET_FLAG_B(_fl)  ( (_fl & CPU_FLAG_B_MASK) == 0 ? false : true )

// #define CPU_SET_FLAG_1(_fl)     ( _fl = _fl | CPU_FLAG_1_MASK )
// #define CPU_CLR_FLAG_1(_fl)
// #define CPU_IS_SET_FLAG_1(_fl)  ( (_fl & CPU_FLAG_1_MASK) == 0 ? false : true )

// #define CPU_SET_FLAG_V(_fl)     ( _fl = _fl | CPU_FLAG_V_MASK )
// #define CPU_CLR_FLAG_V(_fl)     ( _fl = _fl & ~(CPU_FLAG_V_MASK) )
// #define CPU_IS_SET_FLAG_V(_fl)  ( (_fl & CPU_FLAG_V_MASK) == 0 ? false : true )

// #define CPU_SET_FLAG_N(_fl)     ( _fl = _fl | CPU_FLAG_N_MASK )
// #define CPU_CLR_FLAG_N(_fl)     ( _fl = _fl & ~(CPU_FLAG_N_MASK) )
// #define CPU_IS_SET_FLAG_N(_fl)  ( (_fl & CPU_FLAG_N_MASK) == 0 ? false : true )

// #define CPU_INTERNAL_RAM_SIZE               0x800
// #define CPU_PPU_MEM_SIZE                    0x8
// #define CPU_APU_MEM_SIZE                    0x18

// #define CPU_MEM_INTERNAL_RAM_BASE_ADDR      ( 0x0000 )
// #define CPU_MEM_MIRROR_INT_RAM_BASE_ADDR    ( 0x0800 )
// #define CPU_MEM_PPU_REGS_BASE_ADDR          ( 0x2000 )
// #define CPU_MEM_MIRROR_PPU_REGS_BASE_ADDR   ( 0x2008 )
// #define CPU_MEM_APU_IO_REGS_BASE_ADDR       ( 0x4000 )
// #define CPU_MEM_EXP_BASE_ADDR               ( 0x4018 )

// #define CPU_MEM_MIRROR_RAM_ADDR_MASK        0x1800
// #define CPU_MEM_MIRROR_PPU_ADDR_MASK        0x3FF8
// #define CPU_MEM_APU_ADDR_MASK               0x1F

// typedef struct
// {
//     uint8_t  reg_A;     /* Accumulator */
//     uint8_t  reg_P;     /* Status Register */
//     uint16_t reg_PC;    /* Program Counter */
//     uint8_t  reg_S;     /* Stack Pointer */
//     uint8_t  reg_X;     /* X Index */
//     uint8_t  reg_Y;     /* Y Index */
// } cpu_regs_t;

// typedef struct
// {
//     uint8_t  int_RAM[CPU_INTERNAL_RAM_SIZE];
//     uint8_t  reg_PPU[CPU_PPU_MEM_SIZE];
//     uint8_t  reg_APU[CPU_APU_MEM_SIZE];
// } cpu_mem_t;

// typedef struct
// {
//     cpu_regs_t  regs;
//     cpu_mem_t   mem;
//     uint32_t    cycles;
// } cpu_dev_t;

// static cpu_dev_t cpu_dev =
// {
//     .regs =
//     {
//         .reg_P  = CPU_FLAG_1_MASK | CPU_FLAG_I_MASK,
//         .reg_A  = 0,
//         .reg_X  = 0,
//         .reg_Y  = 0,
//         .reg_S  = 0xFD
//     },
//     .cycles = 0
// };

// void CpuDebugPrintMemory(uint16_t start_addr, uint16_t finish_addr);
// static void CpuCheckAndChangeStatusReg(uint16_t res, uint8_t mem, uint8_t flags);
// static uint8_t CpuParseOpcode(uint8_t opcode, uint8_t *ret_no_bytes, uint8_t *ret_no_cycles);

// void CpuReset(void)
// {
//     uint8_t pc_low = 0;
//     uint8_t pc_high = 0;

//     cpu_dev.regs.reg_S  -= 3;
//     CPU_SET_FLAG_I(cpu_dev.regs.reg_P);

//     CpuGetValFromMem(0xFFFC, &pc_low);
//     CpuGetValFromMem(0xFFFD, &pc_high);

//     cpu_dev.regs.reg_PC = ((uint16_t)pc_high << 8) | pc_low;

//     cpu_dev.cycles += 7;
// }

// void CpuPower(void)
// {
//     uint8_t pc_low = 0;
//     uint8_t pc_high = 0;

//     CPU_SET_FLAG_I(cpu_dev.regs.reg_P);
//     CPU_SET_FLAG_1(cpu_dev.regs.reg_P);
//     cpu_dev.regs.reg_A  = 0;
//     cpu_dev.regs.reg_X  = 0;
//     cpu_dev.regs.reg_Y  = 0;
//     cpu_dev.regs.reg_S  = 0xFD;

//     CpuGetValFromMem(0xFFFC, &pc_low);
//     CpuGetValFromMem(0xFFFD, &pc_high);

//     cpu_dev.regs.reg_PC = ((uint16_t)pc_high << 8) | pc_low;
// }

// void CpuStep(void)
// {
//     uint8_t opcode = 0;
//     uint8_t no_bytes = 0;
//     uint8_t no_cycles = 0;

//     CpuGetValFromMem(cpu_dev.regs.reg_PC, &opcode);

//     CpuParseOpcode(opcode, &no_bytes, &no_cycles);

//     cpu_dev.cycles += no_cycles;
// }

// static uint8_t CpuParseOpcode(uint8_t opcode, uint8_t *ret_no_bytes, uint8_t *ret_no_cycles)
// {
//     uint8_t row = opcode >> 4;
//     uint8_t col = opcode & 0x0F;
//     uint8_t no_bytes = 1;
//     uint8_t arg1 = 0;
//     uint8_t arg2 = 0;
//     bool is_page_crossed = false;
//     bool is_branch_taken = false;

//     no_bytes  = cpu_instr[row][col].bytes;
//     *ret_no_cycles = cpu_instr[row][col].cycles;

//     if (no_bytes == 2)
//     {
//         CpuGetValFromMem(cpu_dev.regs.reg_PC, &arg1);
//     }
//     else if (no_bytes == 3)
//     {
//         CpuGetValFromMem(cpu_dev.regs.reg_PC, &arg1);
//         CpuGetValFromMem(cpu_dev.regs.reg_PC, &arg2);
//     }

//     cpu_dev.regs.reg_PC += no_bytes;

//     switch(opcode)
//     {
//         /* ADC */
//         case 0x69: case 0x65: case 0x75: case 0x6D:
//         case 0x7D: case 0x79: case 0x61: case 0x71:
//             CpuAdcInstr(opcode, arg1, arg2, &is_page_crossed);
//             break;

//         /* SBC */
//         case 0xE9: case 0xE5: case 0xF5: case 0xED:
//         case 0xFD: case 0xF9: case 0xE1: case 0xF1:
//             CpuSbcInstr(opcode, arg1, arg2, &is_page_crossed);
//             break;

//         /* AND */
//         case 0x29: case 0x25: case 0x35: case 0x2D:
//         case 0x3D: case 0x39: case 0x21: case 0x31:
//             CpuAndInstr(opcode, arg1, arg2, &is_page_crossed);
//             break;

//         /* ASL */
//         case 0x0A: case 0x06: case 0x16: case 0x0E: case 0x1E:
//             CpuAslInstr(opcode, arg1, arg2);
//             break;

//         /* LSR */
//         case 0x46: case 0x56: case 0x4A: case 0x4E: case 0x5E
//             CpuLsrInstr(opcode, arg1, arg2);
//             break;

//         /* ROL */
//         case 0x2A: case 0x26: case 0x36: case 0x2E: case 0x3E:
//             CpuRolInstr(opcode, arg1, arg2);
//             break;

//         /* ROR */
//         case 0x6A: case 0x66: case 0x76: case 0x6E: case 0x7E:
//             CpuRorInstr(opcode, arg1, arg2);
//             break;
//         /* BCC */
//         case 0x90:
//             CpuBccInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;
//         /* BCS */
//         case 0xB0:
//             CpuBcsInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;
//         /* BEQ */
//         case 0xF0:
//             CpuBeqInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;
//         /* BMI */
//         case 0x30:
//             CpuBmiInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;
//         /* BNE */
//         case 0xD0:
//             CpuBneInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;
//         /* BPL */
//         case 0x10:
//             CpuBplInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;
//         /* BVC */
//         case 0x50:
//             CpuBvcInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;
//         /* BVS */
//         case 0x70:
//             CpuBvsInstr(opcode, arg1, arg2, &is_branch_taken, &is_page_crossed);
//             break;

//         default:
//             printf("[!] Unhandled opcode: 0x%02X (%s)\n", opcode, cpu_instr[row][col].name);
//             return 1; 
//     }

//     if (is_branch_taken)
//     {
//         *ret_no_cycles = *ret_no_cycles + 1;
//     }

//     if (is_page_crossed)
//     {
//         *ret_no_cycles = *ret_no_cycles + 1;
//     }

//     *ret_no_bytes = no_bytes;

//     return 0; 
// }

// uint8_t CpuGetStatusReg(void)
// {
//     return cpu_dev.regs.reg_P;
// }

// uint8_t CpuGetAReg(void)
// {
//     return cpu_dev.regs.reg_A;
// }

// static uint8_t CpuFetchOperand(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_page_crossed_ptr)
// {
//     uint8_t mem = 0;
//     uint8_t zp_target_addr_l;
//     uint16_t base_addr;
//     uint16_t target_addr;
    
//     uint8_t ptr_low, ptr_high;
//     uint8_t target_addr_l, target_addr_h;
//     uint8_t eff_addr_l, eff_addr_h;
//     uint16_t full_base_addr;

//     if (is_page_crossed_ptr != NULL)
//     {
//         *is_page_crossed_ptr = false;
//     }

//     // Маскируем опкод, чтобы получить чистый режим адресации (младшие 4 бита)
//     // Для группы ALU-команд (ADC, SBC, AND, ORA, EOR, CMP) режимы распределены одинаково:
//     switch (op_code & 0x1F) 
//     {
//         /* 1. Immediate (IMM) - например, 0x09, 0x29, 0x49, 0x69, 0x89, 0xA9, 0xC9, 0xE9 */
//         case 0x09: 
//             mem = arg1;
//             break;

//         /* 2. Zero Page (ZP) - например, 0x05, 0x25, 0x45, 0x65, 0xA5, 0xC5, 0xE5 */
//         case 0x05:
//             CpuGetValFromMem((uint16_t)arg1, &mem);
//             break;

//         /* 3. Zero Page, X (ZP, X) - например, 0x15, 0x35, 0x55, 0x75, 0xD5, 0xF5 */
//         case 0x15:
//             zp_target_addr_l = arg1 + cpu_dev.regs.reg_X; 
//             CpuGetValFromMem((uint16_t)zp_target_addr_l, &mem);
//             break;

//         /* 4. Absolute (ABS) - например, 0x0D, 0x2D, 0x4D, 0x6D, 0xAD, 0xCD, 0xED */
//         case 0x0D:
//             CpuGetValFromMem((arg2 << 8) | arg1, &mem);
//             break;

//         /* 5. Absolute, X (ABS, X) - например, 0x1D, 0x3D, 0x5D, 0x7D, 0xDD, 0xFD */
//         case 0x1D:
//             base_addr = ((uint16_t)arg2 << 8) | arg1;
//             target_addr = base_addr + cpu_dev.regs.reg_X;
//             if ((base_addr & 0xFF00) != (target_addr & 0xFF00) &&
//                 is_page_crossed_ptr != NULL)
//             {
//                 *is_page_crossed_ptr = true;
//             }
//             CpuGetValFromMem(target_addr, &mem);
//             break;

//         /* 6. Absolute, Y (ABS, Y) - например, 0x19, 0x39, 0x59, 0x79, 0xD9, 0xF9 */
//         case 0x19:
//             base_addr = ((uint16_t)arg2 << 8) | arg1;
//             target_addr = base_addr + cpu_dev.regs.reg_Y;
//             if ((base_addr & 0xFF00) != (target_addr & 0xFF00) &&
//                 is_page_crossed_ptr != NULL)
//             {
//                 *is_page_crossed_ptr = true;
//             }
//             CpuGetValFromMem(target_addr, &mem);
//             break;

//         /* 7. (Indirect, X) - например, 0x01, 0x21, 0x41, 0x61, 0xA1, 0xC1, 0xE1 */
//         case 0x01:
//             ptr_low = arg1 + cpu_dev.regs.reg_X;
//             ptr_high = ptr_low + 1; 
//             CpuGetValFromMem((uint16_t)ptr_low,  &target_addr_l);
//             CpuGetValFromMem((uint16_t)ptr_high, &target_addr_h);
//             CpuGetValFromMem((target_addr_h << 8) | target_addr_l, &mem);
//             break;

//         /* 8. (Indirect), Y - например, 0x11, 0x31, 0x51, 0x71, 0xB1, 0xD1, 0xF1 */
//         case 0x11:
//             ptr_low = arg1;
//             ptr_high = arg1 + 1; 
//             CpuGetValFromMem((uint16_t)ptr_low,  &eff_addr_l);
//             CpuGetValFromMem((uint16_t)ptr_high, &eff_addr_h);
//             full_base_addr = ((uint16_t)eff_addr_h << 8) | eff_addr_l;
//             target_addr = full_base_addr + cpu_dev.regs.reg_Y;
//             if ((full_base_addr & 0xFF00) != (target_addr & 0xFF00) &&
//                 is_page_crossed_ptr != NULL)
//             {
//                 *is_page_crossed_ptr = true;
//             }
//             CpuGetValFromMem(target_addr, &mem);
//             break;

//         default:
//             printf("[!] Unknown addressing mode for opcode 0x%02X\n", op_code);
//             break;
//     }

//     return mem;
// }

// static uint16_t CpuFetchShiftAddress(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_accumulator)
// {
//     uint16_t target_addr = 0;
//     *is_accumulator = false;

//     // Маскируем младшие 4 бита, у сдвигов (ASL, LSR, ROL, ROR) адресации распределены одинаково:
//     switch (op_code & 0x1F)
//     {
//         /* 1. Accumulator (A) - например, 0x0A, 0x2A, 0x4A, 0x6A */
//         case 0x0A:
//             *is_accumulator = true;
//             break;

//         /* 2. Zero Page (ZP) - например, 0x06, 0x26, 0x46, 0x66 */
//         case 0x06:
//             target_addr = (uint16_t)arg1;
//             break;

//         /* 3. Zero Page, X (ZP,X) - например, 0x16, 0x36, 0x56, 0x66 */
//         case 0x16:
//             target_addr = (uint16_t)((arg1 + cpu_dev.regs.reg_X) & 0xFF);
//             break;

//         /* 4. Absolute (ABS) - например, 0x0E, 0x2E, 0x4E, 0x6E */
//         case 0x0E:
//             target_addr = ((uint16_t)arg2 << 8) | arg1;
//             break;

//         /* 5. Absolute, X (ABS,X) - например, 0x1E, 0x3E, 0x5E, 0x7E */
//         case 0x1E:
//             {
//                 uint16_t base_addr = ((uint16_t)arg2 << 8) | arg1;
//                 target_addr = base_addr + cpu_dev.regs.reg_X;
//                 break;
//             }
//         default:
//             printf("[!] Unknown Shift addressing mode for opcode 0x%02X\n", op_code);
//             break;
//     }
//     return target_addr;
// }

// static void CpuExecuteBranch(uint8_t offset_raw, bool *is_page_crossed_ptr)
// {
//     int8_t   offset = (int8_t)offset_raw;
//     uint16_t old_pc;
//     uint16_t target_pc;

//     old_pc = cpu_dev.regs.reg_PC;
//     target_pc = old_pc + offset;

//     if ((old_pc & 0xFF00) != (target_pc & 0xFF00) &&
//         is_page_crossed_ptr != NULL)
//     {
//         *is_page_crossed_ptr = true;
//     }

//     cpu_dev.regs.reg_PC = target_pc;
// }

// static void CpuBccInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)
// {
//     if (is_page_crossed_ptr != NULL)
//     {
//         *is_page_crossed_ptr = false;
//     }

//     if (false == CPU_IS_SET_FLAG_C(cpu_dev.regs.reg_P))
//     {
//         CpuExecuteBranch(arg1, is_page_crossed_ptr);

//         if (is_branch_taken_ptr != NULL)
//         {
//             *is_branch_taken_ptr = true;
//         }
//     }
// }

// static void CpuBcsInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)
// {
//     if (is_page_crossed_ptr != NULL)
//     {
//         *is_page_crossed_ptr = false;
//     }

//     if (true == CPU_IS_SET_FLAG_C(cpu_dev.regs.reg_P))
//     {
//         CpuExecuteBranch(arg1, is_page_crossed_ptr);

//         if (is_branch_taken_ptr != NULL)
//         {
//             *is_branch_taken_ptr = true;
//         }
//     }
// }
// CpuBeqInstr(opcode, arg1, arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)
// CpuBmiInstr(opcode, arg1, arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)
// CpuBneInstr(opcode, arg1, arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)
// CpuBplInstr(opcode, arg1, arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)
// CpuBvcInstr(opcode, arg1, arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)
// CpuBvsInstr(opcode, arg1, arg2, bool *is_branch_taken_ptr, bool *is_page_crossed_ptr)

// void CpuAslInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2)
// {
//     bool is_acc = false;
//     uint16_t addr = CpuFetchShiftAddress(op_code, arg1, arg2, &is_acc);
//     uint8_t val = 0;

//     if (is_acc)
//     {
//         val = cpu_dev.regs.reg_A;
//     }
//     else
//     {
//         CpuGetValFromMem(addr, &val);
//     }

//     // Вытаскиваем 7-й бит и отправляем его в Carry виртуального результата res
//     uint16_t res = (uint16_t)val << 1;

//     CpuCheckAndChangeStatusReg(res, 0, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);

//     if (is_acc)
//     {
//         cpu_dev.regs.reg_A = (uint8_t)(res & 0xFF);
//     }
//     else
//     {
//         CpuSetValToMem(addr, (uint8_t)(res & 0xFF));
//     }
// }

// void CpuLsrInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2)
// {
//     bool is_acc = false;
//     uint16_t addr = CpuFetchShiftAddress(op_code, arg1, arg2, &is_acc);
//     uint8_t val = 0;

//     if (is_acc)
//     {
//         val = cpu_dev.regs.reg_A;
//     }
//     else
//     {
//         CpuGetValFromMem(addr, &val);
//     }

//     uint16_t res = val >> 1;
//     // Если 0-й бит исходного числа был равен 1, то эмулируем перенос для вашей CpuCheckAndChangeStatusReg
//     if (val & 0x01)
//     {
//         res |= 0x0100; // Выводим за границы 0xFF, чтобы взвелся флаг C
//     }

//     CpuCheckAndChangeStatusReg(res, 0, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);

//     if (is_acc)
//     {
//         cpu_dev.regs.reg_A = (uint8_t)(res & 0xFF);
//     }
//     else
//     {
//         CpuSetValToMem(addr, (uint8_t)(res & 0xFF));
//     }
// }

// void CpuRolInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2)
// {
//     bool is_acc = false;
//     uint16_t addr = CpuFetchShiftAddress(op_code, arg1, arg2, &is_acc);
//     uint8_t val = 0;

//     if (is_acc)
//     {
//         val = cpu_dev.regs.reg_A;
//     }
//     else
//     {
//         CpuGetValFromMem(addr, &val);
//     }

//     uint8_t old_carry = CPU_IS_SET_FLAG_C(cpu_dev.regs.reg_P) ? 1 : 0;
//     uint16_t res = ((uint16_t)val << 1) | old_carry;

//     CpuCheckAndChangeStatusReg(res, 0, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);

//     if (is_acc)
//     {
//         cpu_dev.regs.reg_A = (uint8_t)(res & 0xFF);
//     }
//     else
//     {
//         CpuSetValToMem(addr, (uint8_t)(res & 0xFF));
//     }
// }

// void CpuRorInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2)
// {
//     bool is_acc = false;
//     uint16_t addr = CpuFetchShiftAddress(op_code, arg1, arg2, &is_acc);
//     uint8_t val = 0;

//     if (is_acc)
//     {
//         val = cpu_dev.regs.reg_A;
//     }
//     else
//     {
//         CpuGetValFromMem(addr, &val);
//     }

//     uint8_t old_carry = CPU_IS_SET_FLAG_C(cpu_dev.regs.reg_P) ? 1 : 0;
//     uint16_t res = (val >> 1) | (old_carry << 7);
    
//     if (val & 0x01)
//     {
//         res |= 0x0100; // Старый 0-й бит взводит Carry
//     }

//     CpuCheckAndChangeStatusReg(res, 0, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);

//     if (is_acc)
//     {
//         cpu_dev.regs.reg_A = (uint8_t)(res & 0xFF);
//     }
//     else
//     {
//         CpuSetValToMem(addr, (uint8_t)(res & 0xFF));
//     }
// }

// void CpuAdcInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_page_crossed_ptr)
// {
//     uint8_t mem = CpuFetchOperand(op_code, arg1, arg2, is_page_crossed_ptr);
//     uint8_t old_A = cpu_dev.regs.reg_A;
//     uint8_t carry = CPU_IS_SET_FLAG_C(cpu_dev.regs.reg_P) ? 1 : 0;

//     uint16_t res = (uint16_t)old_A + (uint16_t)mem + (uint16_t)carry;

//     CpuCheckAndChangeStatusReg(res, mem, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_V_MASK);
//     cpu_dev.regs.reg_A = (uint8_t)(res & 0xFF);
// }

// void CpuSbcInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_page_crossed_ptr)
// {
//     uint8_t mem = CpuFetchOperand(op_code, arg1, arg2, is_page_crossed_ptr);
//     uint8_t old_A = cpu_dev.regs.reg_A;
//     uint8_t carry = CPU_IS_SET_FLAG_C(cpu_dev.regs.reg_P) ? 1 : 0;

//     uint16_t res = (uint16_t)old_A + (uint8_t)(~mem) + (uint16_t)carry;

//     CpuCheckAndChangeStatusReg(res, ~mem, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_V_MASK);
//     cpu_dev.regs.reg_A = (uint8_t)(res & 0xFF);
// }

// void CpuAndInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_page_crossed_ptr)
// {
//     uint8_t mem = CpuFetchOperand(op_code, arg1, arg2, is_page_crossed_ptr);

//     cpu_dev.regs.reg_A &= mem;

//     CpuCheckAndChangeStatusReg(cpu_dev.regs.reg_A, 0, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);
// }

// void CpuOraInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_page_crossed_ptr)
// {
//     uint8_t mem = CpuFetchOperand(op_code, arg1, arg2, is_page_crossed_ptr);

//     cpu_dev.regs.reg_A |= mem;

//     CpuCheckAndChangeStatusReg(cpu_dev.regs.reg_A, 0, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);
// }

// void CpuEorInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_page_crossed_ptr)
// {
//     uint8_t mem = CpuFetchOperand(op_code, arg1, arg2, is_page_crossed_ptr);

//     cpu_dev.regs.reg_A ^= mem;

//     CpuCheckAndChangeStatusReg(cpu_dev.regs.reg_A, 0, CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);
// }

// void CpuCmpInstr(uint8_t op_code, uint8_t arg1, uint8_t arg2, bool *is_page_crossed_ptr)
// {
//     uint8_t mem = CpuFetchOperand(op_code, arg1, arg2, is_page_crossed_ptr);

//     uint16_t res = (uint16_t)cpu_dev.regs.reg_A - (uint16_t)mem;

//     /* Чтобы переиспользовать вашу CpuCheckAndChangeStatusReg, мы сэмулируем корректный бит Carry */
//     if (cpu_dev.regs.reg_A >= mem) {
//         /* Насильно выводим res за рамки 0xFF, чтобы сработал ваш триггер res > 0xFF */
//         res |= 0x0100;
//     } else {
//         res &= 0x00FF;
//     }

//     CpuCheckAndChangeStatusReg(res, 0, CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);
// }

static void CpuCheckAndChangeStatusReg(cpu_dev_t *dev_ptr, uint16_t res, uint8_t mem, uint8_t flags)
{
    uint8_t res8 = (uint8_t)res;

    /* Carry Flag */
    if (res > 0xFF)
    {
       dev_ptr->regs.reg_P |= flags & CPU_FLAG_C_MASK;
    }
    else
    {
        dev_ptr->regs.reg_P &= ~(flags & CPU_FLAG_C_MASK);
    }

    /* Zero Flag */
    if (res8 == 0)
    {
        dev_ptr->regs.reg_P |= flags & CPU_FLAG_Z_MASK;
    }
    else
    {
        dev_ptr->regs.reg_P &= ~(flags & CPU_FLAG_Z_MASK);
    }

    /* Negative Flag */
    if (res8 & 0x80)
    {
        dev_ptr->regs.reg_P |= flags & CPU_FLAG_N_MASK;
    }
    else
    {
        dev_ptr->regs.reg_P &= ~(flags & CPU_FLAG_N_MASK);
    }

    /* Overflow Flag  */
    if ((res8 ^ mem) & (res8 ^ dev_ptr->regs.reg_A) & 0x80)
    {
        dev_ptr->regs.reg_P |= flags & CPU_FLAG_V_MASK;
    }
    else
    {
        dev_ptr->regs.reg_P &= ~(flags & CPU_FLAG_V_MASK);
    }
}

// void CpuInit(void)
// {

//     for(uint8_t i = 0; i < 0x18; i++)
//     {
//         CpuSetValToMem(0x4000 | i, i);
//     }
//     CpuDebugPrintMemory(0x4000 , 0x19);
// }

// void f_main(void)
// {
//     CpuSetValToMem(0x0000, 0xFF);
//     CpuSetValToMem(0x0801, 0xAA);
//     CpuSetValToMem(0x1002, 0xBB);
//     CpuSetValToMem(0x1803, 0xCC);
//     CpuDebugPrintMemory(0x0000 , 0x8);
//     CpuDebugPrintMemory(0x0800 , 0x8);
//     CpuDebugPrintMemory(0x1000 , 0x8);
//     CpuDebugPrintMemory(0x1800 , 0x8);

//     CpuSetValToMem(0x2000, 0xAA);
//     CpuSetValToMem(0x2001, 0xBB);
//     CpuSetValToMem(0x2002, 0xCC);
//     CpuSetValToMem(0x2003, 0xDD);
//     CpuSetValToMem(0x2004, 0xEE);
//     CpuSetValToMem(0x2005, 0xFF);
//     CpuSetValToMem(0x2006, 0x22);
//     CpuSetValToMem(0x2007, 0x33);
//     CpuDebugPrintMemory(0x2000 , 0x8);
//     CpuDebugPrintMemory(0x2008 , 0xf);

//     printf("\n");
//     for(uint8_t i = 0; i < 0x18; i++)
//     {
//         CpuSetValToMem(0x4000 | i, i);
//     }
//     CpuDebugPrintMemory(0x4000 , 0x19);
// }

// uint8_t CpuGetValFromMem(uint16_t addr, uint8_t *val)
// {
//     /* Internal RAM */
//     if (addr < CPU_MEM_PPU_REGS_BASE_ADDR)
//     {
//         /*
//          * Convert Mirror addr to normal addr:
//          * 0x0800-0x0FFF
//          * 0x1000-0x17FF  => 0x000-0x07FF
//          * 0x1800-0x1FFF
//          */
//         addr &= ~(CPU_MEM_MIRROR_RAM_ADDR_MASK);
//         *val = cpu_dev.mem.int_RAM[addr];
//         return 0;
//     }

//     /* PPU registers */
//     if (addr < CPU_MEM_APU_IO_REGS_BASE_ADDR)
//     {
//         /*
//          * Convert Mirror addr to normal addr:
//          * 0x2008-0x3FFF  => 0x2000-0x2007
//          */
//         addr &= ~(CPU_MEM_MIRROR_PPU_ADDR_MASK);
//         *val = cpu_dev.mem.reg_PPU[addr];
//         return 0;
//     }

//     /* APU and I/O registers */
//     if (addr < CPU_MEM_EXP_BASE_ADDR)
//     {
//         addr &= CPU_MEM_APU_ADDR_MASK;
//         *val = cpu_dev.mem.reg_APU[addr];
//         return 0;
//     }

//     /* TODO: add Expansion memory for mappers */

//     return 1;
// }

// uint8_t CpuSetValToMem(uint16_t addr, uint8_t val)
// {
//     if (addr < CPU_MEM_PPU_REGS_BASE_ADDR)
//     {
//         /*
//          * Convert Mirror addr to normal addr:
//          * 0x0800-0x0FFF
//          * 0x1000-0x17FF  => 0x000-0x07FF
//          * 0x1800-0x1FFF
//          */
//         addr &= ~(CPU_MEM_MIRROR_RAM_ADDR_MASK);
//         cpu_dev.mem.int_RAM[addr] = val;
//         return 0;
//     }

//     /* PPU registers */
//     if (addr < CPU_MEM_APU_IO_REGS_BASE_ADDR)
//     {
//         /*
//          * Convert Mirror addr to normal addr:
//          * 0x2008-0x3FFF  => 0x2000-0x2007
//          */
//         addr &= ~(CPU_MEM_MIRROR_PPU_ADDR_MASK);
//         cpu_dev.mem.reg_PPU[addr] = val;
//         return 0;
//     }

//     /* APU and I/O registers */
//     if (addr < CPU_MEM_EXP_BASE_ADDR)
//     {
//         addr &= CPU_MEM_APU_ADDR_MASK;
//         cpu_dev.mem.reg_APU[addr] = val;
//         return 0;
//     }

//     /* TODO: add Expansion memory for mappers */

//     return 1;
// }

// void CpuDebugPrintMemory(uint16_t start_addr, uint16_t size)
// {
//     uint8_t val;
//     uint8_t res;

//     for (uint16_t addr = start_addr; addr < start_addr + size; addr += 8)
//     {
//         printf("0x%04x: ", addr);
//         for (uint8_t i = 0; i < 8; i++)
//         {
//             uint16_t tmp = addr + i;
//             //printf("%x, %x, %x\n", tmp, tmp >> 8, tmp &0xFF);
//             res = CpuGetValFromMem(tmp, &val);
//             if (res != 1)
//             {
//                 printf("0x%02x ", val);
//             }
//             else
//             {
//                 printf("\n\nError: Out of range.");
//                 return;
//             }
//         }
//         printf("\n");
//     }
// }

// void CpuDebugPrintStatusReg(void)
// {
//     printf("NV-BDIZC\n");

//     for (uint8_t i = 8; i > 0; i--)
//     {
//         printf("%d", (cpu_dev.regs.reg_P >> i - 1) & 0x01);
//     }

//     printf("\n");
// }
