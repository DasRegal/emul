source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * DEC subtracts 1 from memory: M = M - 1 (0x00 wraps to 0xFF).
         *   Z = result == 0
         *   N = bit 7 of the result
         * C, V, D, I and registers A, X, Y, S stay as they were (no borrow in C).
         *
         * DEC is a read-modify-write instruction: it reads the value, writes the
         * unmodified value back (dummy write), then writes the result.
         *
         * Value placement used by the addressing mode specs:
         *   0x41 - the value at the effective address, DEC gives 0x40
         *   0xEE - a decoy at an address the CPU must not modify
         */
        const uint8_t value       = 0x41;
        const uint8_t decremented = 0x40;
        const uint8_t decoy       = 0xEE;

        /* Clears memory and places one DEC instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadDec(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr and sets X. */
        void TestStartCpu(uint8_t x)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_X = x;
        }

        /* Runs DEC $42 on `mem_value`. N and Z are preset to the opposite of the expected ones. */
        void TestRunDecZpg(uint8_t mem_value, bool negative, bool zero)
        {
            TestLoadDec(0xC6, 0x42, 0x00);
            test_mem[0x0042] = mem_value;
            TestStartCpu(0x00);
            TestSetFlag(CPU_FLAG_N_MASK, !negative);
            TestSetFlag(CPU_FLAG_Z_MASK, !zero);
            TestCpuRunInstruction(NULL, 5);
        }

        describe("DEC zpg ($C6)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[7];

            TestLoadDec(0xC6, 0x42, 0x00);
            test_mem[0x0042] = value;
            test_mem[0x0047] = decoy;       /* $42 + X: the address must not be indexed */

            TestStartCpu(0x05);
            TestCpuRunInstruction(cycle, 5);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0xC6);
            }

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

            it("must write the decremented value to $0042 in cycle 5")
            {
                cycle[5].addr to_eq(0x0042);
                cycle[5].rw   to_eq(false);
                cycle[5].data to_eq(decremented);
            }

            it("must fetch the next opcode in cycle 6 (2 bytes, 5 cycles)")
            {
                cycle[6].addr to_eq(rom_addr + 2);
                cycle[6].rw   to_eq(true);
            }

            it("must leave the decremented value in memory")
            {
                test_mem[0x0042] to_eq(decremented);
            }

            it("must not modify $0047")
            {
                test_mem[0x0047] to_eq(decoy);
            }
        }

        describe("DEC zpg,X ($D6)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[8];

                TestLoadDec(0xD6, 0x42, 0x00);
                test_mem[0x0042] = decoy;
                test_mem[0x0047] = value;

                TestStartCpu(0x05);
                TestCpuRunInstruction(cycle, 6);

                it("must fetch the opcode in cycle 1")
                {
                    cycle[1].addr to_eq(rom_addr);
                    cycle[1].data to_eq(0xD6);
                }

                it("must read the zero page address in cycle 2")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                    cycle[2].rw   to_eq(true);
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

                it("must write the decremented value to $0047 in cycle 6")
                {
                    cycle[6].addr to_eq(0x0047);
                    cycle[6].rw   to_eq(false);
                    cycle[6].data to_eq(decremented);
                }

                it("must fetch the next opcode in cycle 7 (2 bytes, 6 cycles)")
                {
                    cycle[7].addr to_eq(rom_addr + 2);
                    cycle[7].rw   to_eq(true);
                }

                it("must leave the decremented value in memory")
                {
                    test_mem[0x0047] to_eq(decremented);
                }

                it("must not modify the unindexed address")
                {
                    test_mem[0x0042] to_eq(decoy);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[8];

                TestLoadDec(0xD6, 0xF0, 0x00);
                test_mem[0x0010] = value;
                test_mem[0x0110] = decoy;

                TestStartCpu(0x20);
                TestCpuRunInstruction(cycle, 6);

                it("must read the value from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must write the result to $0010")
                {
                    cycle[6].addr to_eq(0x0010);
                    test_mem[0x0010] to_eq(decremented);
                }

                it("must not modify $0110")
                {
                    test_mem[0x0110] to_eq(decoy);
                }
            }
        }

        describe("DEC abs ($CE)")
        {
            test_bus_cycle_t cycle[8];

            TestLoadDec(0xCE, 0x34, 0x12);
            test_mem[0x1234] = value;
            test_mem[0x1239] = decoy;       /* $1234 + X: the address must not be indexed */

            TestStartCpu(0x05);
            TestCpuRunInstruction(cycle, 6);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0xCE);
            }

            it("must read the address low byte in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            it("must read the address high byte in cycle 3")
            {
                cycle[3].addr to_eq(rom_addr + 2);
                cycle[3].rw   to_eq(true);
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

            it("must write the decremented value to $1234 in cycle 6")
            {
                cycle[6].addr to_eq(0x1234);
                cycle[6].rw   to_eq(false);
                cycle[6].data to_eq(decremented);
            }

            it("must fetch the next opcode in cycle 7 (3 bytes, 6 cycles)")
            {
                cycle[7].addr to_eq(rom_addr + 3);
                cycle[7].rw   to_eq(true);
            }

            it("must leave the decremented value in memory")
            {
                test_mem[0x1234] to_eq(decremented);
            }

            it("must not modify $1239")
            {
                test_mem[0x1239] to_eq(decoy);
            }
        }

        describe("DEC abs,X ($DE)")
        {
            context("same page: $1234 + X($05) = $1239 (still 7 cycles)")
            {
                test_bus_cycle_t cycle[9];

                TestLoadDec(0xDE, 0x34, 0x12);
                test_mem[0x1234] = decoy;
                test_mem[0x1239] = value;

                TestStartCpu(0x05);
                TestCpuRunInstruction(cycle, 7);

                it("must fetch the opcode in cycle 1")
                {
                    cycle[1].addr to_eq(rom_addr);
                    cycle[1].data to_eq(0xDE);
                }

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

                it("must write the decremented value to $1239 in cycle 7")
                {
                    cycle[7].addr to_eq(0x1239);
                    cycle[7].rw   to_eq(false);
                    cycle[7].data to_eq(decremented);
                }

                it("must fetch the next opcode in cycle 8 (3 bytes, 7 cycles)")
                {
                    cycle[8].addr to_eq(rom_addr + 3);
                    cycle[8].rw   to_eq(true);
                }

                it("must leave the decremented value in memory")
                {
                    test_mem[0x1239] to_eq(decremented);
                }

                it("must not modify the unindexed address")
                {
                    test_mem[0x1234] to_eq(decoy);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310 (no extra cycle)")
            {
                test_bus_cycle_t cycle[9];

                TestLoadDec(0xDE, 0xF0, 0x12);
                test_mem[0x1210] = decoy;
                test_mem[0x1310] = value;

                TestStartCpu(0x20);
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

                it("must write the unmodified value back to $1310 in cycle 6")
                {
                    cycle[6].addr to_eq(0x1310);
                    cycle[6].rw   to_eq(false);
                    cycle[6].data to_eq(value);
                }

                it("must write the decremented value to $1310 in cycle 7")
                {
                    cycle[7].addr to_eq(0x1310);
                    cycle[7].rw   to_eq(false);
                    cycle[7].data to_eq(decremented);
                }

                it("must fetch the next opcode in cycle 8 (3 bytes, 7 cycles)")
                {
                    cycle[8].addr to_eq(rom_addr + 3);
                    cycle[8].rw   to_eq(true);
                }

                it("must leave the decremented value in memory")
                {
                    test_mem[0x1310] to_eq(decremented);
                }

                it("must not modify $1210")
                {
                    test_mem[0x1210] to_eq(decoy);
                }
            }
        }

        describe("DEC result and flags")
        {
            typedef struct
            {
                uint8_t mem;
                uint8_t result;
                bool    negative;
                bool    zero;
            } dec_case_t;

            const dec_case_t cases[] =
            {
                /*  M     M-1   N      Z                                     */
                { 0x02, 0x01, false, false },   /* plain decrement           */
                { 0x01, 0x00, false, true  },   /* down to zero              */
                { 0x00, 0xFF, true,  false },   /* wraps to 0xFF             */
                { 0xFF, 0xFE, true,  false },   /* negative stays negative   */
                { 0x81, 0x80, true,  false },   /* only bit 7 is left        */
                { 0x80, 0x7F, false, false },   /* N from the result, not M  */
                { 0x10, 0x0F, false, false },   /* borrow from the high half */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must store M - 1 in memory")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunDecZpg(cases[i].mem, cases[i].negative, cases[i].zero);
                    test_mem[0x0042] to_eq(cases[i].result);
                }
            }

            it("must set N from bit 7 of the result")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunDecZpg(cases[i].mem, cases[i].negative, cases[i].zero);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(cases[i].negative);
                }
            }

            it("must set Z only when the result is zero")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunDecZpg(cases[i].mem, cases[i].negative, cases[i].zero);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(cases[i].zero);
                }
            }

            context("flags DEC must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_C_MASK | CPU_FLAG_V_MASK |
                                           CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* Runs DEC on `mem_value` with C, V, D, I preset and returns them afterwards. */
                uint8_t TestRunKeptFlags(uint8_t mem_value, bool preset)
                {
                    TestLoadDec(0xC6, 0x42, 0x00);
                    test_mem[0x0042] = mem_value;
                    TestStartCpu(0x00);
                    TestSetFlag(kept_flags, preset);
                    TestCpuRunInstruction(NULL, 5);
                    return cpu_dev_ptr->regs.reg_P & kept_flags;
                }

                it("must keep C, V, D, I set on a wrap $00 -> $FF")
                {
                    TestRunKeptFlags(0x00, true) to_eq(kept_flags);
                }

                it("must keep C, V, D, I cleared on a wrap $00 -> $FF")
                {
                    TestRunKeptFlags(0x00, false) to_eq(0);
                }

                it("must keep C, V, D, I set on $80 -> $7F (signed overflow)")
                {
                    TestRunKeptFlags(0x80, true) to_eq(kept_flags);
                }

                it("must keep C, V, D, I cleared on $80 -> $7F (signed overflow)")
                {
                    TestRunKeptFlags(0x80, false) to_eq(0);
                }
            }
        }

        describe("registers DEC must not touch")
        {
            TestLoadDec(0xC6, 0x42, 0x00);
            test_mem[0x0042] = value;
            TestStartCpu(0x22);
            cpu_dev_ptr->regs.reg_A = 0x11;
            cpu_dev_ptr->regs.reg_Y = 0x33;
            cpu_dev_ptr->regs.reg_S = 0x44;
            TestCpuRunInstruction(NULL, 5);

            it("must not change A")
            {
                0x11 to_eq(cpu_dev_ptr->regs.reg_A);
            }

            it("must not change X")
            {
                0x22 to_eq(cpu_dev_ptr->regs.reg_X);
            }

            it("must not change Y")
            {
                0x33 to_eq(cpu_dev_ptr->regs.reg_Y);
            }

            it("must not change S")
            {
                0x44 to_eq(cpu_dev_ptr->regs.reg_S);
            }
        }
    }
}
