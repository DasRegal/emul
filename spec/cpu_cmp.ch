source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * CMP compares A with M as A - M without storing the result:
         *   C = A >= M   (unsigned; no borrow, the old C is NOT used)
         *   Z = A == M
         *   N = bit 7 of (A - M) & 0xFF
         * A, memory and V, D, I stay as they were.
         *
         * Value placement used by the addressing mode specs:
         *   0x40 - A
         *   0x40 - the operand at the effective address: A == M, so Z = 1, C = 1, N = 0
         *   0x41 - a decoy at an address the CPU must not take the operand from
         *          (0x40 - 0x41 = 0xFF: Z = 0, C = 0, N = 1)
         *
         * Before each run N, Z, C are preset to the opposite of the "equal" result
         * (N = 1, Z = 0, C = 0), so CMP has to write all three of them.
         */
        const uint8_t a_start     = 0x40;
        const uint8_t operand     = 0x40;
        const uint8_t decoy       = 0x41;
        const uint8_t flags_equal = CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK;

        /* Clears memory and places one CMP instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadCmp(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr, sets A, X, Y and presets N = 1, Z = 0, C = 0. */
        void TestStartCpu(uint8_t a, uint8_t x, uint8_t y)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = a;
            cpu_dev_ptr->regs.reg_X = x;
            cpu_dev_ptr->regs.reg_Y = y;
            TestSetFlag(CPU_FLAG_N_MASK, true);
            TestSetFlag(CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK, false);
        }

        /* Runs CMP #operand from the given A. `trace` may be NULL. */
        void TestRunCmpImmediate(uint8_t a, uint8_t operand, test_bus_cycle_t *trace)
        {
            TestLoadCmp(0xC9, operand, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestCpuRunInstruction(trace, 2);
        }

        /* N, Z, C of P: the flags CMP writes. */
        uint8_t TestNzc(void)
        {
            return cpu_dev_ptr->regs.reg_P & (CPU_FLAG_N_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK);
        }

        describe("CMP #imm ($C9)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunCmpImmediate(a_start, operand, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0xC9);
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

            it("must compare A with the operand: Z = 1, C = 1, N = 0")
            {
                TestNzc() to_eq(flags_equal);
            }

            it("must not change A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_start);
            }
        }

        describe("CMP zpg ($C5)")
        {
            test_bus_cycle_t cycle[5];

            TestLoadCmp(0xC5, 0x42, 0x00);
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

            it("must compare A with the operand at $0042")
            {
                TestNzc() to_eq(flags_equal);
            }

            it("must not change A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_start);
            }

            it("must not change memory")
            {
                test_mem[0x0042] to_eq(operand);
            }
        }

        describe("CMP zpg,X ($D5)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[6];

                TestLoadCmp(0xD5, 0x42, 0x00);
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

                it("must compare A with the operand at $0047")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[6];

                TestLoadCmp(0xD5, 0xF0, 0x00);
                test_mem[0x0010] = operand;
                test_mem[0x0110] = decoy;

                TestStartCpu(a_start, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the operand from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must compare A with the operand at $0010")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }
        }

        describe("CMP abs ($CD)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadCmp(0xCD, 0x34, 0x12);
            test_mem[0x1234] = operand;
            test_mem[0x0034] = decoy;       /* the low byte alone taken as a zero page address */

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

            it("must compare A with the operand at $1234")
            {
                TestNzc() to_eq(flags_equal);
            }
        }

        describe("CMP abs,X ($DD)")
        {
            context("same page: $1234 + X($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadCmp(0xDD, 0x34, 0x12);
                test_mem[0x1234] = decoy;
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

                it("must compare A with the operand at $1239")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadCmp(0xDD, 0xF0, 0x12);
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

                it("must compare A with the operand at $1310, not the dummy read")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }
        }

        describe("CMP abs,Y ($D9)")
        {
            context("same page: $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadCmp(0xD9, 0x34, 0x12);
                test_mem[0x1234] = decoy;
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

                it("must compare A with the operand at $1239")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }

            context("page crossed: $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadCmp(0xD9, 0xF0, 0x12);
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

                it("must compare A with the operand at $1310, not the dummy read")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }
        }

        describe("CMP (ind,X) ($C1)")
        {
            context("pointer $20 + X($04) = $24 -> $1234")
            {
                test_bus_cycle_t cycle[8];

                TestLoadCmp(0xC1, 0x20, 0x00);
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

                it("must compare A with the operand at $1234")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }

            context("pointer wrap: $FE + X($01) = $FF, high byte from $00")
            {
                test_bus_cycle_t cycle[8];

                TestLoadCmp(0xC1, 0xFE, 0x00);
                test_mem[0x00FF] = 0x34;
                test_mem[0x0000] = 0x12;
                test_mem[0x0100] = 0x56;        /* decoy high byte -> $5634 */
                test_mem[0x1234] = operand;
                test_mem[0x5634] = decoy;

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

                it("must compare A with the operand at $1234")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }
        }

        describe("CMP (ind),Y ($D1)")
        {
            context("same page: ($20) = $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[7];

                TestLoadCmp(0xD1, 0x20, 0x00);
                TestMemoryWriteWord(0x0020, 0x1234);
                test_mem[0x1234] = decoy;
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

                it("must compare A with the operand at $1239")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }

            context("page crossed: ($20) = $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[8];

                TestLoadCmp(0xD1, 0x20, 0x00);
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

                it("must compare A with the operand at $1310, not the dummy read")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }

            context("pointer wrap: ($FF) takes the high byte from $00")
            {
                test_bus_cycle_t cycle[7];

                TestLoadCmp(0xD1, 0xFF, 0x00);
                test_mem[0x00FF] = 0x34;
                test_mem[0x0000] = 0x12;
                test_mem[0x0100] = 0x56;        /* decoy high byte -> $5634 */
                test_mem[0x1234] = operand;
                test_mem[0x5634] = decoy;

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

                it("must compare A with the operand at $1234")
                {
                    TestNzc() to_eq(flags_equal);
                }
            }
        }

        describe("CMP flags")
        {
            typedef struct
            {
                uint8_t a;
                uint8_t mem;
                bool    negative;
                bool    zero;
                bool    carry;
            } cmp_case_t;

            const cmp_case_t cases[] =
            {
                /*  A     M     N      Z      C                                            */
                { 0x40, 0x40, false, true,  true  },   /* A == M                           */
                { 0x50, 0x40, false, false, true  },   /* A > M: 0x10                      */
                { 0x40, 0x50, true,  false, false },   /* A < M: 0xF0                      */
                { 0x00, 0x00, false, true,  true  },   /* zero == zero                     */
                { 0xFF, 0xFF, false, true,  true  },   /* 0xFF == 0xFF                     */
                { 0xFF, 0x00, true,  false, true  },   /* 0xFF: N = 1, yet A >= M          */
                { 0x00, 0xFF, false, false, false },   /* 0x01: N = 0, yet A < M           */
                { 0x80, 0x01, false, false, true  },   /* unsigned 128 > 1 (signed -128)   */
                { 0x01, 0x80, true,  false, false },   /* unsigned 1 < 128: 0x81           */
                { 0x7F, 0x80, true,  false, false },   /* 0xFF                             */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must set C when A >= M (unsigned)")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCmpImmediate(cases[i].a, cases[i].mem, NULL);
                    cases[i].carry to_eq(TestIsFlagSet(CPU_FLAG_C_MASK));
                }
            }

            it("must set Z when A == M")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCmpImmediate(cases[i].a, cases[i].mem, NULL);
                    cases[i].zero to_eq(TestIsFlagSet(CPU_FLAG_Z_MASK));
                }
            }

            it("must copy bit 7 of A - M into N")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCmpImmediate(cases[i].a, cases[i].mem, NULL);
                    cases[i].negative to_eq(TestIsFlagSet(CPU_FLAG_N_MASK));
                }
            }

            it("must not change A")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCmpImmediate(cases[i].a, cases[i].mem, NULL);
                    cases[i].a to_eq(cpu_dev_ptr->regs.reg_A);
                }
            }

            context("clearing flags set before CMP")
            {
                it("must clear Z and C and set N for A < M")
                {
                    TestLoadCmp(0xC9, 0x50, 0x00);
                    TestStartCpu(0x40, 0x00, 0x00);
                    TestSetFlag(CPU_FLAG_N_MASK, false);
                    TestSetFlag(CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK, true);
                    TestCpuRunInstruction(NULL, 2);

                    TestNzc() to_eq(CPU_FLAG_N_MASK);
                }
            }

            context("the old C is not a borrow (unlike SBC)")
            {
                it("must give Z = 1 for A == M with C = 0 before CMP")
                {
                    /* SBC with C = 0 would compute $40 - $40 - 1 = $FF */
                    TestRunCmpImmediate(0x40, 0x40, NULL);
                    true to_eq(TestIsFlagSet(CPU_FLAG_Z_MASK));
                }

                it("must give C = 0 for A < M with C = 1 before CMP")
                {
                    TestLoadCmp(0xC9, 0x41, 0x00);
                    TestStartCpu(0x40, 0x00, 0x00);
                    TestSetFlag(CPU_FLAG_C_MASK, true);
                    TestCpuRunInstruction(NULL, 2);

                    false to_eq(TestIsFlagSet(CPU_FLAG_C_MASK));
                }
            }

            context("flags CMP must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_V_MASK | CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* $80 - $01 overflows as signed (-128 - 1): SBC would set V here, CMP must not */
                it("must keep V, D, I cleared, even on signed overflow")
                {
                    TestLoadCmp(0xC9, 0x01, 0x00);
                    TestStartCpu(0x80, 0x00, 0x00);
                    TestSetFlag(kept_flags, false);
                    TestCpuRunInstruction(NULL, 2);

                    0 to_eq((cpu_dev_ptr->regs.reg_P & kept_flags));
                }

                it("must keep V, D, I set")
                {
                    TestLoadCmp(0xC9, 0x40, 0x00);
                    TestStartCpu(0x40, 0x00, 0x00);
                    TestSetFlag(kept_flags, true);
                    TestCpuRunInstruction(NULL, 2);

                    kept_flags to_eq((cpu_dev_ptr->regs.reg_P & kept_flags));
                }
            }
        }

        describe("CMP; BEQ")
        {
            /* The usual idiom: CMP #imm, then branch on Z */
            test_bus_cycle_t cycle[7];

            TestMemoryClear();
            test_mem[rom_addr]     = 0xC9;      /* CMP #$40 */
            test_mem[rom_addr + 1] = 0x40;
            test_mem[rom_addr + 2] = 0xF0;      /* BEQ +$10 */
            test_mem[rom_addr + 3] = 0x10;
            TestStartCpu(0x40, 0x00, 0x00);
            TestCpuRunInstruction(cycle, 2 + 3);

            it("must take the branch: fetch $8014 in cycle 6")
            {
                (rom_addr + 0x14) to_eq(cycle[6].addr);
            }
        }
    }
}
