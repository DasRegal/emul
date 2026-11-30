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
         *   0x41 - the value at the effective address, ASL gives 0x82
         *   0xEE - a decoy at an address the CPU must not modify
         *   0x5A - A for the memory modes: ASL on memory must not touch A
         *
         * ASL on memory is a read-modify-write instruction: it reads the value,
         * writes the unmodified value back (dummy write), then writes the result.
         */
        const uint8_t value   = 0x41;
        const uint8_t shifted = 0x82;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_keep  = 0x5A;

        /* Clears memory and places one ASL instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadAsl(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr and sets A, X, Y with C cleared. */
        void TestStartCpu(uint8_t a, uint8_t x, uint8_t y)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = a;
            cpu_dev_ptr->regs.reg_X = x;
            cpu_dev_ptr->regs.reg_Y = y;
            TestSetFlag(CPU_FLAG_C_MASK, false);
        }

        /* Runs ASL A from the given A and carry. `trace` may be NULL. */
        void TestRunAslAcc(uint8_t a, bool carry_in, test_bus_cycle_t *trace)
        {
            TestLoadAsl(0x0A, 0x00, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestSetFlag(CPU_FLAG_C_MASK, carry_in);
            TestCpuRunInstruction(trace, 2);
        }

        /* Runs ASL $42 on the given memory value. */
        void TestRunAslZpg(uint8_t mem_value)
        {
            TestLoadAsl(0x06, 0x42, 0x00);
            test_mem[0x0042] = mem_value;
            TestStartCpu(a_keep, 0x00, 0x00);
            TestCpuRunInstruction(NULL, 5);
        }

        describe("ASL A ($0A)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunAslAcc(0x41, false, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0x0A);
            }

            it("must dummy-read the next byte in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            it("must fetch the next opcode in cycle 3 (1 byte, 2 cycles)")
            {
                cycle[3].addr to_eq(rom_addr + 1);
                cycle[3].rw   to_eq(true);
            }

            it("must shift A left")
            {
                cpu_dev_ptr->regs.reg_A to_eq(shifted);
            }
        }

        describe("ASL zpg ($06)")
        {
            test_bus_cycle_t cycle[7];

            TestLoadAsl(0x06, 0x42, 0x00);
            test_mem[0x0042] = value;

            TestStartCpu(a_keep, 0x00, 0x00);
            TestCpuRunInstruction(cycle, 5);

            it("must read the zero page address in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            it("must read the value from $0042 in cycle 3")
            {
                cycle[3].addr to_eq(0x0042);
                cycle[3].rw   to_eq(true);
            }

            it("must write the unmodified value back to $0042 in cycle 4")
            {
                cycle[4].addr to_eq(0x0042);
                cycle[4].rw   to_eq(false);
                cycle[4].data to_eq(value);
            }

            it("must write the shifted value to $0042 in cycle 5")
            {
                cycle[5].addr to_eq(0x0042);
                cycle[5].rw   to_eq(false);
                cycle[5].data to_eq(shifted);
            }

            it("must fetch the next opcode in cycle 6 (5 cycles)")
            {
                cycle[6].addr to_eq(rom_addr + 2);
                cycle[6].rw   to_eq(true);
            }

            it("must leave the shifted value in memory")
            {
                test_mem[0x0042] to_eq(shifted);
            }

            it("must not touch A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_keep);
            }
        }

        describe("ASL zpg,X ($16)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAsl(0x16, 0x42, 0x00);
                test_mem[0x0042] = decoy;
                test_mem[0x0047] = value;

                TestStartCpu(a_keep, 0x05, 0x00);
                TestCpuRunInstruction(cycle, 6);

                it("must read the zero page address in cycle 2")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                }

                it("must dummy-read the unindexed address $0042 in cycle 3")
                {
                    cycle[3].addr to_eq(0x0042);
                    cycle[3].rw   to_eq(true);
                }

                it("must read the value from $0047 in cycle 4")
                {
                    cycle[4].addr to_eq(0x0047);
                    cycle[4].rw   to_eq(true);
                }

                it("must write the unmodified value back to $0047 in cycle 5")
                {
                    cycle[5].addr to_eq(0x0047);
                    cycle[5].rw   to_eq(false);
                    cycle[5].data to_eq(value);
                }

                it("must write the shifted value to $0047 in cycle 6")
                {
                    cycle[6].addr to_eq(0x0047);
                    cycle[6].rw   to_eq(false);
                    cycle[6].data to_eq(shifted);
                }

                it("must fetch the next opcode in cycle 7 (6 cycles)")
                {
                    cycle[7].addr to_eq(rom_addr + 2);
                }

                it("must leave the shifted value in memory")
                {
                    test_mem[0x0047] to_eq(shifted);
                }

                it("must not modify the unindexed address")
                {
                    test_mem[0x0042] to_eq(decoy);
                }

                it("must not touch A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_keep);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAsl(0x16, 0xF0, 0x00);
                test_mem[0x0010] = value;
                test_mem[0x0110] = decoy;

                TestStartCpu(a_keep, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 6);

                it("must read the value from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must write the result to $0010")
                {
                    cycle[6].addr to_eq(0x0010);
                    test_mem[0x0010] to_eq(shifted);
                }

                it("must not modify $0110")
                {
                    test_mem[0x0110] to_eq(decoy);
                }
            }
        }

        describe("ASL abs ($0E)")
        {
            test_bus_cycle_t cycle[8];

            TestLoadAsl(0x0E, 0x34, 0x12);
            test_mem[0x1234] = value;

            TestStartCpu(a_keep, 0x00, 0x00);
            TestCpuRunInstruction(cycle, 6);

            it("must read the address low byte in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
            }

            it("must read the address high byte in cycle 3")
            {
                cycle[3].addr to_eq(rom_addr + 2);
            }

            it("must read the value from $1234 in cycle 4")
            {
                cycle[4].addr to_eq(0x1234);
                cycle[4].rw   to_eq(true);
            }

            it("must write the unmodified value back to $1234 in cycle 5")
            {
                cycle[5].addr to_eq(0x1234);
                cycle[5].rw   to_eq(false);
                cycle[5].data to_eq(value);
            }

            it("must write the shifted value to $1234 in cycle 6")
            {
                cycle[6].addr to_eq(0x1234);
                cycle[6].rw   to_eq(false);
                cycle[6].data to_eq(shifted);
            }

            it("must fetch the next opcode in cycle 7 (6 cycles)")
            {
                cycle[7].addr to_eq(rom_addr + 3);
            }

            it("must leave the shifted value in memory")
            {
                test_mem[0x1234] to_eq(shifted);
            }

            it("must not touch A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_keep);
            }
        }

        describe("ASL abs,X ($1E)")
        {
            context("same page: $1234 + X($05) = $1239 (still 7 cycles)")
            {
                test_bus_cycle_t cycle[9];

                TestLoadAsl(0x1E, 0x34, 0x12);
                test_mem[0x1239] = value;

                TestStartCpu(a_keep, 0x05, 0x00);
                TestCpuRunInstruction(cycle, 7);

                it("must read the address bytes in cycles 2-3")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                    cycle[3].addr to_eq(rom_addr + 2);
                }

                it("must dummy-read $1239 in cycle 4")
                {
                    cycle[4].addr to_eq(0x1239);
                    cycle[4].rw   to_eq(true);
                }

                it("must read the value from $1239 in cycle 5")
                {
                    cycle[5].addr to_eq(0x1239);
                    cycle[5].rw   to_eq(true);
                }

                it("must write the unmodified value back to $1239 in cycle 6")
                {
                    cycle[6].addr to_eq(0x1239);
                    cycle[6].rw   to_eq(false);
                    cycle[6].data to_eq(value);
                }

                it("must write the shifted value to $1239 in cycle 7")
                {
                    cycle[7].addr to_eq(0x1239);
                    cycle[7].rw   to_eq(false);
                    cycle[7].data to_eq(shifted);
                }

                it("must fetch the next opcode in cycle 8 (7 cycles)")
                {
                    cycle[8].addr to_eq(rom_addr + 3);
                }

                it("must leave the shifted value in memory")
                {
                    test_mem[0x1239] to_eq(shifted);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310 (no extra cycle)")
            {
                test_bus_cycle_t cycle[9];

                TestLoadAsl(0x1E, 0xF0, 0x12);
                test_mem[0x1210] = decoy;
                test_mem[0x1310] = value;

                TestStartCpu(a_keep, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 7);

                it("must dummy-read $1210 (high byte not fixed yet) in cycle 4")
                {
                    cycle[4].addr to_eq(0x1210);
                    cycle[4].rw   to_eq(true);
                }

                it("must read the value from $1310 in cycle 5")
                {
                    cycle[5].addr to_eq(0x1310);
                    cycle[5].rw   to_eq(true);
                }

                it("must write the shifted value to $1310 in cycle 7")
                {
                    cycle[7].addr to_eq(0x1310);
                    cycle[7].rw   to_eq(false);
                    cycle[7].data to_eq(shifted);
                }

                it("must fetch the next opcode in cycle 8 (7 cycles)")
                {
                    cycle[8].addr to_eq(rom_addr + 3);
                }

                it("must not modify $1210")
                {
                    test_mem[0x1210] to_eq(decoy);
                }
            }
        }

        describe("ASL result and flags")
        {
            typedef struct
            {
                uint8_t a;
                uint8_t result;
                bool    carry;
                bool    zero;
                bool    negative;
            } asl_case_t;

            const asl_case_t cases[] =
            {
                /*  A     A<<1  C      Z      N                              */
                { 0x01, 0x02, false, false, false },   /* plain shift          */
                { 0x40, 0x80, false, false, true  },   /* bit 6 -> bit 7       */
                { 0x80, 0x00, true,  true,  false },   /* bit 7 -> C, zero     */
                { 0xC0, 0x80, true,  false, true  },   /* bit 7 -> C, negative */
                { 0x00, 0x00, false, true,  false },   /* zero stays zero      */
                { 0xFF, 0xFE, true,  false, true  },   /* all ones             */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must store A << 1 in A")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunAslAcc(cases[i].a, false, NULL);
                    cpu_dev_ptr->regs.reg_A to_eq(cases[i].result);
                }
            }

            it("must move bit 7 into C")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunAslAcc(cases[i].a, false, NULL);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(cases[i].carry);
                }
            }

            it("must set Z only when the result is zero")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunAslAcc(cases[i].a, false, NULL);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(cases[i].zero);
                }
            }

            it("must set N from bit 7 of the result")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunAslAcc(cases[i].a, false, NULL);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(cases[i].negative);
                }
            }

            context("incoming carry")
            {
                it("must not shift C into bit 0 (unlike ROL)")
                {
                    TestRunAslAcc(0x01, true, NULL);
                    cpu_dev_ptr->regs.reg_A to_eq(0x02);
                }

                it("must clear C when bit 7 was 0")
                {
                    TestRunAslAcc(0x01, true, NULL);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(false);
                }
            }

            context("on memory")
            {
                it("must take C from bit 7 of the memory value, not of A")
                {
                    TestRunAslZpg(0x80);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(true);
                }

                it("must set Z from the memory result, not from A")
                {
                    TestRunAslZpg(0x80);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(true);
                }

                it("must set N from the memory result")
                {
                    TestRunAslZpg(0x40);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(true);
                }
            }

            context("flags ASL must not touch")
            {
                it("must keep V set")
                {
                    TestLoadAsl(0x0A, 0x00, 0x00);
                    TestStartCpu(0x01, 0x00, 0x00);
                    TestSetFlag(CPU_FLAG_V_MASK, true);
                    TestCpuRunInstruction(NULL, 2);
                    TestIsFlagSet(CPU_FLAG_V_MASK) to_eq(true);
                }

                it("must keep V cleared")
                {
                    TestLoadAsl(0x0A, 0x00, 0x00);
                    TestStartCpu(0x40, 0x00, 0x00);
                    TestSetFlag(CPU_FLAG_V_MASK, false);
                    TestCpuRunInstruction(NULL, 2);
                    TestIsFlagSet(CPU_FLAG_V_MASK) to_eq(false);
                }

                it("must keep I")
                {
                    TestRunAslAcc(0x00, false, NULL);
                    TestIsFlagSet(CPU_FLAG_I_MASK) to_eq(true);
                }
            }
        }
    }
}
