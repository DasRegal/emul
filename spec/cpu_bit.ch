source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * BIT tests memory bits against A without changing A or memory:
         *   Z = (A & M) == 0
         *   N = bit 7 of M  (of the memory value, not of A & M)
         *   V = bit 6 of M  (of the memory value, not of A & M)
         * C, I, D stay as they were.
         *
         * NMOS 6502 (NES 2A03) has only two modes: zpg ($24) and abs ($2C).
         * BIT #imm, zpg,X and abs,X exist only on the 65C02.
         *
         * Value placement used by the addressing mode specs:
         *   0xC0 - the value at the effective address: N = 1, V = 1
         *   0x0F - A, so A & M = 0 and Z = 1
         *   0x3F - a decoy at an address the CPU must not read
         *          (A & 0x3F != 0, N = 0, V = 0: reading it gives other flags)
         */
        const uint8_t value  = 0xC0;
        const uint8_t a_keep = 0x0F;
        const uint8_t decoy  = 0x3F;

        /* Clears memory and places one BIT instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadBit(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr, sets A and clears N, V, Z. */
        void TestStartCpu(uint8_t a)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = a;
            TestSetFlag(CPU_FLAG_N_MASK | CPU_FLAG_V_MASK | CPU_FLAG_Z_MASK, false);
        }

        /* Runs BIT $42 with A = `a` and M = `mem_value`. */
        void TestRunBitZpg(uint8_t a, uint8_t mem_value)
        {
            TestLoadBit(0x24, 0x42, 0x00);
            test_mem[0x0042] = mem_value;
            TestStartCpu(a);
            TestCpuRunInstruction(NULL, 3);
        }

        /* Runs BIT $1234 with A = `a` and M = `mem_value`. */
        void TestRunBitAbs(uint8_t a, uint8_t mem_value)
        {
            TestLoadBit(0x2C, 0x34, 0x12);
            test_mem[0x1234] = mem_value;
            TestStartCpu(a);
            TestCpuRunInstruction(NULL, 4);
        }

        describe("BIT zpg ($24)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[5];

            TestLoadBit(0x24, 0x42, 0x00);
            test_mem[0x0042] = value;
            test_mem[0x0043] = decoy;

            TestStartCpu(a_keep);
            TestCpuRunInstruction(cycle, 3);

            it("must fetch the opcode in cycle 1")
            {
                rom_addr to_eq(cycle[1].addr);
                0x24     to_eq(cycle[1].data);
            }

            it("must read the zero page address in cycle 2")
            {
                rom_addr + 1 to_eq(cycle[2].addr);
                true         to_eq(cycle[2].rw);
            }

            it("must read the value from $0042 in cycle 3")
            {
                0x0042 to_eq(cycle[3].addr);
                true   to_eq(cycle[3].rw);
            }

            it("must fetch the next opcode in cycle 4 (2 bytes, 3 cycles)")
            {
                rom_addr + 2 to_eq(cycle[4].addr);
                true         to_eq(cycle[4].rw);
            }

            it("must set Z, N, V from the value at $0042")
            {
                true to_eq(TestIsFlagSet(CPU_FLAG_Z_MASK));
                true to_eq(TestIsFlagSet(CPU_FLAG_N_MASK));
                true to_eq(TestIsFlagSet(CPU_FLAG_V_MASK));
            }

            it("must not change A")
            {
                a_keep to_eq(cpu_dev_ptr->regs.reg_A);
            }

            it("must not change memory")
            {
                value to_eq(test_mem[0x0042]);
            }
        }

        describe("BIT abs ($2C)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadBit(0x2C, 0x34, 0x12);
            test_mem[0x1234] = value;
            test_mem[0x0034] = decoy;     /* the low byte alone taken as a zero page address */

            TestStartCpu(a_keep);
            TestCpuRunInstruction(cycle, 4);

            it("must fetch the opcode in cycle 1")
            {
                rom_addr to_eq(cycle[1].addr);
                0x2C     to_eq(cycle[1].data);
            }

            it("must read the address bytes in cycles 2-3")
            {
                rom_addr + 1 to_eq(cycle[2].addr);
                rom_addr + 2 to_eq(cycle[3].addr);
            }

            it("must read the value from $1234 in cycle 4")
            {
                0x1234 to_eq(cycle[4].addr);
                true   to_eq(cycle[4].rw);
            }

            it("must fetch the next opcode in cycle 5 (3 bytes, 4 cycles)")
            {
                rom_addr + 3 to_eq(cycle[5].addr);
                true         to_eq(cycle[5].rw);
            }

            it("must set Z, N, V from the value at $1234")
            {
                true to_eq(TestIsFlagSet(CPU_FLAG_Z_MASK));
                true to_eq(TestIsFlagSet(CPU_FLAG_N_MASK));
                true to_eq(TestIsFlagSet(CPU_FLAG_V_MASK));
            }

            it("must not change A")
            {
                a_keep to_eq(cpu_dev_ptr->regs.reg_A);
            }
        }

        describe("BIT flags")
        {
            typedef struct
            {
                uint8_t a;
                uint8_t mem;
                bool    zero;
                bool    negative;
                bool    overflow;
            } bit_case_t;

            const bit_case_t cases[] =
            {
                /*  A     M     Z      N      V                                            */
                { 0xFF, 0x00, true,  false, false },   /* nothing set in M                 */
                { 0x01, 0x01, false, false, false },   /* common bit: Z = 0                */
                { 0x0F, 0xC0, true,  true,  true  },   /* A & M = 0, but N, V still from M */
                { 0xFF, 0x80, false, true,  false },   /* bit 7 only                       */
                { 0xFF, 0x40, false, false, true  },   /* bit 6 only                       */
                { 0x00, 0xFF, true,  true,  true  },   /* A = 0: always Z                  */
                { 0x3F, 0xFF, false, true,  true  },   /* A & M = 0x3F: N, V from M, not   */
                                                       /* from the result                  */
                { 0xC0, 0x01, true,  false, false },   /* bits 7, 6 of A do not matter     */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must set Z when A & M = 0")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunBitZpg(cases[i].a, cases[i].mem);
                    cases[i].zero to_eq(TestIsFlagSet(CPU_FLAG_Z_MASK));
                }
            }

            it("must copy bit 7 of M into N")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunBitZpg(cases[i].a, cases[i].mem);
                    cases[i].negative to_eq(TestIsFlagSet(CPU_FLAG_N_MASK));
                }
            }

            it("must copy bit 6 of M into V")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunBitZpg(cases[i].a, cases[i].mem);
                    cases[i].overflow to_eq(TestIsFlagSet(CPU_FLAG_V_MASK));
                }
            }

            it("must not change A")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunBitZpg(cases[i].a, cases[i].mem);
                    cases[i].a to_eq(cpu_dev_ptr->regs.reg_A);
                }
            }

            it("must set the same flags in abs mode")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    uint8_t expected = (cases[i].zero     ? CPU_FLAG_Z_MASK : 0) |
                                       (cases[i].negative ? CPU_FLAG_N_MASK : 0) |
                                       (cases[i].overflow ? CPU_FLAG_V_MASK : 0);

                    TestRunBitAbs(cases[i].a, cases[i].mem);
                    expected to_eq(cpu_dev_ptr->regs.reg_P & (CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_V_MASK));
                }
            }

            context("clearing flags set before BIT")
            {
                it("must clear N and V when bits 7, 6 of M are 0")
                {
                    TestLoadBit(0x24, 0x42, 0x00);
                    test_mem[0x0042] = 0x01;
                    TestStartCpu(0x01);
                    TestSetFlag(CPU_FLAG_N_MASK | CPU_FLAG_V_MASK, true);
                    TestCpuRunInstruction(NULL, 3);

                    0 to_eq(cpu_dev_ptr->regs.reg_P & (CPU_FLAG_N_MASK | CPU_FLAG_V_MASK));
                }

                it("must clear Z when A & M != 0")
                {
                    TestLoadBit(0x24, 0x42, 0x00);
                    test_mem[0x0042] = 0x01;
                    TestStartCpu(0x01);
                    TestSetFlag(CPU_FLAG_Z_MASK, true);
                    TestCpuRunInstruction(NULL, 3);

                    false to_eq(TestIsFlagSet(CPU_FLAG_Z_MASK));
                }
            }

            context("flags BIT must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_C_MASK | CPU_FLAG_I_MASK | CPU_FLAG_D_MASK;

                it("must keep C, I, D set")
                {
                    TestLoadBit(0x24, 0x42, 0x00);
                    test_mem[0x0042] = 0x00;
                    TestStartCpu(0xFF);
                    TestSetFlag(kept_flags, true);
                    TestCpuRunInstruction(NULL, 3);

                    kept_flags to_eq(cpu_dev_ptr->regs.reg_P & kept_flags);
                }

                it("must keep C, I, D cleared")
                {
                    TestLoadBit(0x24, 0x42, 0x00);
                    test_mem[0x0042] = 0xFF;
                    TestStartCpu(0xFF);
                    TestSetFlag(kept_flags, false);
                    TestCpuRunInstruction(NULL, 3);

                    0 to_eq(cpu_dev_ptr->regs.reg_P & kept_flags);
                }
            }
        }

        describe("BIT bus access")
        {
            it("must never write to the bus")
            {
                test_bus_cycle_t cycle[6];

                TestLoadBit(0x2C, 0x34, 0x12);
                test_mem[0x1234] = value;
                TestStartCpu(a_keep);
                TestCpuRunInstruction(cycle, 4);

                for (int i = 1; i <= 5; i++)
                {
                    true to_eq(cycle[i].rw);
                }
            }
        }
    }
}
