source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr    = 0x8000;
        const uint8_t  clc_opcode  = 0x18;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * CLC impl ($18): C = 0. Nothing else changes.
         *
         * 1 byte, 2 cycles:
         *   cycle 1 - opcode fetch
         *   cycle 2 - dummy read of the next byte (PC + 1), PC is not incremented past it
         *   cycle 3 - opcode fetch of the next instruction at PC + 1
         *
         * Flags N, V, D, I, Z and registers A, X, Y, S stay as they were.
         */
        const uint8_t other_flags = CPU_FLAG_N_MASK | CPU_FLAG_V_MASK | CPU_FLAG_D_MASK |
                                    CPU_FLAG_I_MASK | CPU_FLAG_Z_MASK;

        /* Clears memory and places CLC at rom_addr. */
        void TestLoadClc(void)
        {
            TestMemoryClear();
            test_mem[rom_addr] = clc_opcode;
        }

        /* Boots into rom_addr with C = `carry`. */
        void TestStartCpu(bool carry)
        {
            TestCpuBootAt(rom_addr);
            TestSetFlag(CPU_FLAG_C_MASK, carry);
        }

        /* Runs CLC with C = `carry`. `trace` may be NULL. */
        void TestRunClc(bool carry, test_bus_cycle_t *trace, int cycles)
        {
            TestLoadClc();
            TestStartCpu(carry);
            TestCpuRunInstruction(trace, cycles);
        }

        describe("CLC impl ($18)")
        {
            context("bus")
            {
                /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
                test_bus_cycle_t cycle[7];

                /* CLC twice in a row: the second one must start right after the first */
                TestLoadClc();
                test_mem[rom_addr + 1] = clc_opcode;
                TestStartCpu(true);
                TestCpuRunInstruction(cycle, 2 + 2 + 1);

                it("must fetch the opcode in cycle 1")
                {
                    rom_addr   to_eq(cycle[1].addr);
                    clc_opcode to_eq(cycle[1].data);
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

                it("must never write to the bus during CLC")
                {
                    true to_eq(cycle[1].rw);
                    true to_eq(cycle[2].rw);
                    true to_eq(cycle[3].rw);
                }
            }

            context("PC")
            {
                TestRunClc(true, NULL, 2);

                it("must point PC at the next instruction")
                {
                    rom_addr + 1 to_eq(cpu_dev_ptr->regs.reg_PC);
                }
            }

            context("C flag")
            {
                it("must clear C when it was set")
                {
                    TestRunClc(true, NULL, 2);
                    false to_eq(TestIsFlagSet(CPU_FLAG_C_MASK));
                }

                it("must leave C cleared when it was already 0")
                {
                    TestRunClc(false, NULL, 2);
                    false to_eq(TestIsFlagSet(CPU_FLAG_C_MASK));
                }
            }

            context("flags CLC must not touch")
            {
                it("must keep N, V, D, I, Z set")
                {
                    TestLoadClc();
                    TestStartCpu(true);
                    TestSetFlag(other_flags, true);
                    TestCpuRunInstruction(NULL, 2);

                    other_flags to_eq((cpu_dev_ptr->regs.reg_P & other_flags));
                }

                it("must keep N, V, D, I, Z cleared")
                {
                    TestLoadClc();
                    TestStartCpu(true);
                    TestSetFlag(other_flags, false);
                    TestCpuRunInstruction(NULL, 2);

                    0 to_eq((cpu_dev_ptr->regs.reg_P & other_flags));
                }
            }

            context("registers CLC must not touch")
            {
                TestLoadClc();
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

            context("CLC; ADC #$01 with A = $10 and C = 1")
            {
                /* The usual idiom before an addition: C must not be added */
                TestMemoryClear();
                test_mem[rom_addr]     = clc_opcode;
                test_mem[rom_addr + 1] = 0x69;      /* ADC #imm */
                test_mem[rom_addr + 2] = 0x01;
                TestStartCpu(true);
                cpu_dev_ptr->regs.reg_A = 0x10;
                TestCpuRunInstruction(NULL, 2 + 2);

                it("must add without the carry: A = $11, not $12")
                {
                    0x11 to_eq(cpu_dev_ptr->regs.reg_A);
                }
            }
        }
    }
}
