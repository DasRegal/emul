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
         *   0x3C - the operand at the effective address, so A = 0x0F ^ 0x3C = 0x33
         *   0xEE - a decoy at an address the CPU must not take the operand from
         *          (0x0F ^ 0xEE = 0xE1, so reading it gives a different result)
         */
        const uint8_t operand = 0x3C;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_start = 0x0F;
        const uint8_t a_eor   = 0x33;

        /* Clears memory and places one EOR instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadEor(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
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

        /* Runs EOR #operand from the given A. `trace` may be NULL. */
        void TestRunEorImmediate(uint8_t a, uint8_t operand, test_bus_cycle_t *trace)
        {
            TestLoadEor(0x49, operand, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestCpuRunInstruction(trace, 2);
        }

        describe("EOR #imm ($49)")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunEorImmediate(a_start, operand, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0x49);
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

            it("must EOR the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_eor);
            }
        }

        describe("EOR zpg ($45)")
        {
            test_bus_cycle_t cycle[5];

            TestLoadEor(0x45, 0x42, 0x00);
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

            it("must EOR the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_eor);
            }
        }

        describe("EOR zpg,X ($55)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[6];

                TestLoadEor(0x55, 0x42, 0x00);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[6];

                TestLoadEor(0x55, 0xF0, 0x00);
                test_mem[0x0010] = operand;
                test_mem[0x0110] = decoy;

                TestStartCpu(a_start, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the operand from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }
        }

        describe("EOR abs ($4D)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadEor(0x4D, 0x34, 0x12);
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

            it("must EOR the operand into A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_eor);
            }
        }

        describe("EOR abs,X ($5D)")
        {
            context("same page: $1234 + X($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadEor(0x5D, 0x34, 0x12);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadEor(0x5D, 0xF0, 0x12);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }
        }

        describe("EOR abs,Y ($59)")
        {
            context("same page: $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadEor(0x59, 0x34, 0x12);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }

            context("page crossed: $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadEor(0x59, 0xF0, 0x12);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }
        }

        describe("EOR (ind,X) ($41)")
        {
            context("pointer $20 + X($04) = $24 -> $1234")
            {
                test_bus_cycle_t cycle[8];

                TestLoadEor(0x41, 0x20, 0x00);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }

            context("pointer wrap: $FE + X($01) = $FF, high byte from $00")
            {
                test_bus_cycle_t cycle[8];

                TestLoadEor(0x41, 0xFE, 0x00);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }
        }

        describe("EOR (ind),Y ($51)")
        {
            context("same page: ($20) = $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[7];

                TestLoadEor(0x51, 0x20, 0x00);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }

            context("page crossed: ($20) = $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[8];

                TestLoadEor(0x51, 0x20, 0x00);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }

            context("pointer wrap: ($FF) takes the high byte from $00")
            {
                test_bus_cycle_t cycle[7];

                TestLoadEor(0x51, 0xFF, 0x00);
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

                it("must EOR the operand into A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_eor);
                }
            }
        }

        describe("EOR result and flags")
        {
            typedef struct
            {
                uint8_t a;
                uint8_t operand;
                uint8_t result;
                bool    negative;
                bool    zero;
            } eor_case_t;

            const eor_case_t cases[] =
            {
                /*  A     M     A ^ M   N      Z                                */
                { 0x00, 0x00, 0x00,   false, true  },   /* nothing set                */
                { 0xFF, 0xFF, 0x00,   false, true  },   /* equal values give zero     */
                { 0x00, 0xFF, 0xFF,   true,  false },   /* 0 ^ 1 = 1                  */
                { 0xAA, 0x55, 0xFF,   true,  false },   /* no common bits             */
                { 0x0F, 0x3C, 0x33,   false, false },   /* common bits are cleared    */
                { 0xA5, 0x00, 0xA5,   true,  false },   /* A ^ 0 = A                  */
                { 0x80, 0x01, 0x81,   true,  false },   /* bit 7 from A               */
                { 0x01, 0x80, 0x81,   true,  false },   /* bit 7 from M               */
                { 0xC0, 0x81, 0x41,   false, false },   /* bit 7 in both: N = 0       */
            };
            const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

            /* Runs one case. N and Z are preset to the opposite of the expected ones. */
            void TestRunCase(eor_case_t test_case)
            {
                TestLoadEor(0x49, test_case.operand, 0x00);
                TestStartCpu(test_case.a, 0x00, 0x00);
                TestSetFlag(CPU_FLAG_N_MASK, !test_case.negative);
                TestSetFlag(CPU_FLAG_Z_MASK, !test_case.zero);
                TestCpuRunInstruction(NULL, 2);
            }

            /* hopa labels only the first check of each iteration, so one check per loop */
            it("must store A ^ M in A")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    cpu_dev_ptr->regs.reg_A to_eq(cases[i].result);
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

            it("must set Z only when the result is zero")
            {
                for (size_t i = 0; i < cases_count; i++)
                {
                    TestRunCase(cases[i]);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(cases[i].zero);
                }
            }

            context("flags EOR must not touch")
            {
                const uint8_t kept_flags = CPU_FLAG_C_MASK | CPU_FLAG_V_MASK |
                                           CPU_FLAG_D_MASK | CPU_FLAG_I_MASK;

                /* Runs EOR with C, V, D, I preset and returns them afterwards. */
                uint8_t TestRunKeptFlags(uint8_t a, uint8_t operand, bool preset)
                {
                    TestLoadEor(0x49, operand, 0x00);
                    TestStartCpu(a, 0x00, 0x00);
                    TestSetFlag(kept_flags, preset);
                    TestCpuRunInstruction(NULL, 2);
                    return cpu_dev_ptr->regs.reg_P & kept_flags;
                }

                it("must keep C, V, D, I set")
                {
                    TestRunKeptFlags(0x0F, 0x3C, true) to_eq(kept_flags);
                }

                it("must keep C, V, D, I cleared")
                {
                    /* Bit 7 differs from both A and M here, so V computed as in ADC would be set */
                    TestRunKeptFlags(0xC0, 0x81, false) to_eq(0);
                }
            }
        }

        describe("what EOR must not touch")
        {
            TestLoadEor(0x45, 0x42, 0x00);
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

        describe("EOR twice with the same operand")
        {
            TestLoadEor(0x49, 0x5A, 0x49);      /* EOR #$5A; EOR #$5A */
            test_mem[rom_addr + 3] = 0x5A;
            TestStartCpu(0xC3, 0x00, 0x00);
            TestCpuRunInstruction(NULL, 2);

            /* A after the first EOR, saved before the second one runs */
            uint8_t a_first = cpu_dev_ptr->regs.reg_A;

            TestCpuRunInstruction(NULL, 2);

            it("must change A the first time: $C3 ^ $5A = $99")
            {
                a_first to_eq(0x99);
            }

            it("must restore A the second time")
            {
                cpu_dev_ptr->regs.reg_A to_eq(0xC3);
            }
        }
    }
}
