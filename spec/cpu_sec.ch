source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        const uint16_t rom_addr    = 0x8000;
        const uint8_t  sec_opcode  = 0x38;
        cpu_dev_t     *cpu_dev_ptr = TestCpuDev();

        /*
         * SEC impl ($38): C = 1. Nothing else changes.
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

        /* Clears memory and places SEC at rom_addr. */
        void TestLoadSec(void)
        {
            TestMemoryClear();
            test_mem[rom_addr] = sec_opcode;
        }

        /* Boots into rom_addr with C = `flag`. */
        void TestStartCpu(bool flag)
        {
            TestCpuBootAt(rom_addr);
            TestSetFlag(CPU_FLAG_C_MASK, flag);
        }

        /* Runs SEC with C = `flag`. `trace` may be NULL. */
        void TestRunSec(bool flag, test_bus_cycle_t *trace, int cycles)
        {
            TestLoadSec();
            TestStartCpu(flag);
            TestCpuRunInstruction(trace, cycles);
        }

        describe("SEC impl ($38)")
        {
            context("bus")
            {
                /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
                test_bus_cycle_t cycle[7];

                /* SEC twice in a row: the second one must start right after the first */
                TestLoadSec();
                test_mem[rom_addr + 1] = sec_opcode;
                TestStartCpu(false);
                TestCpuRunInstruction(cycle, 2 + 2 + 1);

                it("must fetch the opcode in cycle 1")
                {
                    rom_addr   to_eq(cycle[1].addr);
                    sec_opcode to_eq(cycle[1].data);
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

                it("must never write to the bus during SEC")
                {
                    true to_eq(cycle[1].rw);
                    true to_eq(cycle[2].rw);
                    true to_eq(cycle[3].rw);
                }
            }

            context("PC")
            {
                TestRunSec(false, NULL, 2);

                it("must point PC at the next instruction")
                {
                    rom_addr + 1 to_eq(cpu_dev_ptr->regs.reg_PC);
                }
            }

            context("C flag")
            {
                it("must set C when it was cleared")
                {
                    TestRunSec(false, NULL, 2);
                    true to_eq(TestIsFlagSet(CPU_FLAG_C_MASK));
                }

                it("must leave C set when it was already 1")
                {
                    TestRunSec(true, NULL, 2);
                    true to_eq(TestIsFlagSet(CPU_FLAG_C_MASK));
                }
            }

            context("flags SEC must not touch")
            {
                it("must keep N, V, D, I, Z set")
                {
                    TestLoadSec();
                    TestStartCpu(false);
                    TestSetFlag(other_flags, true);
                    TestCpuRunInstruction(NULL, 2);

                    other_flags to_eq((cpu_dev_ptr->regs.reg_P & other_flags));
                }

                it("must keep N, V, D, I, Z cleared")
                {
                    TestLoadSec();
                    TestStartCpu(false);
                    TestSetFlag(other_flags, false);
                    TestCpuRunInstruction(NULL, 2);

                    0 to_eq((cpu_dev_ptr->regs.reg_P & other_flags));
                }
            }

            context("registers SEC must not touch")
            {
                TestLoadSec();
                TestStartCpu(false);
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

            context("SEC; ADC #$01 with A = $10 and C = 0")
            {
                /* The set carry must be added by the next ADC */
                TestMemoryClear();
                test_mem[rom_addr]     = sec_opcode;
                test_mem[rom_addr + 1] = 0x69;      /* ADC #imm */
                test_mem[rom_addr + 2] = 0x01;
                TestStartCpu(false);
                cpu_dev_ptr->regs.reg_A = 0x10;
                TestCpuRunInstruction(NULL, 2 + 2);

                it("must add with the carry: A = $12, not $11")
                {
                    0x12 to_eq(cpu_dev_ptr->regs.reg_A);
                }
            }
        }
    }
}
