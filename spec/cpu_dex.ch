source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr    = 0x8000;
        const uint8_t  dex_opcode  = 0xCA;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * DEX impl ($CA): X = X - 1 (0x00 wraps to 0xFF).
         *   Z = result == 0
         *   N = bit 7 of the result
         * C, V, D, I and registers A, Y, S stay as they were (no borrow in C).
         *
         * 1 byte, 2 cycles:
         *   cycle 1 - opcode fetch
         *   cycle 2 - dummy read of the next byte (PC + 1), PC is not incremented past it
         *   cycle 3 - opcode fetch of the next instruction at PC + 1
         */

        /* Clears memory, places DEX at rom_addr and boots into it with the given X. */
        void TestStartDex(uint8_t x)
        {
            TestMemoryClear();
            test_mem[rom_addr] = dex_opcode;
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_X = x;
        }

        /* Runs DEX from the given X. N and Z are preset to the opposite of the expected ones. */
        void TestRunDex(uint8_t x, bool negative, bool zero)
        {
            TestStartDex(x);
            TestSetFlag(CPU_FLAG_N_MASK, !negative);
            TestSetFlag(CPU_FLAG_Z_MASK, !zero);
            TestCpuRunInstruction(NULL, 2);
        }

        describe("DEX impl ($CA)")
        {
            context("twice in a row with X = $41")
            {
                /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
                test_bus_cycle_t cycle[7];

                /* The second DEX must start right after the first one */
                TestStartDex(0x41);
                test_mem[rom_addr + 1] = dex_opcode;
                TestCpuRunInstruction(cycle, 2 + 2 + 1);

                it("must fetch the opcode in cycle 1")
                {
                    cycle[1].addr to_eq(rom_addr);
                    cycle[1].data to_eq(dex_opcode);
                }

                it("must dummy-read the next byte in cycle 2")
                {
                    cycle[2].addr to_eq(rom_addr + 1);
                }

                it("must fetch the next opcode in cycle 3 (1 byte, 2 cycles)")
                {
                    cycle[3].addr to_eq(rom_addr + 1);
                }

                it("must run the second instruction from $8001: fetch $8002 in cycle 5")
                {
                    cycle[5].addr to_eq(rom_addr + 2);
                }

                it("must never write to the bus")
                {
                    cycle[2].rw to_eq(true);
                    cycle[3].rw to_eq(true);
                    cycle[4].rw to_eq(true);
                    cycle[5].rw to_eq(true);
                }

                it("must decrement X twice")
                {
                    cpu_dev_ptr->regs.reg_X to_eq(0x3F);
                }
            }

            context("PC")
            {
                TestStartDex(0x41);
                TestCpuRunInstruction(NULL, 2);

                it("must point PC at the next instruction")
                {
                    cpu_dev_ptr->regs.reg_PC to_eq(rom_addr + 1);
                }
            }
        }

        describe("DEX result and flags")
        {
            typedef struct
            {
                uint8_t x;
                uint8_t result;
                bool    negative;
                bool    zero;
            } dex_case_t;

            const dex_case_t cases[] =
            {
                /*  X     X-1   N      Z                                     */
                { 0x02, 0x01, false, false },   /* plain decrement           */
                { 0x01, 0x00, false, true  },   /* down to zero              */
                { 0x00, 0xFF, true,  false },   /* wraps to 0xFF             */
                { 0xFF, 0xFE, true,  false },   /* negative stays negative   */
                { 0x81, 0x80, true,  false },   /* only bit 7 is left        */
                { 0x80, 0x7F, false, false },   /* N from the result, not X  */
                { 0x10, 0x0F, false, false },   /* borrow from the high half */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must store X - 1 in X")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunDex(cases[i].x, cases[i].negative, cases[i].zero);
                    cpu_dev_ptr->regs.reg_X to_eq(cases[i].result);
                }
            }

            it("must set N from bit 7 of the result")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunDex(cases[i].x, cases[i].negative, cases[i].zero);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(cases[i].negative);
                }
            }

            it("must set Z only when the result is zero")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunDex(cases[i].x, cases[i].negative, cases[i].zero);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(cases[i].zero);
                }
            }

            context("flags DEX must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_C_MASK | CPU_FLAG_V_MASK |
                                           CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* Runs DEX with C, V, D, I preset and returns them afterwards. */
                uint8_t TestRunKeptFlags(uint8_t x, bool preset)
                {
                    TestStartDex(x);
                    TestSetFlag(kept_flags, preset);
                    TestCpuRunInstruction(NULL, 2);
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

        describe("registers DEX must not touch")
        {
            TestStartDex(0x41);
            cpu_dev_ptr->regs.reg_A = 0x11;
            cpu_dev_ptr->regs.reg_Y = 0x22;
            cpu_dev_ptr->regs.reg_S = 0x44;
            TestCpuRunInstruction(NULL, 2);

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

        describe("loop: DEX; BNE back to DEX with X = 3")
        {
            /* The usual counted loop: the branch is taken twice, then falls through */
            const int        cycles = (2 + 3) + (2 + 3) + (2 + 2);
            test_bus_cycle_t cycle[(2 + 3) + (2 + 3) + (2 + 2) + 2];

            TestStartDex(0x03);
            test_mem[rom_addr + 1] = 0xD0;      /* BNE -3 -> $8000 */
            test_mem[rom_addr + 2] = 0xFD;
            TestCpuRunInstruction(cycle, cycles);

            it("must return to DEX at $8000 after the first pass (5 cycles)")
            {
                cycle[6].addr to_eq(rom_addr);
            }

            it("must leave the loop after 3 passes: fetch $8003 in cycle 15")
            {
                cycle[cycles + 1].addr to_eq(rom_addr + 3);
            }

            it("must end with X = 0")
            {
                cpu_dev_ptr->regs.reg_X to_eq(0x00);
            }
        }
    }
}
