source("src/cpu.c")
{
    #include "../src/cpu.h"
    {
        describe("ADC")
        {
            CpuReset();

            context("Opcode 0x69")
            {
                CpuAdcInstr(0x69, 0x00, 0);

                it("must be correct Zero flag")
                {
                    uint8_t status;

                    status = CpuGetStatusReg() & CPU_FLAG_Z_MASK;

                    status to_eq(CPU_FLAG_Z_MASK);
                }

                it("must be correct Carry flag")
                {
                    uint8_t status;

                    status = CpuGetStatusReg() & CPU_FLAG_C_MASK;

                    status not_to_eq(CPU_FLAG_C_MASK);
                }

                it("must be correct Negative flag")
                {
                    uint8_t status;

                    status = CpuGetStatusReg() & CPU_FLAG_N_MASK;

                    status not_to_eq(CPU_FLAG_N_MASK);
                }

                it("must be correct Overflow flag")
                {
                    uint8_t status;

                    status = CpuGetStatusReg() & CPU_FLAG_V_MASK;

                    status not_to_eq(CPU_FLAG_V_MASK);
                }
            }
        }
    }
}
