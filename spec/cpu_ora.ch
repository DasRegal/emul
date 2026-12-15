source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * Value placement used by the addressing mode specs:
         *   0x3C - the operand at the effective address, so A = 0x0F | 0x3C = 0x3F
         *   0xEE - a decoy at an address the CPU must not take the operand from
         *          (0x0F | 0xEE = 0xEF, so reading it gives a different result)
         */
        const uint8_t operand = 0x3C;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_start = 0x0F;
        const uint8_t a_ora   = 0x3F;

        /* Clears memory and places one ORA instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadOra(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr and sets A, X, Y. */
        void TestStartCpu(uint8_t a, uint8_t x, uint8_t y)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = a;
            cpu_dev_ptr->regs.reg_X = x;
            cpu_dev_ptr->regs.reg_Y = y;
        }

        /* Runs ORA #operand from the given A. `trace` may be NULL. */
        void TestRunOraImmediate(uint8_t a, uint8_t operand, test_bus_cycle_t *trace)
        {
            TestLoadOra(0x09, operand, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestCpuRunInstruction(trace, 2);
        }

        describe("ORA #imm ($09)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunOraImmediate(a_start, operand, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0x09);
            }

            it("must read the operand in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            it("must fetch the next opcode in cycle 3 (2 cycles)")
            {
                cycle[3].addr to_eq(rom_addr + 2);
                cycle[3].rw   to_eq(true);
            }

            it("must OR the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_ora);
            }
        }

        describe("ORA zpg ($05)")
        {
            test_bus_cycle_t cycle[5];

            TestLoadOra(0x05, 0x42, 0x00);
            test_mem[0x0042] = operand;

            TestStartCpu(a_start, 0x00, 0x00);
            TestCpuRunInstruction(cycle, 3);

            it("must read the zero page address in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            it("must read the operand from $0042 in cycle 3")
            {
                cycle[3].addr to_eq(0x0042);
                cycle[3].rw   to_eq(true);
            }

            it("must fetch the next opcode in cycle 4 (3 cycles)")
            {
                cycle[4].addr to_eq(rom_addr + 2);
            }

            it("must OR the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_ora);
            }
        }

        describe("ORA zpg,X ($15)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[6];

                TestLoadOra(0x15, 0x42, 0x00);
                test_mem[0x0042] = decoy;
                test_mem[0x0047] = operand;

                TestStartCpu(a_start, 0x05, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the zero page address in cycle 2")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                }

                it("must dummy-read the unindexed address $0042 in cycle 3")
                {
                    cycle[3].addr to_eq(0x0042);
                    cycle[3].rw   to_eq(true);
                }

                it("must read the operand from $0047 in cycle 4")
                {
                    cycle[4].addr to_eq(0x0047);
                    cycle[4].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 5 (4 cycles)")
                {
                    cycle[5].addr to_eq(rom_addr + 2);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[6];

                TestLoadOra(0x15, 0xF0, 0x00);
                test_mem[0x0010] = operand;
                test_mem[0x0110] = decoy;

                TestStartCpu(a_start, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the operand from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }
        }

        describe("ORA abs ($0D)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadOra(0x0D, 0x34, 0x12);
            test_mem[0x1234] = operand;

            TestStartCpu(a_start, 0x00, 0x00);
            TestCpuRunInstruction(cycle, 4);

            it("must read the address low byte in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
            }

            it("must read the address high byte in cycle 3")
            {
                cycle[3].addr to_eq(rom_addr + 2);
            }

            it("must read the operand from $1234 in cycle 4")
            {
                cycle[4].addr to_eq(0x1234);
                cycle[4].rw   to_eq(true);
            }

            it("must fetch the next opcode in cycle 5 (4 cycles)")
            {
                cycle[5].addr to_eq(rom_addr + 3);
            }

            it("must OR the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_ora);
            }
        }

        describe("ORA abs,X ($1D)")
        {
            context("same page: $1234 + X($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadOra(0x1D, 0x34, 0x12);
                test_mem[0x1239] = operand;

                TestStartCpu(a_start, 0x05, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the address bytes in cycles 2-3")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                    cycle[3].addr to_eq(rom_addr + 2);
                }

                it("must read the operand from $1239 in cycle 4")
                {
                    cycle[4].addr to_eq(0x1239);
                    cycle[4].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 5 (4 cycles)")
                {
                    cycle[5].addr to_eq(rom_addr + 3);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadOra(0x1D, 0xF0, 0x12);
                test_mem[0x1210] = decoy;
                test_mem[0x1310] = operand;

                TestStartCpu(a_start, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 5);

                it("must dummy-read $1210 (high byte not fixed yet) in cycle 4")
                {
                    cycle[4].addr to_eq(0x1210);
                    cycle[4].rw   to_eq(true);
                }

                it("must read the operand from $1310 in cycle 5")
                {
                    cycle[5].addr to_eq(0x1310);
                    cycle[5].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 6 (+1 cycle)")
                {
                    cycle[6].addr to_eq(rom_addr + 3);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }
        }

        describe("ORA abs,Y ($19)")
        {
            context("same page: $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadOra(0x19, 0x34, 0x12);
                test_mem[0x1239] = operand;

                TestStartCpu(a_start, 0x00, 0x05);
                TestCpuRunInstruction(cycle, 4);

                it("must read the address bytes in cycles 2-3")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                    cycle[3].addr to_eq(rom_addr + 2);
                }

                it("must read the operand from $1239 in cycle 4")
                {
                    cycle[4].addr to_eq(0x1239);
                    cycle[4].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 5 (4 cycles)")
                {
                    cycle[5].addr to_eq(rom_addr + 3);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }

            context("page crossed: $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadOra(0x19, 0xF0, 0x12);
                test_mem[0x1210] = decoy;
                test_mem[0x1310] = operand;

                TestStartCpu(a_start, 0x00, 0x20);
                TestCpuRunInstruction(cycle, 5);

                it("must dummy-read $1210 (high byte not fixed yet) in cycle 4")
                {
                    cycle[4].addr to_eq(0x1210);
                    cycle[4].rw   to_eq(true);
                }

                it("must read the operand from $1310 in cycle 5")
                {
                    cycle[5].addr to_eq(0x1310);
                    cycle[5].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 6 (+1 cycle)")
                {
                    cycle[6].addr to_eq(rom_addr + 3);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }
        }

        describe("ORA (ind,X) ($01)")
        {
            context("pointer $20 + X($04) = $24 -> $1234")
            {
                test_bus_cycle_t cycle[8];

                TestLoadOra(0x01, 0x20, 0x00);
                test_mem[0x0020] = decoy;
                TestMemoryWriteWord(0x0024, 0x1234);
                test_mem[0x1234] = operand;

                TestStartCpu(a_start, 0x04, 0x00);
                TestCpuRunInstruction(cycle, 6);

                it("must read the pointer in cycle 2")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                }

                it("must dummy-read the unindexed pointer $0020 in cycle 3")
                {
                    cycle[3].addr to_eq(0x0020);
                    cycle[3].rw   to_eq(true);
                }

                it("must read the address low byte from $0024 in cycle 4")
                {
                    cycle[4].addr to_eq(0x0024);
                }

                it("must read the address high byte from $0025 in cycle 5")
                {
                    cycle[5].addr to_eq(0x0025);
                }

                it("must read the operand from $1234 in cycle 6")
                {
                    cycle[6].addr to_eq(0x1234);
                    cycle[6].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 7 (6 cycles)")
                {
                    cycle[7].addr to_eq(rom_addr + 2);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }

            context("pointer wrap: $FE + X($01) = $FF, high byte from $00")
            {
                test_bus_cycle_t cycle[8];

                TestLoadOra(0x01, 0xFE, 0x00);
                test_mem[0x00FF] = 0x34;
                test_mem[0x0000] = 0x12;
                test_mem[0x0100] = 0x56;        /* decoy high byte -> $5634 */
                test_mem[0x1234] = operand;

                TestStartCpu(a_start, 0x01, 0x00);
                TestCpuRunInstruction(cycle, 6);

                it("must read the address low byte from $00FF in cycle 4")
                {
                    cycle[4].addr to_eq(0x00FF);
                }

                it("must read the address high byte from $0000, not $0100, in cycle 5")
                {
                    cycle[5].addr to_eq(0x0000);
                }

                it("must read the operand from $1234 in cycle 6")
                {
                    cycle[6].addr to_eq(0x1234);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }
        }

        describe("ORA (ind),Y ($11)")
        {
            context("same page: ($20) = $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[7];

                TestLoadOra(0x11, 0x20, 0x00);
                TestMemoryWriteWord(0x0020, 0x1234);
                test_mem[0x1239] = operand;

                TestStartCpu(a_start, 0x00, 0x05);
                TestCpuRunInstruction(cycle, 5);

                it("must read the pointer in cycle 2")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                }

                it("must read the address low byte from $0020 in cycle 3")
                {
                    cycle[3].addr to_eq(0x0020);
                }

                it("must read the address high byte from $0021 in cycle 4")
                {
                    cycle[4].addr to_eq(0x0021);
                }

                it("must read the operand from $1239 in cycle 5")
                {
                    cycle[5].addr to_eq(0x1239);
                    cycle[5].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 6 (5 cycles)")
                {
                    cycle[6].addr to_eq(rom_addr + 2);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }

            context("page crossed: ($20) = $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[8];

                TestLoadOra(0x11, 0x20, 0x00);
                TestMemoryWriteWord(0x0020, 0x12F0);
                test_mem[0x1210] = decoy;
                test_mem[0x1310] = operand;

                TestStartCpu(a_start, 0x00, 0x20);
                TestCpuRunInstruction(cycle, 6);

                it("must dummy-read $1210 (high byte not fixed yet) in cycle 5")
                {
                    cycle[5].addr to_eq(0x1210);
                    cycle[5].rw   to_eq(true);
                }

                it("must read the operand from $1310 in cycle 6")
                {
                    cycle[6].addr to_eq(0x1310);
                    cycle[6].rw   to_eq(true);
                }

                it("must fetch the next opcode in cycle 7 (+1 cycle)")
                {
                    cycle[7].addr to_eq(rom_addr + 2);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }

            context("pointer wrap: ($FF) takes the high byte from $00")
            {
                test_bus_cycle_t cycle[7];

                TestLoadOra(0x11, 0xFF, 0x00);
                test_mem[0x00FF] = 0x34;
                test_mem[0x0000] = 0x12;
                test_mem[0x0100] = 0x56;        /* decoy high byte -> $5634 */
                test_mem[0x1234] = operand;

                TestStartCpu(a_start, 0x00, 0x00);
                TestCpuRunInstruction(cycle, 5);

                it("must read the address high byte from $0000, not $0100, in cycle 4")
                {
                    cycle[4].addr to_eq(0x0000);
                }

                it("must read the operand from $1234 in cycle 5")
                {
                    cycle[5].addr to_eq(0x1234);
                }

                it("must OR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_ora);
                }
            }
        }

        describe("ORA result and flags")
        {
            typedef struct
            {
                uint8_t a;
                uint8_t operand;
                uint8_t result;
                bool    negative;
                bool    zero;
            } ora_case_t;

            const ora_case_t cases[] =
            {
                /*  A     M     A | M   N      Z                                */
                { 0x00, 0x00, 0x00,   false, true  },   /* nothing set                */
                { 0x00, 0xFF, 0xFF,   true,  false },   /* all bits from M            */
                { 0xFF, 0x00, 0xFF,   true,  false },   /* all bits from A            */
                { 0xAA, 0x55, 0xFF,   true,  false },   /* no common bits             */
                { 0x0F, 0x3C, 0x3F,   false, false },   /* common bits stay set       */
                { 0xFF, 0xFF, 0xFF,   true,  false },   /* not zero, unlike EOR       */
                { 0x80, 0x01, 0x81,   true,  false },   /* bit 7 from A               */
                { 0x01, 0x80, 0x81,   true,  false },   /* bit 7 from M               */
                { 0x42, 0x42, 0x42,   false, false },   /* A | A = A                  */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* Runs one case. N and Z are preset to the opposite of the expected ones. */
            void TestRunCase(ora_case_t test_case)
            {
                TestLoadOra(0x09, test_case.operand, 0x00);
                TestStartCpu(test_case.a, 0x00, 0x00);
                TestSetFlag(CPU_FLAG_N_MASK, !test_case.negative);
                TestSetFlag(CPU_FLAG_Z_MASK, !test_case.zero);
                TestCpuRunInstruction(NULL, 2);
            }

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must store A | M in A")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    cpu_dev_ptr->regs.reg_A to_eq(cases[i].result);
                }
            }

            it("must set N from bit 7 of the result")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(cases[i].negative);
                }
            }

            it("must set Z only when the result is zero")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(cases[i].zero);
                }
            }

            context("flags ORA must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_C_MASK | CPU_FLAG_V_MASK |
                                           CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* Runs ORA with C, V, D, I preset and returns them afterwards. */
                uint8_t TestRunKeptFlags(uint8_t a, uint8_t operand, bool preset)
                {
                    TestLoadOra(0x09, operand, 0x00);
                    TestStartCpu(a, 0x00, 0x00);
                    TestSetFlag(kept_flags, preset);
                    TestCpuRunInstruction(NULL, 2);
                    return cpu_dev_ptr->regs.reg_P & kept_flags;
                }

                it("must keep C, V, D, I set")
                {
                    TestRunKeptFlags(0x0F, 0x3C, true) to_eq(kept_flags);
                }

                it("must keep C, V, D, I cleared")
                {
                    TestRunKeptFlags(0x40, 0x40, false) to_eq(0);
                }
            }
        }

        describe("what ORA must not touch")
        {
            TestLoadOra(0x05, 0x42, 0x00);
            test_mem[0x0042] = operand;
            TestStartCpu(a_start, 0x22, 0x33);
            cpu_dev_ptr->regs.reg_S = 0x44;
            TestCpuRunInstruction(NULL, 3);

            it("must not change memory")
            {
                test_mem[0x0042] to_eq(operand);
            }

            it("must not change X")
            {
                cpu_dev_ptr->regs.reg_X to_eq(0x22);
            }

            it("must not change Y")
            {
                cpu_dev_ptr->regs.reg_Y to_eq(0x33);
            }

            it("must not change S")
            {
                cpu_dev_ptr->regs.reg_S to_eq(0x44);
            }
        }
    }
}
