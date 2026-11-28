/*
 * Test bench for the CPU: 64 KB of RAM on the bus plus clock and reset drivers.
 *
 * The file is included inside a hopa spec block (the body of main), so the
 * helpers are GCC nested functions. Loops are written with `while`, because
 * hopa redefines `for` for its own iteration reports.
 */

#define TEST_VECTOR_RESET       0xFFFC
#define TEST_VECTOR_IRQ_BRK     0xFFFE
#define TEST_STACK_BASE         0x0100
#define TEST_RESET_CYCLES       7

typedef struct
{
    uint16_t    addr;
    uint8_t     data;
    bool        rw;
} test_bus_cycle_t;

static uint8_t         test_mem[0x10000];
static cpu_interface_t test_bus;

void TestMemoryClear(void)
{
    memset(test_mem, 0, sizeof(test_mem));
}

void TestMemoryWriteWord(uint16_t addr, uint16_t word)
{
    test_mem[addr]                = (uint8_t)(word & 0xFF);
    test_mem[(uint16_t)(addr + 1)] = (uint8_t)(word >> 8);
}

uint16_t TestStackAddr(uint8_t sp)
{
    return TEST_STACK_BASE + sp;
}

void TestClockEdge(bool level)
{
    test_bus.clk = level;
    CpuPoll(&test_bus);
}

void TestMemoryRespond(void)
{
    if (test_bus.rw)
    {
        test_bus.data = test_mem[test_bus.addr];
    }
    else
    {
        test_mem[test_bus.addr] = test_bus.data;
    }
}

test_bus_cycle_t TestBusSnapshot(void)
{
    return (test_bus_cycle_t){ .addr = test_bus.addr, .data = test_bus.data, .rw = test_bus.rw };
}

/* One CPU cycle: the CPU drives the bus, then the memory answers it. */
test_bus_cycle_t TestCpuCycle(void)
{
    int tick = 0;

    while (tick < CPU_CLK_MODE)
    {
        TestClockEdge(false);
        TestClockEdge(true);
        tick++;
    }

    TestMemoryRespond();

    return TestBusSnapshot();
}

/* Runs `count` cycles; `trace` may be NULL when the cycles are not inspected. */
void TestCpuRun(test_bus_cycle_t *trace, int count)
{
    int cycle = 0;

    while (cycle < count)
    {
        test_bus_cycle_t bus_cycle = TestCpuCycle();

        if (trace != NULL)
        {
            trace[cycle] = bus_cycle;
        }
        cycle++;
    }
}

/* White-box access to the CPU state, for checking registers and flags. */
cpu_dev_t *TestCpuDev(void)
{
    return (cpu_dev_t*)CpuGetDev();
}

bool TestIsFlagSet(uint8_t mask)
{
    return (TestCpuDev()->regs.reg_P & mask) != 0;
}

void TestSetFlag(uint8_t mask, bool is_set)
{
    cpu_regs_t *regs = &TestCpuDev()->regs;

    regs->reg_P = is_set ? (regs->reg_P | mask) : (regs->reg_P & ~mask);
}

/*
 * Pulses /RST and runs the reset sequence.
 * Afterwards the bus holds the first opcode fetch from the reset vector.
 */
void TestCpuReset(test_bus_cycle_t *trace)
{
    test_bus.nRst = false;
    TestClockEdge(false);
    TestClockEdge(true);
    test_bus.nRst = true;

    TestCpuRun(trace, TEST_RESET_CYCLES);
}

/* Points the reset vector at `addr` and resets: the next cycle fetches the opcode at `addr`. */
void TestCpuBootAt(uint16_t addr)
{
    TestMemoryWriteWord(TEST_VECTOR_RESET, addr);
    TestCpuReset(NULL);
}

/*
 * Runs one instruction of `cycles` cycles. `trace` may be NULL; otherwise it
 * needs cycles + 2 entries, numbered as in 6502 datasheets:
 *   trace[1]              - opcode fetch
 *   trace[2..cycles]      - cycles of the instruction
 *   trace[cycles + 1]     - opcode fetch of the next instruction
 */
void TestCpuRunInstruction(test_bus_cycle_t *trace, int cycles)
{
    if (trace == NULL)
    {
        TestCpuRun(NULL, cycles);
        return;
    }

    trace[1] = TestBusSnapshot();
    TestCpuRun(&trace[2], cycles);
}
