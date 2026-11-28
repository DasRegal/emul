source("src/cpu.c")
{
    #include "../src/cpu_prv.h"
    #include "../src/cpu.h"
    {
        // describe("Status Register")
        // {
        //     context("Zero Ststus flag")
        //     {
        //         CpuPower();

        //         /*
        //          * A = 0
        //          * ADC #$00
        //          * */
        //         CpuAdcInstr(0x69, 0x00, 0);

        //         it("must be correct flag when zero result")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_Z_MASK;
        //             status to_eq(CPU_FLAG_Z_MASK);
        //         }

        //         /*
        //          * A = 0
        //          * ADC #$80
        //          * */
        //         CpuAdcInstr(0x69, 0x80, 0);

        //         it("must be correct flag when non-zero result")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_Z_MASK;

        //             status not_to_eq(CPU_FLAG_Z_MASK);
        //         }

        //     }

        //     context("Carry Status flag")
        //     {
        //         CpuPower();

        //         /*
        //          * A = 0
        //          * ADC #$FF
        //          * */
        //         CpuAdcInstr(0x69, 0xFF, 0);

        //         it("must be correct flag when not carry result")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_C_MASK;
        //             status not_to_eq(CPU_FLAG_C_MASK);
        //         }

        //         /*
        //          * A = 0xFF
        //          * ADC #$01
        //          * */
        //         CpuAdcInstr(0x69, 0x01, 0);

        //         it("must be correct flag when carry result")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_C_MASK;

        //             status to_eq(CPU_FLAG_C_MASK);
        //         }

        //         /*
        //          * A = 0
        //          * ADC #$01
        //          * */
        //         CpuAdcInstr(0x69, 0x01, 0);

        //         it("must be reset flag when")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_C_MASK;

        //             status not_to_eq(CPU_FLAG_C_MASK);
        //         }
        //     }

        //     context("Negative Status flag")
        //     {
        //         CpuPower();

        //         /*
        //          * A = 0
        //          * ADC #$FF
        //          * */
        //         CpuAdcInstr(0x69, 0xFF, 0);

        //         it("must be correct flag when negative result")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_N_MASK;
        //             status to_eq(CPU_FLAG_N_MASK);
        //         }

        //         /*
        //          * A = 0xFF
        //          * ADC #$01
        //          * */
        //         CpuAdcInstr(0x69, 0x01, 0);

        //         it("must be reset flag")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_N_MASK;

        //             status not_to_eq(CPU_FLAG_N_MASK);
        //         }
        //     }

        //     context("Overflow Status flag")
        //     {
        //         CpuPower();

        //         /*
        //          * A = 0
        //          * ADC #$7F
        //          * */
        //         CpuAdcInstr(0x69, 0x7F, 0);

        //         it("must be correct flag when no overflow")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_V_MASK;
        //             status not_to_eq(CPU_FLAG_V_MASK);
        //         }

        //         /*
        //          * A = 0x7F
        //          * ADC #$01
        //          * */
        //         CpuAdcInstr(0x69, 0x01, 0);

        //         it("must be correct flag when overflow")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_V_MASK;

        //             status to_eq(CPU_FLAG_V_MASK);
        //         }

        //         /*
        //          * A = 0x80
        //          * ADC #$01
        //          * */
        //         CpuAdcInstr(0x69, 0x01, 0);

        //         it("must be reset flag")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_V_MASK;

        //             status not_to_eq(CPU_FLAG_V_MASK);
        //         }
        //     }
        // }

        // describe("ADC Instructions")
        // {
        //     context("#Immediate")
        //     {
        //         CpuPower();
        //         /*
        //          * A = 0
        //          * ADC #$7F
        //          * */
        //         CpuAdcInstr(0x69, 0x7F, 0);

        //         it("must be correct flag when no overflow")
        //         {
        //             uint8_t status;

        //             status = CpuGetStatusReg() & CPU_FLAG_V_MASK;
        //             status not_to_eq(CPU_FLAG_V_MASK);
        //         }
        //     }
        // }
    }
}
