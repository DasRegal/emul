source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    #include "cpu_bus_helper.ch"
    {
        describe("RESET")
        {
            const uint16_t   program_start = 0x8000;
            test_bus_cycle_t reset[TEST_RESET_CYCLES];
            uint8_t          sp;

            TestMemoryClear();
            TestMemoryWriteWord(TEST_VECTOR_RESET, program_start);

            TestCpuReset(reset);
            sp = (uint8_t)reset[1].addr;

            it("must not write to the stack")
            {
                reset[1].rw to_eq(true);
                reset[2].rw to_eq(true);
                reset[3].rw to_eq(true);
            }

            it("must walk the stack down by 3 bytes")
            {
                reset[1].addr to_eq(TestStackAddr(sp));
                reset[2].addr to_eq(TestStackAddr(sp - 1));
                reset[3].addr to_eq(TestStackAddr(sp - 2));
            }

            it("must read the reset vector from $FFFC/$FFFD")
            {
                reset[4].addr to_eq(TEST_VECTOR_RESET);
                reset[5].addr to_eq(TEST_VECTOR_RESET + 1);
            }

            it("must fetch the first opcode from the reset vector")
            {
                reset[6].addr to_eq(program_start);
                reset[6].rw   to_eq(true);
            }
        }

        describe("BRK")
        {
            /* cycle[N] is the bus in cycle N, numbered as in 6502 datasheets */
            const uint16_t   brk_addr     = 0x8000;
            const uint16_t   handler_addr = 0x9000;
            test_bus_cycle_t cycle[9];
            uint8_t          sp;

            TestMemoryClear();
            TestMemoryWriteWord(TEST_VECTOR_RESET,   brk_addr);
            TestMemoryWriteWord(TEST_VECTOR_IRQ_BRK, handler_addr);
            test_mem[brk_addr]     = 0x00;      /* BRK                     */
            test_mem[brk_addr + 1] = 0xEA;      /* padding (signature) byte */
            test_mem[handler_addr] = 0x00;      /* nested BRK in handler   */

            TestCpuReset(NULL);
            cycle[1] = TestBusSnapshot();
            TestCpuRun(&cycle[2], 7);
            sp = (uint8_t)cycle[3].addr;

            it("must fetch the opcode in cycle 1")
            {
                cycle[1].addr to_eq(brk_addr);
                cycle[1].data to_eq(0x00);
            }

            it("must read the padding byte in cycle 2")
            {
                cycle[2].addr to_eq(brk_addr + 1);
                cycle[2].rw   to_eq(true);
            }

            context("return address on the stack")
            {
                it("must push PCH of BRK+2 in cycle 3")
                {
                    cycle[3].rw   to_eq(false);
                    cycle[3].addr to_eq(TestStackAddr(sp));
                    cycle[3].data to_eq((uint8_t)((brk_addr + 2) >> 8));
                }

                it("must push PCL of BRK+2 in cycle 4")
                {
                    cycle[4].rw   to_eq(false);
                    cycle[4].addr to_eq(TestStackAddr(sp - 1));
                    cycle[4].data to_eq((uint8_t)((brk_addr + 2) & 0xFF));
                }
            }

            context("status on the stack")
            {
                it("must push P in cycle 5")
                {
                    cycle[5].rw   to_eq(false);
                    cycle[5].addr to_eq(TestStackAddr(sp - 2));
                }

                it("must push P with B set")
                {
                    (cycle[5].data & CPU_FLAG_B_MASK) to_eq(CPU_FLAG_B_MASK);
                }

                it("must push P with bit 5 set")
                {
                    (cycle[5].data & CPU_FLAG_1_MASK) to_eq(CPU_FLAG_1_MASK);
                }
            }

            it("must read the IRQ/BRK vector from $FFFE/$FFFF in cycles 6-7")
            {
                cycle[6].addr to_eq(TEST_VECTOR_IRQ_BRK);
                cycle[6].rw   to_eq(true);
                cycle[7].addr to_eq(TEST_VECTOR_IRQ_BRK + 1);
                cycle[7].rw   to_eq(true);
            }

            it("must fetch the handler opcode in cycle 8 (BRK takes 7 cycles)")
            {
                cycle[8].addr to_eq(handler_addr);
                cycle[8].rw   to_eq(true);
            }

            context("nested BRK in the handler")
            {
                test_bus_cycle_t nested[9];

                nested[1] = cycle[8];
                TestCpuRun(&nested[2], 7);

                it("must continue the stack 3 bytes lower")
                {
                    nested[3].addr to_eq(TestStackAddr(sp - 3));
                    nested[4].addr to_eq(TestStackAddr(sp - 4));
                    nested[5].addr to_eq(TestStackAddr(sp - 5));
                }

                it("must push the handler return address BRK+2")
                {
                    nested[3].data to_eq((uint8_t)((handler_addr + 2) >> 8));
                    nested[4].data to_eq((uint8_t)((handler_addr + 2) & 0xFF));
                }

                it("must push P with I set by the previous BRK")
                {
                    (nested[5].data & CPU_FLAG_I_MASK) to_eq(CPU_FLAG_I_MASK);
                }
            }
        }
    }
}
