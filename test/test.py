import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles

DIV = 30          # 50 MHz / 31 / 14 ticks = 115200 baud
BIT = 434         # clock cycles per UART bit


@cocotb.test()
async def test_uart_tx(dut):
    cocotb.start_soon(Clock(dut.clk, 20, unit="ns").start())

    prog = [0xE001] * 16  # JMP 0
    prog[0:6] = [0xC000, 0xA007, 0x0D0E, 0x2C00, 0x8003, 0x0D0F]

    # Reset, held in programming mode
    dut.ena.value = 1
    dut.ui_in.value = 0b001
    dut.uio_in.value = 0xA5
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1

    # Shift in divider, then instruction 15 down to 0, MSB first
    cfg = DIV
    for word in reversed(prog):
        cfg = (cfg << 16) | word
    for i in range(263, -1, -1):
        data = ((cfg >> i) & 1) << 2
        for clk_bit in (0, 1, 0):
            dut.ui_in.value = 0b001 | data | (clk_bit << 1)
            await ClockCycles(dut.clk, 4)

    # Run with TX_VALID low, then raise it
    dut.ui_in.value = 0
    await ClockCycles(dut.clk, 20)
    dut.ui_in.value = 0b100

    for _ in range(2000):
        await ClockCycles(dut.clk, 1)
        if (int(dut.uo_out.value) & 1) == 0:
            break
    else:
        assert False, "no start bit"
    dut.ui_in.value = 0

    await ClockCycles(dut.clk, BIT + BIT // 2)
    got = 0
    for i in range(8):
        got |= (int(dut.uo_out.value) & 1) << i
        await ClockCycles(dut.clk, BIT)

    assert int(dut.uo_out.value) & 1 == 1, "bad stop bit"
    assert got == 0xA5, f"got {got:#04x}"
