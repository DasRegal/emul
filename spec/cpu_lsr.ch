source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * LSR shifts right: 0 -> bit 7 ... bit 0 -> C. The old C is not used, N is always 0.
         *
         * Value placement used by the addressing mode specs:
         *   0x41 - the value at the effective address, LSR with C = 1 gives 0x20
         *   0xEE - a decoy at an address the CPU must not modify
         *   0x5A - A for the memory modes: LSR on memory must not touch A
         *
         * LSR on memory is a read-modify-write instruction: it reads the value,
         * writes the unmodified value back (dummy write), then writes the result.
         */
        const uint8_t value   = 0x41;
        const uint8_t shifted = 0x20;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_keep  = 0x5A;

        /* Clears memory and places one LSR instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadLsr(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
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

        /* Runs LSR A from the given A and carry. `trace` may be NULL. */
        void TestRunLsrAcc(uint8_t a, bool carry_in, test_bus_cycle_t *trace)
        {
            TestLoadLsr(0x4A, 0x00, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestSetFlag(CPU_FLAG_C_MASK, carry_in);
            TestCpuRunInstruction(trace, 2);
        }

        describe("LSR A ($4A)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunLsrAcc(value, true, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0x4A);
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

            it("must shift A right")
            {
                cpu_dev_ptr->regs.reg_A to_eq(shifted);
            }
        }

        describe("LSR zpg ($46)")
        {
            test_bus_cycle_t cycle[7];

            TestLoadLsr(0x46, 0x42, 0x00);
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

        describe("LSR zpg,X ($56)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[8];

                TestLoadLsr(0x56, 0x42, 0x00);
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

                TestLoadLsr(0x56, 0xF0, 0x00);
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

        describe("LSR abs ($4E)")
        {
            test_bus_cycle_t cycle[8];

            TestLoadLsr(0x4E, 0x34, 0x12);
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

        describe("LSR abs,X ($5E)")
        {
            context("same page: $1234 + X($05) = $1239 (still 7 cycles)")
            {
                test_bus_cycle_t cycle[9];

                TestLoadLsr(0x5E, 0x34, 0x12);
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

                TestLoadLsr(0x5E, 0xF0, 0x12);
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

        describe("LSR result and flags")
        {
            typedef struct
            {
                uint8_t value;
                bool    carry_in;
                uint8_t result;
                bool    carry;
                bool    zero;
                bool    negative;
            } lsr_case_t;

            const lsr_case_t cases[] =
            {
                /*  value C in   result C      Z      N                                */
                { 0x02, false, 0x01,  false, false, false },   /* plain shift                    */
                { 0x02, true,  0x01,  false, false, false },   /* the old C does not enter bit 7 */
                { 0x01, false, 0x00,  true,  true,  false },   /* bit 0 -> C, zero               */
                { 0x00, true,  0x00,  false, true,  false },   /* zero stays zero, C = 0         */
                { 0x80, true,  0x40,  false, false, false },   /* bit 7 -> bit 6, N = 0          */
                { 0xFF, false, 0x7F,  true,  false, false },   /* all ones                       */
                { 0xFF, true,  0x7F,  true,  false, false },   /* all ones, the old C is set     */
                { 0xAA, true,  0x55,  false, false, false },   /* bit 0 is 0: C = 0              */
                { 0x55, false, 0x2A,  true,  false, false },   /* bit 0 is 1: C = 1              */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* Sets C to the incoming carry, and N and Z to the opposite of the expected ones. */
            void TestPresetFlags(lsr_case_t test_case)
            {
                TestSetFlag(CPU_FLAG_C_MASK, test_case.carry_in);
                TestSetFlag(CPU_FLAG_N_MASK, !test_case.negative);
                TestSetFlag(CPU_FLAG_Z_MASK, !test_case.zero);
            }

            /* C, Z, N expected after the case. */
            uint8_t TestExpectedCzn(lsr_case_t test_case)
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

            void TestRunCaseAcc(lsr_case_t test_case)
            {
                TestLoadLsr(0x4A, 0x00, 0x00);
                TestStartCpu(test_case.value, 0x00, 0x00);
                TestPresetFlags(test_case);
                TestCpuRunInstruction(NULL, 2);
            }

            void TestRunCaseZpg(lsr_case_t test_case)
            {
                TestLoadLsr(0x46, 0x42, 0x00);
                test_mem[0x0042] = test_case.value;
                TestStartCpu(a_keep, 0x00, 0x00);
                TestPresetFlags(test_case);
                TestCpuRunInstruction(NULL, 5);
            }

            /* hopa labels only the first check of each iteration, so one check per loop */
            context("LSR A")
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

                it("must always clear N: bit 7 of the result is 0")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunCaseAcc(cases[i]);
                        TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(cases[i].negative);
                    }
                }
            }

            context("LSR on memory")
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

            context("flags LSR must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_V_MASK | CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* Runs LSR A on `a` with V, D, I preset and returns them afterwards. */
                uint8_t TestRunKeptFlags(uint8_t a, bool preset)
                {
                    TestLoadLsr(0x4A, 0x00, 0x00);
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
                    TestRunKeptFlags(0x80, false) to_eq(0);
                }
            }
        }

        describe("registers LSR on memory must not touch")
        {
            TestLoadLsr(0x46, 0x42, 0x00);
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
    }
}
