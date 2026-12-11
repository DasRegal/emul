source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr    = 0x8000;
        const uint8_t  cld_opcode  = 0xD8;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * CLD impl ($D8): D = 0. Nothing else changes.
         *
         * The NES 2A03 has no decimal mode, but the D flag itself still exists:
         * it is stored in P, pushed by PHP/BRK and must be cleared by CLD.
         *
         * 1 byte, 2 cycles:
         *   cycle 1 - opcode fetch
         *   cycle 2 - dummy read of the next byte (PC + 1), PC is not incremented past it
         *   cycle 3 - opcode fetch of the next instruction at PC + 1
         *
         * Flags N, V, I, Z, C and registers A, X, Y, S stay as they were.
         */
        const uint8_t other_flags = CPU_FLAG_N_MASK | CPU_FLAG_V_MASK | CPU_FLAG_I_MASK |
                                    CPU_FLAG_Z_MASK | CPU_FLAG_C_MASK;

        /* Clears memory and places CLD at rom_addr. */
        void TestLoadCld(void)
        {
            TestMemoryClear();
            test_mem[rom_addr] = cld_opcode;
        }

        /* Boots into rom_addr with D = `decimal`. */
        void TestStartCpu(bool decimal)
        {
            TestCpuBootAt(rom_addr);
            TestSetFlag(CPU_FLAG_D_MASK, decimal);
        }

        /* Runs CLD with D = `decimal`. `trace` may be NULL. */
        void TestRunCld(bool decimal, test_bus_cycle_t *trace, int cycles)
        {
            TestLoadCld();
            TestStartCpu(decimal);
            TestCpuRunInstruction(trace, cycles);
        }

        describe("CLD impl ($D8)")
        {
            context("bus")
            {
                /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
                test_bus_cycle_t cycle[7];

                /* CLD twice in a row: the second one must start right after the first */
                TestLoadCld();
                test_mem[rom_addr + 1] = cld_opcode;
                TestStartCpu(true);
                TestCpuRunInstruction(cycle, 2 + 2 + 1);

                it("must fetch the opcode in cycle 1")
                {
                    rom_addr   to_eq(cycle[1].addr);
                    cld_opcode to_eq(cycle[1].data);
                }

                it("must dummy-read the next byte in cycle 2")
                {
                    rom_addr + 1 to_eq(cycle[2].addr);
                    true         to_eq(cycle[2].rw);
                }

                it("must fetch the next opcode in cycle 3 (1 byte, 2 cycles)")
                {
                    rom_addr + 1 to_eq(cycle[3].addr);
                    true         to_eq(cycle[3].rw);
                }

                it("must run the second instruction from $8001: fetch $8002 in cycle 5")
                {
                    /*
                     * Correct:            cycle 4 - dummy read $8002, cycle 5 - fetch $8002
                     * 3 cycles + PC skip: cycle 4 - fetch $8002,      cycle 5 - read $8003
                     * Cycle 4 is $8002 in both cases, so only cycle 5 tells them apart.
                     */
                    rom_addr + 2 to_eq(cycle[5].addr);
                }

                it("must never write to the bus during CLD")
                {
                    true to_eq(cycle[1].rw);
                    true to_eq(cycle[2].rw);
                    true to_eq(cycle[3].rw);
                }
            }

            context("PC")
            {
                TestRunCld(true, NULL, 2);

                it("must point PC at the next instruction")
                {
                    rom_addr + 1 to_eq(cpu_dev_ptr->regs.reg_PC);
                }
            }

            context("D flag")
            {
                it("must clear D when it was set")
                {
                    TestRunCld(true, NULL, 2);
                    false to_eq(TestIsFlagSet(CPU_FLAG_D_MASK));
                }

                it("must leave D cleared when it was already 0")
                {
                    TestRunCld(false, NULL, 2);
                    false to_eq(TestIsFlagSet(CPU_FLAG_D_MASK));
                }
            }

            context("flags CLD must not touch")
            {
                it("must keep N, V, I, Z, C set")
                {
                    TestLoadCld();
                    TestStartCpu(true);
                    TestSetFlag(other_flags, true);
                    TestCpuRunInstruction(NULL, 2);

                    other_flags to_eq((cpu_dev_ptr->regs.reg_P & other_flags));
                }

                it("must keep N, V, I, Z, C cleared")
                {
                    TestLoadCld();
                    TestStartCpu(true);
                    TestSetFlag(other_flags, false);
                    TestCpuRunInstruction(NULL, 2);

                    0 to_eq((cpu_dev_ptr->regs.reg_P & other_flags));
                }
            }

            context("registers CLD must not touch")
            {
                TestLoadCld();
                TestStartCpu(true);
                cpu_dev_ptr->regs.reg_A = 0x11;
                cpu_dev_ptr->regs.reg_X = 0x22;
                cpu_dev_ptr->regs.reg_Y = 0x33;
                cpu_dev_ptr->regs.reg_S = 0x44;
                TestCpuRunInstruction(NULL, 2);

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
}
