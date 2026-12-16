source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * ROR rotates right through C: old C -> bit 7 ... bit 0 -> new C.
         *
         * Value placement used by the addressing mode specs:
         *   0x41 - the value at the effective address, ROR with C = 1 gives 0xA0
         *   0xEE - a decoy at an address the CPU must not modify
         *   0x5A - A for the memory modes: ROR on memory must not touch A
         *
         * ROR on memory is a read-modify-write instruction: it reads the value,
         * writes the unmodified value back (dummy write), then writes the result.
         */
        const uint8_t value   = 0x41;
        const uint8_t rotated = 0xA0;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_keep  = 0x5A;

        /* Clears memory and places one ROR instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadRor(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr and sets A, X, Y with C = 1. */
        void TestStartCpu(uint8_t a, uint8_t x, uint8_t y)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = a;
            cpu_dev_ptr->regs.reg_X = x;
            cpu_dev_ptr->regs.reg_Y = y;
            TestSetFlag(CPU_FLAG_C_MASK, true);
        }

        /* Runs ROR A from the given A and carry. `trace` may be NULL. */
        void TestRunRorAcc(uint8_t a, bool carry_in, test_bus_cycle_t *trace)
        {
            TestLoadRor(0x6A, 0x00, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestSetFlag(CPU_FLAG_C_MASK, carry_in);
            TestCpuRunInstruction(trace, 2);
        }

        describe("ROR A ($6A)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunRorAcc(value, true, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0x6A);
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

            it("must rotate A right through C")
            {
                cpu_dev_ptr->regs.reg_A to_eq(rotated);
            }
        }

        describe("ROR zpg ($66)")
        {
            test_bus_cycle_t cycle[7];

            TestLoadRor(0x66, 0x42, 0x00);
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

            it("must write the rotated value to $0042 in cycle 5")
            {
                cycle[5].addr to_eq(0x0042);
                cycle[5].rw   to_eq(false);
                cycle[5].data to_eq(rotated);
            }

            it("must fetch the next opcode in cycle 6 (5 cycles)")
            {
                cycle[6].addr to_eq(rom_addr + 2);
                cycle[6].rw   to_eq(true);
            }

            it("must leave the rotated value in memory")
            {
                test_mem[0x0042] to_eq(rotated);
            }

            it("must not touch A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_keep);
            }
        }

        describe("ROR zpg,X ($76)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[8];

                TestLoadRor(0x76, 0x42, 0x00);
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

                it("must write the rotated value to $0047 in cycle 6")
                {
                    cycle[6].addr to_eq(0x0047);
                    cycle[6].rw   to_eq(false);
                    cycle[6].data to_eq(rotated);
                }

                it("must fetch the next opcode in cycle 7 (6 cycles)")
                {
                    cycle[7].addr to_eq(rom_addr + 2);
                }

                it("must leave the rotated value in memory")
                {
                    test_mem[0x0047] to_eq(rotated);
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

                TestLoadRor(0x76, 0xF0, 0x00);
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
                    test_mem[0x0010] to_eq(rotated);
                }

                it("must not modify $0110")
                {
                    test_mem[0x0110] to_eq(decoy);
                }
            }
        }

        describe("ROR abs ($6E)")
        {
            test_bus_cycle_t cycle[8];

            TestLoadRor(0x6E, 0x34, 0x12);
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

            it("must write the rotated value to $1234 in cycle 6")
            {
                cycle[6].addr to_eq(0x1234);
                cycle[6].rw   to_eq(false);
                cycle[6].data to_eq(rotated);
            }

            it("must fetch the next opcode in cycle 7 (6 cycles)")
            {
                cycle[7].addr to_eq(rom_addr + 3);
            }

            it("must leave the rotated value in memory")
            {
                test_mem[0x1234] to_eq(rotated);
            }

            it("must not touch A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_keep);
            }
        }

        describe("ROR abs,X ($7E)")
        {
            context("same page: $1234 + X($05) = $1239 (still 7 cycles)")
            {
                test_bus_cycle_t cycle[9];

                TestLoadRor(0x7E, 0x34, 0x12);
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

                it("must write the rotated value to $1239 in cycle 7")
                {
                    cycle[7].addr to_eq(0x1239);
                    cycle[7].rw   to_eq(false);
                    cycle[7].data to_eq(rotated);
                }

                it("must fetch the next opcode in cycle 8 (7 cycles)")
                {
                    cycle[8].addr to_eq(rom_addr + 3);
                }

                it("must leave the rotated value in memory")
                {
                    test_mem[0x1239] to_eq(rotated);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310 (no extra cycle)")
            {
                test_bus_cycle_t cycle[9];

                TestLoadRor(0x7E, 0xF0, 0x12);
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

                it("must write the rotated value to $1310 in cycle 7")
                {
                    cycle[7].addr to_eq(0x1310);
                    cycle[7].rw   to_eq(false);
                    cycle[7].data to_eq(rotated);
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

        describe("ROR result and flags")
        {
            typedef struct
            {
                uint8_t value;
                bool    carry_in;
                uint8_t result;
                bool    carry;
                bool    zero;
                bool    negative;
            } ror_case_t;

            const ror_case_t cases[] =
            {
                /*  value C in   result C      Z      N                                */
                { 0x02, false, 0x01,  false, false, false },   /* C = 0 enters bit 7             */
                { 0x02, true,  0x81,  false, false, true  },   /* C = 1 enters bit 7             */
                { 0x00, false, 0x00,  false, true,  false },   /* zero stays zero                */
                { 0x00, true,  0x80,  false, false, true  },   /* only the old C                 */
                { 0x01, false, 0x00,  true,  true,  false },   /* bit 0 -> C, zero               */
                { 0x01, true,  0x80,  true,  false, true  },   /* bit 0 -> C, C -> bit 7         */
                { 0x80, false, 0x40,  false, false, false },   /* bit 7 -> bit 6, N = 0          */
                { 0xFE, true,  0xFF,  false, false, true  },   /* all ones, C = 0                */
                { 0xFF, false, 0x7F,  true,  false, false },   /* all ones, C was 0              */
                { 0xFF, true,  0xFF,  true,  false, true  },   /* nothing changes                */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* Sets C to the incoming carry, and N and Z to the opposite of the expected ones. */
            void TestPresetFlags(ror_case_t test_case)
            {
                TestSetFlag(CPU_FLAG_C_MASK, test_case.carry_in);
                TestSetFlag(CPU_FLAG_N_MASK, !test_case.negative);
                TestSetFlag(CPU_FLAG_Z_MASK, !test_case.zero);
            }

            /* C, Z, N expected after the case. */
            uint8_t TestExpectedCzn(ror_case_t test_case)
            {
                return (test_case.carry    ? CPU_FLAG_C_MASK : 0) |
                       (test_case.zero     ? CPU_FLAG_Z_MASK : 0) |
                       (test_case.negative ? CPU_FLAG_N_MASK : 0);
            }

            /* C, Z, N of P. */
            uint8_t TestCzn(void)
            {
                return cpu_dev_ptr->regs.reg_P & (CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK);
            }

            void TestRunCaseAcc(ror_case_t test_case)
            {
                TestLoadRor(0x6A, 0x00, 0x00);
                TestStartCpu(test_case.value, 0x00, 0x00);
                TestPresetFlags(test_case);
                TestCpuRunInstruction(NULL, 2);
            }

            void TestRunCaseZpg(ror_case_t test_case)
            {
                TestLoadRor(0x66, 0x42, 0x00);
                test_mem[0x0042] = test_case.value;
                TestStartCpu(a_keep, 0x00, 0x00);
                TestPresetFlags(test_case);
                TestCpuRunInstruction(NULL, 5);
            }

            /* hopa labels only the first check of each iteration, so one check per loop */
            context("ROR A")
            {
                it("must store the result in A")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunCaseAcc(cases[i]);
                        cpu_dev_ptr->regs.reg_A to_eq(cases[i].result);
                    }
                }

                it("must take C from bit 0 of the old value")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunCaseAcc(cases[i]);
                        TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(cases[i].carry);
                    }
                }

                it("must set Z only when the result is zero")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunCaseAcc(cases[i]);
                        TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(cases[i].zero);
                    }
                }

                it("must set N from bit 7 of the result (the old C)")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunCaseAcc(cases[i]);
                        TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(cases[i].negative);
                    }
                }
            }

            context("ROR on memory")
            {
                it("must store the same result in memory")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunCaseZpg(cases[i]);
                        test_mem[0x0042] to_eq(cases[i].result);
                    }
                }

                it("must set C, Z, N from the memory value, not from A")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunCaseZpg(cases[i]);
                        TestCzn() to_eq(TestExpectedCzn(cases[i]));
                    }
                }
            }

            context("flags ROR must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_V_MASK | CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* Runs ROR A on `a` with V, D, I preset and returns them afterwards. */
                uint8_t TestRunKeptFlags(uint8_t a, bool preset)
                {
                    TestLoadRor(0x6A, 0x00, 0x00);
                    TestStartCpu(a, 0x00, 0x00);
                    TestSetFlag(kept_flags, preset);
                    TestCpuRunInstruction(NULL, 2);
                    return cpu_dev_ptr->regs.reg_P & kept_flags;
                }

                it("must keep V, D, I set")
                {
                    TestRunKeptFlags(0x01, true) to_eq(kept_flags);
                }

                it("must keep V, D, I cleared, even when bit 7 changes")
                {
                    TestRunKeptFlags(0x01, false) to_eq(0);
                }
            }
        }

        describe("registers ROR on memory must not touch")
        {
            TestLoadRor(0x66, 0x42, 0x00);
            test_mem[0x0042] = value;
            TestStartCpu(0x11, 0x22, 0x33);
            cpu_dev_ptr->regs.reg_S = 0x44;
            TestCpuRunInstruction(NULL, 5);

            it("must not change A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(0x11);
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

        describe("ROR A nine times")
        {
            /* A and C form a 9-bit ring: nine rotations bring every bit back */
            const int count = 9;
            int       i     = 0;

            TestMemoryClear();
            while (i < count)
            {
                test_mem[rom_addr + i] = 0x6A;
                i++;
            }
            TestStartCpu(0xB2, 0x00, 0x00);
            TestCpuRun(NULL, count * 2);

            it("must restore A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(0xB2);
            }

            it("must restore C")
            {
                TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(true);
            }
        }

        describe("16-bit shift right: LSR, then ROR on the other byte")
        {
            /* The bit pushed out of one byte must enter the other one through C */
            TestLoadRor(0x46, 0x11, 0x66);     /* LSR $11; ROR $10 */
            test_mem[rom_addr + 3] = 0x10;
            TestMemoryWriteWord(0x0010, 0x2502);

            TestStartCpu(a_keep, 0x00, 0x00);
            TestCpuRunInstruction(NULL, 5 + 5);

            it("must give $81 in the low byte")
            {
                test_mem[0x0010] to_eq(0x81);
            }

            it("must give $12 in the high byte")
            {
                test_mem[0x0011] to_eq(0x12);
            }
        }
    }
}
