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
         *   0x3C - the operand at the effective address, so A = 0x0F & 0x3C = 0x0C
         *   0xEE - a decoy at an address the CPU must not take the operand from
         *          (0x0F & 0xEE = 0x0E, so reading it gives a different result)
         */
        const uint8_t operand = 0x3C;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_start = 0x0F;
        const uint8_t a_and   = 0x0C;

        /* Clears memory and places one AND instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadAnd(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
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

        /* Runs AND #operand from the given A. `trace` may be NULL. */
        void TestRunAndImmediate(uint8_t a, uint8_t operand, test_bus_cycle_t *trace)
        {
            TestLoadAnd(0x29, operand, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestCpuRunInstruction(trace, 2);
        }

        describe("AND #imm ($29)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunAndImmediate(a_start, operand, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0x29);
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

            it("must AND the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_and);
            }
        }

        describe("AND zpg ($25)")
        {
            test_bus_cycle_t cycle[5];

            TestLoadAnd(0x25, 0x42, 0x00);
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

            it("must AND the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_and);
            }
        }

        describe("AND zpg,X ($35)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAnd(0x35, 0x42, 0x00);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAnd(0x35, 0xF0, 0x00);
                test_mem[0x0010] = operand;
                test_mem[0x0110] = decoy;

                TestStartCpu(a_start, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the operand from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }
        }

        describe("AND abs ($2D)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadAnd(0x2D, 0x34, 0x12);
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

            it("must AND the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_and);
            }
        }

        describe("AND abs,X ($3D)")
        {
            context("same page: $1234 + X($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAnd(0x3D, 0x34, 0x12);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAnd(0x3D, 0xF0, 0x12);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }
        }

        describe("AND abs,Y ($39)")
        {
            context("same page: $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAnd(0x39, 0x34, 0x12);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }

            context("page crossed: $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAnd(0x39, 0xF0, 0x12);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }
        }

        describe("AND (ind,X) ($21)")
        {
            context("pointer $20 + X($04) = $24 -> $1234")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAnd(0x21, 0x20, 0x00);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }

            context("pointer wrap: $FE + X($01) = $FF, high byte from $00")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAnd(0x21, 0xFE, 0x00);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }
        }

        describe("AND (ind),Y ($31)")
        {
            context("same page: ($20) = $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAnd(0x31, 0x20, 0x00);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }

            context("page crossed: ($20) = $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAnd(0x31, 0x20, 0x00);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }

            context("pointer wrap: ($FF) takes the high byte from $00")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAnd(0x31, 0xFF, 0x00);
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

                it("must AND the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_and);
                }
            }
        }

        describe("AND result")
        {
            typedef struct
            {
                uint8_t a;
                uint8_t operand;
                uint8_t result;
            } and_case_t;

            const and_case_t cases[] =
            {
                /*  A     M     A & M                          */
                { 0xFF, 0xFF, 0xFF },   /* all ones             */
                { 0xFF, 0x00, 0x00 },   /* mask everything off  */
                { 0x00, 0xFF, 0x00 },   /* A is zero            */
                { 0xAA, 0x55, 0x00 },   /* no common bits       */
                { 0xF0, 0x3C, 0x30 },   /* partial overlap      */
                { 0x81, 0x80, 0x80 },   /* only bit 7 survives  */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must store A & M in A")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunAndImmediate(cases[i].a, cases[i].operand, NULL);
                    cpu_dev_ptr->regs.reg_A to_eq(cases[i].result);
                }
            }
        }

        describe("AND flags")
        {
            context("Z (zero result)")
            {
                it("must be set when no bits are common")
                {
                    TestRunAndImmediate(0xAA, 0x55, NULL);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(true);
                }

                it("must be cleared when the result is non-zero")
                {
                    TestRunAndImmediate(0x0F, 0x01, NULL);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(false);
                }

                it("must be cleared after a previous zero result")
                {
                    TestRunAndImmediate(0x00, 0x00, NULL);
                    TestRunAndImmediate(0x01, 0x01, NULL);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(false);
                }
            }

            context("N (bit 7 of the result)")
            {
                it("must be set when bit 7 of the result is 1")
                {
                    TestRunAndImmediate(0x80, 0xFF, NULL);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(true);
                }

                it("must be cleared when bit 7 is masked off")
                {
                    TestRunAndImmediate(0xFF, 0x7F, NULL);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(false);
                }

                it("must be cleared when only the operand has bit 7")
                {
                    TestRunAndImmediate(0x7F, 0x80, NULL);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(false);
                }
            }

            context("flags AND must not touch")
            {
                /* Runs AND #$00 (Z=1, N=0) with C and V preset to `preset`. */
                void TestRunAndWithCV(bool preset)
                {
                    TestLoadAnd(0x29, 0x00, 0x00);
                    TestStartCpu(0xFF, 0x00, 0x00);
                    TestSetFlag(CPU_FLAG_C_MASK, preset);
                    TestSetFlag(CPU_FLAG_V_MASK, preset);
                    TestCpuRunInstruction(NULL, 2);
                }

                it("must keep C set")
                {
                    TestRunAndWithCV(true);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(true);
                }

                it("must keep C cleared")
                {
                    TestRunAndWithCV(false);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(false);
                }

                it("must keep V set")
                {
                    TestRunAndWithCV(true);
                    TestIsFlagSet(CPU_FLAG_V_MASK) to_eq(true);
                }

                it("must keep V cleared")
                {
                    TestRunAndWithCV(false);
                    TestIsFlagSet(CPU_FLAG_V_MASK) to_eq(false);
                }

                it("must keep I")
                {
                    TestRunAndImmediate(0x00, 0x00, NULL);
                    TestIsFlagSet(CPU_FLAG_I_MASK) to_eq(true);
                }
            }
        }
    }
}
