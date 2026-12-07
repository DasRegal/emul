source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        cpu_dev_t *cpu_dev_ptr = TestCpuDev();

        /*
         * BVC rel ($50): branch if V = 0.
         *
         * The offset is a signed byte relative to the address of the next
         * instruction (BVC address + 2). Timing:
         *   not taken                 - 2 cycles
         *   taken, same page          - 3 cycles
         *   taken, page crossed       - 4 cycles
         *
         * In the extra cycles the CPU does dummy reads:
         *   cycle 3 - reads the next instruction (BVC + 2) while adding the offset to PCL
         *   cycle 4 - (page cross only) reads old PCH + new PCL, then fixes PCH
         */
        const uint8_t bvc_opcode = 0x50;

        /* Clears memory and places BVC with `offset` at `at`. */
        void TestLoadBvc(uint16_t at, uint8_t offset)
        {
            TestMemoryClear();
            test_mem[at]                  = bvc_opcode;
            test_mem[(uint16_t)(at + 1)]  = offset;
        }

        /* Boots into `at` and sets V. */
        void TestStartBvc(uint16_t at, bool overflow)
        {
            TestCpuBootAt(at);
            TestSetFlag(CPU_FLAG_V_MASK, overflow);
        }

        /* Runs BVC at `at` with `offset` and V = `overflow`. `trace` may be NULL. */
        void TestRunBvc(uint16_t at, uint8_t offset, bool overflow, test_bus_cycle_t *trace, int cycles)
        {
            TestLoadBvc(at, offset);
            TestStartBvc(at, overflow);
            TestCpuRunInstruction(trace, cycles);
        }

        describe("BVC rel ($50)")
        {
            context("not taken: V = 1 (2 cycles)")
            {
                /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
                test_bus_cycle_t cycle[5];

                /* One cycle more than the instruction: the CPU must already run the next one */
                TestRunBvc(0x8000, 0x10, true, cycle, 3);

                it("must fetch the opcode in cycle 1")
                {
                    cycle[1].addr to_eq(0x8000);
                    cycle[1].data to_eq(bvc_opcode);
                }

                it("must read the offset in cycle 2")
                {
                    cycle[2].addr to_eq(0x8001);
                    cycle[2].rw   to_eq(true);
                    cycle[2].data to_eq(0x10);
                }

                it("must fetch the next opcode at $8002 in cycle 3")
                {
                    cycle[3].addr to_eq(0x8002);
                    cycle[3].rw   to_eq(true);
                }

                it("must start the next instruction in cycle 4, not the branch")
                {
                    /* Memory is cleared, so $8002 holds BRK: its cycle 2 reads $8003 */
                    0x8003 to_eq(cycle[4].addr);
                }
            }

            context("taken, same page forward: $8002 + $10 = $8012 (3 cycles)")
            {
                test_bus_cycle_t cycle[5];

                TestRunBvc(0x8000, 0x10, false, cycle, 3);

                it("must read the offset in cycle 2")
                {
                    cycle[2].addr to_eq(0x8001);
                    cycle[2].rw   to_eq(true);
                }

                it("must dummy-read the next instruction $8002 in cycle 3")
                {
                    0x8002 to_eq(cycle[3].addr);
                    cycle[3].rw   to_eq(true);
                }

                it("must fetch the opcode at the target $8012 in cycle 4")
                {
                    0x8012 to_eq(cycle[4].addr);
                    cycle[4].rw   to_eq(true);
                }

                it("must leave PC at the target")
                {
                    0x8012 to_eq(cpu_dev_ptr->regs.reg_PC);
                }
            }

            context("taken, same page backward: $8042 + $F0(-16) = $8032 (3 cycles)")
            {
                test_bus_cycle_t cycle[5];

                TestRunBvc(0x8040, 0xF0, false, cycle, 3);

                it("must dummy-read the next instruction $8042 in cycle 3")
                {
                    cycle[3].addr to_eq(0x8042);
                    cycle[3].rw   to_eq(true);
                }

                it("must fetch the opcode at the target $8032 in cycle 4")
                {
                    0x8032 to_eq(cycle[4].addr);
                    cycle[4].rw   to_eq(true);
                }
            }

            context("taken, offset 0: $8002 + $00 = $8002 (still 3 cycles)")
            {
                test_bus_cycle_t cycle[5];

                TestRunBvc(0x8000, 0x00, false, cycle, 3);

                it("must dummy-read $8002 in cycle 3")
                {
                    cycle[3].addr to_eq(0x8002);
                    cycle[3].rw   to_eq(true);
                }

                it("must fetch the opcode at $8002 in cycle 4")
                {
                    cycle[4].addr to_eq(0x8002);
                    cycle[4].rw   to_eq(true);
                }
            }

            context("taken, page crossed forward: $80F2 + $20 = $8112 (4 cycles)")
            {
                test_bus_cycle_t cycle[6];

                TestRunBvc(0x80F0, 0x20, false, cycle, 4);

                it("must read the offset in cycle 2")
                {
                    cycle[2].addr to_eq(0x80F1);
                    cycle[2].rw   to_eq(true);
                }

                it("must dummy-read the next instruction $80F2 in cycle 3")
                {
                    cycle[3].addr to_eq(0x80F2);
                    cycle[3].rw   to_eq(true);
                }

                it("must dummy-read $8012 (PCH not fixed yet) in cycle 4")
                {
                    0x8012 to_eq(cycle[4].addr);
                    cycle[4].rw   to_eq(true);
                }

                it("must fetch the opcode at the target $8112 in cycle 5")
                {
                    cycle[5].addr to_eq(0x8112);
                    cycle[5].rw   to_eq(true);
                }

                it("must leave PC at the target")
                {
                    cpu_dev_ptr->regs.reg_PC to_eq(0x8112);
                }
            }

            context("taken, page crossed backward: $8002 + $F0(-16) = $7FF2 (4 cycles)")
            {
                test_bus_cycle_t cycle[6];

                TestRunBvc(0x8000, 0xF0, false, cycle, 4);

                it("must dummy-read the next instruction $8002 in cycle 3")
                {
                    cycle[3].addr to_eq(0x8002);
                    cycle[3].rw   to_eq(true);
                }

                it("must dummy-read $80F2 (PCH not fixed yet) in cycle 4")
                {
                    cycle[4].addr to_eq(0x80F2);
                    cycle[4].rw   to_eq(true);
                }

                it("must fetch the opcode at the target $7FF2 in cycle 5")
                {
                    cycle[5].addr to_eq(0x7FF2);
                    cycle[5].rw   to_eq(true);
                }
            }
        }

        describe("BVC offset range")
        {
            typedef struct
            {
                uint16_t at;
                uint8_t  offset;
                uint16_t target;
                int      cycles;
            } bvc_case_t;

            const bvc_case_t cases[] =
            {
                /*  BVC at  offset  target   cycles                                      */
                { 0x8000, 0x7F, 0x8081, 3 },    /* max forward (+127), same page        */
                { 0x8000, 0x80, 0x7F82, 4 },    /* max backward (-128), page crossed    */
                { 0x8080, 0x7F, 0x8101, 4 },    /* max forward (+127), page crossed     */
                { 0x80FE, 0x00, 0x8100, 3 },    /* BVC ends on the page edge: the next  */
                                                /* instruction is already on a new page,*/
                                                /* the branch itself does not cross     */
                { 0x80FE, 0xFE, 0x80FE, 4 },    /* -2: back onto itself, page crossed   */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must fetch the next opcode at BVC + 2 + offset")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    test_bus_cycle_t cycle[6];

                    TestRunBvc(cases[i].at, cases[i].offset, false, cycle, cases[i].cycles);
                    cycle[cases[i].cycles + 1].addr to_eq(cases[i].target);
                }
            }

            it("must leave PC at BVC + 2 + offset")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunBvc(cases[i].at, cases[i].offset, false, NULL, cases[i].cycles);
                    cpu_dev_ptr->regs.reg_PC to_eq(cases[i].target);
                }
            }
        }

        describe("BVC and the status register")
        {
            const uint8_t all_flags = CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK | CPU_FLAG_D_MASK |
                                      CPU_FLAG_I_MASK | CPU_FLAG_C_MASK;

            it("must not change any flag when taken")
            {
                uint8_t p_before;

                TestLoadBvc(0x8000, 0x10);
                TestStartBvc(0x8000, false);
                TestSetFlag(all_flags, true);
                p_before = cpu_dev_ptr->regs.reg_P;

                TestCpuRunInstruction(NULL, 3);
                cpu_dev_ptr->regs.reg_P to_eq(p_before);
            }

            it("must not change any flag when not taken")
            {
                uint8_t p_before;

                TestLoadBvc(0x8000, 0x10);
                TestStartBvc(0x8000, true);
                TestSetFlag(all_flags, true);
                p_before = cpu_dev_ptr->regs.reg_P;

                TestCpuRunInstruction(NULL, 2);
                cpu_dev_ptr->regs.reg_P to_eq(p_before);
            }

            it("must look only at V: C, Z, N set do not block the branch")
            {
                TestLoadBvc(0x8000, 0x10);
                TestStartBvc(0x8000, false);
                TestSetFlag(CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK, true);

                TestCpuRunInstruction(NULL, 3);
                0x8012 to_eq(cpu_dev_ptr->regs.reg_PC);
            }

            it("must look only at V: C, Z, N set do not cause the branch")
            {
                test_bus_cycle_t cycle[5];

                TestLoadBvc(0x8000, 0x10);
                TestStartBvc(0x8000, true);
                TestSetFlag(CPU_FLAG_C_MASK | CPU_FLAG_Z_MASK | CPU_FLAG_N_MASK, true);

                /* One cycle more: $8002 holds BRK, its cycle 2 reads $8003 */
                TestCpuRunInstruction(cycle, 3);
                0x8003 to_eq(cycle[4].addr);
            }
        }

        describe("BVC bus access")
        {
            it("must never write to the bus")
            {
                test_bus_cycle_t cycle[6];

                TestRunBvc(0x80F0, 0x20, false, cycle, 4);

                for (int i = 1; i <= 5; i++)
                {
                    cycle[i].rw to_eq(true);
                }
            }
        }
    }
}
