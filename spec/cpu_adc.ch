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
         *   0x07 - the operand at the effective address, so A = 0x01 + 0x07 = 0x08
         *   0xEE - a decoy at an address the CPU must not take the operand from
         */
        const uint8_t operand = 0x07;
        const uint8_t decoy   = 0xEE;
        const uint8_t a_start = 0x01;
        const uint8_t a_sum   = 0x08;

        /* Clears memory and places one ADC instruction (opcode + 2 operand bytes) at rom_addr. */
        void TestLoadAdc(uint8_t opcode, uint8_t operand_lo, uint8_t operand_hi)
        {
            TestMemoryClear();
            test_mem[rom_addr]     = opcode;
            test_mem[rom_addr + 1] = operand_lo;
            test_mem[rom_addr + 2] = operand_hi;
        }

        /* Resets the CPU into rom_addr and sets A, X, Y with C cleared. */
        void TestStartCpu(uint8_t a, uint8_t x, uint8_t y)
        {
            TestCpuBootAt(rom_addr);
            cpu_dev_ptr->regs.reg_A = a;
            cpu_dev_ptr->regs.reg_X = x;
            cpu_dev_ptr->regs.reg_Y = y;
            TestSetFlag(CPU_FLAG_C_MASK, false);
        }

        /* Runs ADC #operand from the given A and carry. `trace` may be NULL. */
        void TestRunAdcImmediate(uint8_t a, bool carry_in, uint8_t operand, test_bus_cycle_t *trace)
        {
            TestLoadAdc(0x69, operand, 0x00);
            TestStartCpu(a, 0x00, 0x00);
            TestSetFlag(CPU_FLAG_C_MASK, carry_in);
            TestCpuRunInstruction(trace, 2);
        }

        describe("ADC #imm")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            test_bus_cycle_t cycle[4];

            TestRunAdcImmediate(0x00, false, 0xA5, cycle);

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(rom_addr);
                cycle[1].data to_eq(0x69);
            }

            it("must read the operand in cycle 2")
            {
                cycle[2].addr to_eq(rom_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            it("must fetch the next opcode in cycle 3 (ADC #imm takes 2 cycles)")
            {
                cycle[3].addr to_eq(rom_addr + 2);
                cycle[3].rw   to_eq(true);
            }

            it("must add the operand to A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(0xA5);
            }
        }

        describe("ADC zpg ($65)")
        {
            test_bus_cycle_t cycle[5];

            TestLoadAdc(0x65, 0x42, 0x00);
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

            it("must add the operand to A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_sum);
            }
        }

        describe("ADC zpg,X ($75)")
        {
            context("without wrap: $42 + X($05) = $47")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAdc(0x75, 0x42, 0x00);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }

            context("with wrap: $F0 + X($20) stays in zero page")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAdc(0x75, 0xF0, 0x00);
                test_mem[0x0010] = operand;
                test_mem[0x0110] = decoy;

                TestStartCpu(a_start, 0x20, 0x00);
                TestCpuRunInstruction(cycle, 4);

                it("must read the operand from $0010, not $0110")
                {
                    cycle[4].addr to_eq(0x0010);
                }

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }
        }

        describe("ADC abs ($6D)")
        {
            test_bus_cycle_t cycle[6];

            TestLoadAdc(0x6D, 0x34, 0x12);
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

            it("must add the operand to A")
            {
                cpu_dev_ptr->regs.reg_A to_eq(a_sum);
            }
        }

        describe("ADC abs,X ($7D)")
        {
            context("same page: $1234 + X($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAdc(0x7D, 0x34, 0x12);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }

            context("page crossed: $12F0 + X($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAdc(0x7D, 0xF0, 0x12);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }
        }

        describe("ADC abs,Y ($79)")
        {
            context("same page: $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[6];

                TestLoadAdc(0x79, 0x34, 0x12);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }

            context("page crossed: $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAdc(0x79, 0xF0, 0x12);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }
        }

        describe("ADC (ind,X) ($61)")
        {
            context("pointer $20 + X($04) = $24 -> $1234")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAdc(0x61, 0x20, 0x00);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }

            context("pointer wrap: $FE + X($01) = $FF, high byte from $00")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAdc(0x61, 0xFE, 0x00);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }
        }

        describe("ADC (ind),Y ($71)")
        {
            context("same page: ($20) = $1234 + Y($05) = $1239")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAdc(0x71, 0x20, 0x00);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }

            context("page crossed: ($20) = $12F0 + Y($20) = $1310")
            {
                test_bus_cycle_t cycle[8];

                TestLoadAdc(0x71, 0x20, 0x00);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }

            context("pointer wrap: ($FF) takes the high byte from $00")
            {
                test_bus_cycle_t cycle[7];

                TestLoadAdc(0x71, 0xFF, 0x00);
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

                it("must add the operand to A")
                {
                    cpu_dev_ptr->regs.reg_A to_eq(a_sum);
                }
            }
        }

        describe("ADC flags")
        {
            context("C (carry out of bit 7)")
            {
                it("must be set when the sum exceeds $FF")
                {
                    TestRunAdcImmediate(0xFF, false, 0x01, NULL);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(true);
                }

                it("must be cleared when the sum fits in a byte")
                {
                    TestRunAdcImmediate(0x10, true, 0x20, NULL);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(false);
                }

                it("must add the incoming carry to the sum")
                {
                    TestRunAdcImmediate(0x01, true, 0x01, NULL);
                    cpu_dev_ptr->regs.reg_A to_eq(0x03);
                }

                it("must carry out when only the incoming carry overflows")
                {
                    TestRunAdcImmediate(0xFF, true, 0x00, NULL);
                    TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(true);
                }
            }

            context("Z (zero result)")
            {
                it("must be set when the result is zero")
                {
                    TestRunAdcImmediate(0x00, false, 0x00, NULL);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(true);
                }

                it("must be set when the result wraps to zero")
                {
                    TestRunAdcImmediate(0xFF, false, 0x01, NULL);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(true);
                }

                it("must be cleared when the result is non-zero")
                {
                    TestRunAdcImmediate(0x00, false, 0x01, NULL);
                    TestIsFlagSet(CPU_FLAG_Z_MASK) to_eq(false);
                }
            }

            context("N (bit 7 of the result)")
            {
                it("must be set when bit 7 of the result is 1")
                {
                    TestRunAdcImmediate(0x00, false, 0x80, NULL);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(true);
                }

                it("must be cleared when bit 7 of the result is 0")
                {
                    TestRunAdcImmediate(0x00, false, 0x7F, NULL);
                    TestIsFlagSet(CPU_FLAG_N_MASK) to_eq(false);
                }
            }

            context("V and C (signed vs unsigned overflow)")
            {
                typedef struct
                {
                    uint8_t a;
                    uint8_t operand;
                    uint8_t sum;
                    bool    overflow;
                    bool    carry;
                } adc_case_t;

                /* Every combination of operand signs and result sign */
                const adc_case_t cases[] =
                {
                    /*  A     M     sum   V      C                                    */
                    { 0x50, 0x10, 0x60, false, false },   /*  80 +   16 =   96         */
                    { 0x50, 0x50, 0xA0, true,  false },   /*  80 +   80 =  160 > 127   */
                    { 0x50, 0x90, 0xE0, false, false },   /*  80 + -112 =  -32         */
                    { 0x50, 0xD0, 0x20, false, true  },   /*  80 +  -48 =   32         */
                    { 0xD0, 0x10, 0xE0, false, false },   /* -48 +   16 =  -32         */
                    { 0xD0, 0x50, 0x20, false, true  },   /* -48 +   80 =   32         */
                    { 0xD0, 0x90, 0x60, true,  true  },   /* -48 + -112 = -160 < -128  */
                    { 0xD0, 0xD0, 0xA0, false, true  },   /* -48 +  -48 =  -96         */
                };
                const size_t cases_count = sizeof(cases) / sizeof(cases[0]);

                /* hopa labels only the first check of each iteration, so one check per loop */
                it("must produce the 8-bit sum")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunAdcImmediate(cases[i].a, false, cases[i].operand, NULL);
                        cpu_dev_ptr->regs.reg_A to_eq(cases[i].sum);
                    }
                }

                it("must set V only when the signed result leaves -128..127")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunAdcImmediate(cases[i].a, false, cases[i].operand, NULL);
                        TestIsFlagSet(CPU_FLAG_V_MASK) to_eq(cases[i].overflow);
                    }
                }

                it("must set C only when the unsigned result exceeds 255")
                {
                    for (size_t i = 0; i < cases_count; i++)
                    {
                        TestRunAdcImmediate(cases[i].a, false, cases[i].operand, NULL);
                        TestIsFlagSet(CPU_FLAG_C_MASK) to_eq(cases[i].carry);
                    }
                }
            }

            context("flags ADC must not touch")
            {
                it("must keep I")
                {
                    TestRunAdcImmediate(0x00, false, 0x00, NULL);
                    TestIsFlagSet(CPU_FLAG_I_MASK) to_eq(true);
                }
            }
        }
    }
}
