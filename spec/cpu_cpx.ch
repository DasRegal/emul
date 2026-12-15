source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * CPX compares X with M as X - M without storing the result:
         *   C = X >= M   (unsigned; no borrow, the old C is NOT used)
         *   Z = X == M
         *   N = bit 7 of (X - M) & 0xFF
         * A, X, Y, memory and V, D, I stay as they were.
         *
         * Only three modes exist: #imm ($E0), zpg ($E4) and abs ($EC).
         *
         * Values used by the addressing mode specs:
         *   0x40 - X
         *   0x40 - the operand at the effective address: X == M, so Z = 1, C = 1, N = 0
         *   0x41 - a decoy at an address the CPU must not take the operand from
         *          (0x40 - 0x41 = 0xFF: Z = 0, C = 0, N = 1)
         *   0x3F - A and Y: comparing the wrong register gives Z = 0, C = 0, N = 1
         *
         * Before each run N, Z, C are preset to the opposite of the "equal" result
         * (N = 1, Z = 0, C = 0), so CPX has to write all three of them.
         */
        const uint8_t x_start     = 0x40;
        const uint8_t operand     = 0x40;
        const uint8_t decoy       = 0x41;
        const uint8_t other_regs  = 0x3F;
        const uint8_t flags_equal = CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK;

        /* Clears memory and places one CPX instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadCpx(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr, sets the registers and presets N = 1, Z = 0, C = 0. */
        void TestStartCpu(uint8_t x)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = other_regs;
            cpu_dev_ptr->regs.reg_Y = other_regs;
            cpu_dev_ptr->regs.reg_X = x;
            TestSetFlag(CPU_FLAG_N_MASK, true);
            TestSetFlag(CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK, false);
        }

        /* Runs CPX #mem_value from the given X. `trace` may be NULL. */
        void TestRunCpxImmediate(uint8_t x, uint8_t mem_value, test_bus_cycle_t *trace)
        {
            TestLoadCpx(0xE0, mem_value, 0x00);
            TestStartCpu(x);
            TestCpuRunInstruction(trace, 2);
        }

        /* N, Z, C of P: the flags CPX writes. */
        uint8_t TestNzc(void)
        {
            return cpu_dev_ptr->regs.reg_P & (CPU_FLAG_N_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK);
        }

        describe("CPX #imm ($E0)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunCpxImmediate(x_start, operand, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0xE0);
            }

            it("must read the operand in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            it("must fetch the next opcode in cycle 3 (2 bytes, 2 cycles)")
            {
                cycle[3].addr to_eq(rom_addr + 2);
                cycle[3].rw   to_eq(true);
            }

            it("must compare X with the operand: Z = 1, C = 1, N = 0")
            {
                TestNzc() to_eq(flags_equal);
            }
        }

        describe("CPX zpg ($E4)")
        {
            test_bus_cycle_t cycle[5];

            TestLoadCpx(0xE4, 0x42, 0x00);
            test_mem[0x0042] = operand;
            test_mem[0x0082] = decoy;       /* $42 + X: the address must not be indexed */

            TestStartCpu(x_start);
            TestCpuRunInstruction(cycle, 3);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0xE4);
            }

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

            it("must fetch the next opcode in cycle 4 (2 bytes, 3 cycles)")
            {
                cycle[4].addr to_eq(rom_addr + 2);
                cycle[4].rw   to_eq(true);
            }

            it("must compare X with the operand at $0042")
            {
                TestNzc() to_eq(flags_equal);
            }

            it("must not change memory")
            {
                test_mem[0x0042] to_eq(operand);
            }
        }

        describe("CPX abs ($EC)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadCpx(0xEC, 0x34, 0x12);
            test_mem[0x1234] = operand;
            test_mem[0x0034] = decoy;       /* the low byte alone taken as a zero page address */
            test_mem[0x1274] = decoy;       /* $1234 + X: the address must not be indexed */

            TestStartCpu(x_start);
            TestCpuRunInstruction(cycle, 4);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0xEC);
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

            it("must read the operand from $1234 in cycle 4")
            {
                cycle[4].addr to_eq(0x1234);
                cycle[4].rw   to_eq(true);
            }

            it("must fetch the next opcode in cycle 5 (3 bytes, 4 cycles)")
            {
                cycle[5].addr to_eq(rom_addr + 3);
                cycle[5].rw   to_eq(true);
            }

            it("must compare X with the operand at $1234")
            {
                TestNzc() to_eq(flags_equal);
            }

            it("must not change memory")
            {
                test_mem[0x1234] to_eq(operand);
            }
        }

        describe("CPX flags")
        {
            typedef struct
            {
                uint8_t x;
                uint8_t mem;
                bool    negative;
                bool    zero;
                bool    carry;
            } cpx_case_t;

            const cpx_case_t cases[] =
            {
                /*  X     M     N      Z      C                                            */
                { 0x40, 0x40, false, true,  true  },   /* X == M                           */
                { 0x50, 0x40, false, false, true  },   /* X > M: 0x10                      */
                { 0x40, 0x50, true,  false, false },   /* X < M: 0xF0                      */
                { 0x00, 0x00, false, true,  true  },   /* zero == zero                     */
                { 0xFF, 0xFF, false, true,  true  },   /* 0xFF == 0xFF                     */
                { 0xFF, 0x00, true,  false, true  },   /* 0xFF: N = 1, yet X >= M          */
                { 0x00, 0xFF, false, false, false },   /* 0x01: N = 0, yet X < M           */
                { 0x80, 0x01, false, false, true  },   /* unsigned 128 > 1 (signed -128)   */
                { 0x01, 0x80, true,  false, false },   /* unsigned 1 < 128: 0x81           */
                { 0x7F, 0x80, true,  false, false },   /* 0xFF                             */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must set C when X >= M (unsigned)")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCpxImmediate(cases[i].x, cases[i].mem, NULL);
                    cases[i].carry to_eq(TestIsFlagSet(CPU_FLAG_C_MASK));
                }
            }

            it("must set Z when X == M")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCpxImmediate(cases[i].x, cases[i].mem, NULL);
                    cases[i].zero to_eq(TestIsFlagSet(CPU_FLAG_Z_MASK));
                }
            }

            it("must copy bit 7 of X - M into N")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCpxImmediate(cases[i].x, cases[i].mem, NULL);
                    cases[i].negative to_eq(TestIsFlagSet(CPU_FLAG_N_MASK));
                }
            }

            context("the old flags")
            {
                it("must clear Z and C and set N for X < M")
                {
                    TestLoadCpx(0xE0, 0x50, 0x00);
                    TestStartCpu(0x40);
                    TestSetFlag(CPU_FLAG_N_MASK, false);
                    TestSetFlag(CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK, true);
                    TestCpuRunInstruction(NULL, 2);

                    TestNzc() to_eq(CPU_FLAG_N_MASK);
                }

                it("must give the same result with C = 1 before CPX (C is not a borrow)")
                {
                    /* C = 0 before CPX is covered by all the other specs */
                    TestLoadCpx(0xE0, 0x40, 0x00);
                    TestStartCpu(0x40);
                    TestSetFlag(CPU_FLAG_C_MASK, true);
                    TestCpuRunInstruction(NULL, 2);

                    TestNzc() to_eq(flags_equal);
                }
            }

            context("flags CPX must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_V_MASK | CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* $80 - $01 overflows as signed (-128 - 1): SBC would set V here, CPX must not */
                it("must keep V, D, I cleared, even on signed overflow")
                {
                    TestLoadCpx(0xE0, 0x01, 0x00);
                    TestStartCpu(0x80);
                    TestSetFlag(kept_flags, false);
                    TestCpuRunInstruction(NULL, 2);

                    0 to_eq((cpu_dev_ptr->regs.reg_P & kept_flags));
                }

                it("must keep V, D, I set")
                {
                    TestLoadCpx(0xE0, 0x40, 0x00);
                    TestStartCpu(0x40);
                    TestSetFlag(kept_flags, true);
                    TestCpuRunInstruction(NULL, 2);

                    kept_flags to_eq((cpu_dev_ptr->regs.reg_P & kept_flags));
                }
            }
        }

        describe("registers CPX must not touch")
        {
            /* X - M = $30: differs from every register, so a stored result is visible */
            TestLoadCpx(0xE0, 0x20, 0x00);
            TestStartCpu(0x50);
            cpu_dev_ptr->regs.reg_A = 0x11;
            cpu_dev_ptr->regs.reg_Y = 0x22;
            cpu_dev_ptr->regs.reg_S = 0x44;
            TestCpuRunInstruction(NULL, 2);

            it("must not change X")
            {
                0x50 to_eq(cpu_dev_ptr->regs.reg_X);
            }

            it("must not change A")
            {
                0x11 to_eq(cpu_dev_ptr->regs.reg_A);
            }

            it("must not change Y")
            {
                0x22 to_eq(cpu_dev_ptr->regs.reg_Y);
            }

            it("must not change S")
            {
                0x44 to_eq(cpu_dev_ptr->regs.reg_S);
            }
        }

        describe("CPX #$40; BEQ +$10 with X = $40")
        {
            /* The usual end-of-loop check: compare the counter, then branch on Z */
            test_bus_cycle_t cycle[7];

            TestLoadCpx(0xE0, 0x40, 0xF0);      /* the third byte is BEQ */
            test_mem[rom_addr + 3] = 0x10;
            TestStartCpu(0x40);
            TestCpuRunInstruction(cycle, 2 + 3);

            it("must take the branch: fetch $8014 in cycle 6")
            {
                0x8014 to_eq(cycle[6].addr);
            }
        }
    }
}
