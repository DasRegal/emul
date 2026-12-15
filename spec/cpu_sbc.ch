source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr = 0x8000;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * SBC subtracts M and the borrow from A: A = A - M - (1 - C).
         * The CPU computes it as A + ~M + C, so C means "no borrow":
         *   C before: 1 - nothing to borrow, 0 - subtract one more
         *   C after:  1 - A >= M + borrow (unsigned), 0 - a borrow happened
         *   V = signed overflow: A and M have different signs and the sign of A changed
         *   Z = result == 0
         *   N = bit 7 of the result
         * D and I stay as they were. The NES 2A03 has no decimal mode, so D is ignored.
         *
         * Value placement used by the addressing mode specs (C = 1 before SBC):
         *   0x10 - the operand at the effective address, so A = 0x50 - 0x10 = 0x40
         *   0xEE - a decoy at an address the CPU must not take the operand from
         *          (0x50 - 0xEE = 0x62, so reading it gives a different result)
         */
        const uint8_t operand = 0x10;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_start = 0x50;
        const uint8_t a_sbc   = 0x40;

        /* Clears memory and places one SBC instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadSbc(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr and sets A, X, Y with C = 1 (no borrow). */
        void TestStartCpu(uint8_t a, uint8_t x, uint8_t y)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = a;
            cpu_dev_ptr->regs.reg_X = x;
            cpu_dev_ptr->regs.reg_Y = y;
            TestSetFlag(CPU_FLAG_C_MASK, true);
        }

        /* Runs SBC #operand from the given A. `trace` may be NULL. */
        void TestRunSbcImmediate(uint8_t a, uint8_t operand, test_bus_cycle_t *trace)
        {
            TestLoadSbc(0xE9, operand, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestCpuRunInstruction(trace, 2);
        }

        describe("SBC #imm ($E9)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunSbcImmediate(a_start, operand, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0xE9);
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

            it("must subtract the operand from A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
            }
        }

        describe("SBC zpg ($E5)")
        {
            test_bus_cycle_t cycle[5];

            TestLoadSbc(0xE5, 0x42, 0x00);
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

            it("must subtract the operand from A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
            }
        }

        describe("SBC zpg,X ($F5)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[6];

                TestLoadSbc(0xF5, 0x42, 0x00);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[6];

                TestLoadSbc(0xF5, 0xF0, 0x00);
                test_mem[0x0010] = operand;
                test_mem[0x0110] = decoy;

                TestStartCpu(a_start, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the operand from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }
        }

        describe("SBC abs ($ED)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadSbc(0xED, 0x34, 0x12);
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

            it("must subtract the operand from A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
            }
        }

        describe("SBC abs,X ($FD)")
        {
            context("same page: $1234 + X($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadSbc(0xFD, 0x34, 0x12);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadSbc(0xFD, 0xF0, 0x12);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }
        }

        describe("SBC abs,Y ($F9)")
        {
            context("same page: $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadSbc(0xF9, 0x34, 0x12);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }

            context("page crossed: $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadSbc(0xF9, 0xF0, 0x12);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }
        }

        describe("SBC (ind,X) ($E1)")
        {
            context("pointer $20 + X($04) = $24 -> $1234")
            {
                test_bus_cycle_t cycle[8];

                TestLoadSbc(0xE1, 0x20, 0x00);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }

            context("pointer wrap: $FE + X($01) = $FF, high byte from $00")
            {
                test_bus_cycle_t cycle[8];

                TestLoadSbc(0xE1, 0xFE, 0x00);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }
        }

        describe("SBC (ind),Y ($F1)")
        {
            context("same page: ($20) = $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[7];

                TestLoadSbc(0xF1, 0x20, 0x00);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }

            context("page crossed: ($20) = $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[8];

                TestLoadSbc(0xF1, 0x20, 0x00);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }

            context("pointer wrap: ($FF) takes the high byte from $00")
            {
                test_bus_cycle_t cycle[7];

                TestLoadSbc(0xF1, 0xFF, 0x00);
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

                it("must subtract the operand from A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sbc);
                }
            }
        }

        describe("SBC result and flags")
        {
            typedef struct
            {
                uint8_t a;
                uint8_t operand;
                bool    carry_in;
                uint8_t result;
                bool    negative;
                bool    overflow;
                bool    zero;
                bool    carry;
            } sbc_case_t;

            const sbc_case_t cases[] =
            {
                /*  A     M     C in   result N      V      Z      C                                */
                { 0x50, 0x10, true,  0x40,  false, false, false, true  },   /* plain subtraction          */
                { 0x50, 0x10, false, 0x3F,  false, false, false, true  },   /* one more for the borrow    */
                { 0x40, 0x40, true,  0x00,  false, false, true,  true  },   /* equal: zero, no borrow     */
                { 0x40, 0x40, false, 0xFF,  true,  false, false, false },   /* equal, but with a borrow   */
                { 0x40, 0x41, true,  0xFF,  true,  false, false, false },   /* A < M: borrow              */
                { 0x41, 0x40, false, 0x00,  false, false, true,  true  },   /* zero because of the borrow */
                { 0x00, 0x00, true,  0x00,  false, false, true,  true  },   /* 0 - 0                      */
                { 0x00, 0x00, false, 0xFF,  true,  false, false, false },   /* 0 - 0 - 1                  */
                { 0x00, 0xFF, true,  0x01,  false, false, false, false },   /* 0 - 255                    */
                { 0x00, 0xFF, false, 0x00,  false, false, true,  false },   /* Z = 1 together with C = 0  */
                { 0x80, 0x01, true,  0x7F,  false, true,  false, true  },   /* -128 - 1: overflow         */
                { 0x7F, 0xFF, true,  0x80,  true,  true,  false, false },   /* 127 - (-1): overflow       */
                { 0x50, 0xB0, true,  0xA0,  true,  true,  false, false },   /* 80 - (-80): overflow       */
                { 0xD0, 0x70, true,  0x60,  false, true,  false, true  },   /* -48 - 112: overflow        */
                { 0x80, 0x00, false, 0x7F,  false, true,  false, true  },   /* overflow by the borrow     */
                { 0x7F, 0xFF, false, 0x7F,  false, false, false, false },   /* the borrow prevents V      */
                { 0x50, 0xF0, true,  0x60,  false, false, false, false },   /* 80 - (-16): no V           */
                { 0xD0, 0x30, true,  0xA0,  true,  false, false, true  },   /* -48 - 48: no V             */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* Runs one case. N, V, Z are preset to the opposite of the expected ones. */
            void TestRunCase(sbc_case_t test_case)
            {
                TestLoadSbc(0xE9, test_case.operand, 0x00);
                TestStartCpu(test_case.a, 0x00, 0x00);
                TestSetFlag(CPU_FLAG_C_MASK, test_case.carry_in);
                TestSetFlag(CPU_FLAG_N_MASK, !test_case.negative);
                TestSetFlag(CPU_FLAG_V_MASK, !test_case.overflow);
                TestSetFlag(CPU_FLAG_Z_MASK, !test_case.zero);
                TestCpuRunInstruction(NULL, 2);
            }

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must store A - M - (1 - C) in A")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    cpu_dev_ptr->regs.reg_A to_eq(cases[i].result);
                }
            }

            it("must set C when there was no borrow")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(cases[i].carry);
                }
            }

            it("must set V on signed overflow")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    TestIsFlagSet(CPU_FLAG_V_MASK) to_eq(cases[i].overflow);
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

            it("must set N from bit 7 of the result")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(cases[i].negative);
                }
            }

            context("D and I")
            {
                const uint8_t kept_flags = CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* Runs $10 - $01 with D and I preset. */
                void TestRunWithDI(bool preset)
                {
                    TestLoadSbc(0xE9, 0x01, 0x00);
                    TestStartCpu(0x10, 0x00, 0x00);
                    TestSetFlag(kept_flags, preset);
                    TestCpuRunInstruction(NULL, 2);
                }

                it("must keep D and I set")
                {
                    TestRunWithDI(true);
                    kept_flags to_eq((cpu_dev_ptr->regs.reg_P & kept_flags));
                }

                it("must keep D and I cleared")
                {
                    TestRunWithDI(false);
                    0 to_eq((cpu_dev_ptr->regs.reg_P & kept_flags));
                }

                it("must ignore D: $10 - $01 = $0F, not $09 (no decimal mode on the 2A03)")
                {
                    TestRunWithDI(true);
                    cpu_dev_ptr->regs.reg_A to_eq(0x0F);
                }
            }
        }

        describe("what SBC must not touch")
        {
            TestLoadSbc(0xE5, 0x42, 0x00);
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

        describe("16-bit subtraction: $1200 - $0001 = $11FF")
        {
            /* The borrow of the low byte must reach the high byte through C */
            TestLoadSbc(0xE9, 0x01, 0xE9);      /* SBC #$01; SBC #$00 */
            test_mem[rom_addr + 3] = 0x00;

            TestStartCpu(0x00, 0x00, 0x00);     /* low byte of $1200 */
            TestCpuRunInstruction(NULL, 2);
            uint8_t low = cpu_dev_ptr->regs.reg_A;

            cpu_dev_ptr->regs.reg_A = 0x12;     /* high byte of $1200 */
            TestCpuRunInstruction(NULL, 2);

            it("must give $FF in the low byte")
            {
                low to_eq(0xFF);
            }

            it("must give $11 in the high byte")
            {
                cpu_dev_ptr->regs.reg_A to_eq(0x11);
            }

            it("must end with C = 1: no borrow out of 16 bits")
            {
                TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(true);
            }
        }
    }
}
