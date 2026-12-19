# PWM4 (KATU-CHIP 0): the SPI master and the PWM outputs, seen from the Tiny Tapeout pins only.
# Runs on the RTL and on the gate-level netlist (GATES=yes).
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge

CS, MOSI, MISO, SCLK = 1, 2, 4, 8


async def spi(dut, word):
    """One 24-bit frame, mode 0, sclk = clk / 16. Returns the last 16 bits read from miso."""
    read = 0
    dut.uio_in.value = 0
    await ClockCycles(dut.clk, 8)
    for i in range(23, -1, -1):
        bit = MOSI if (word >> i) & 1 else 0
        dut.uio_in.value = bit
        await ClockCycles(dut.clk, 8)
        read = (read << 1) | (1 if int(dut.uio_out.value) & MISO else 0)
        dut.uio_in.value = bit | SCLK
        await ClockCycles(dut.clk, 8)
    dut.uio_in.value = 0
    await ClockCycles(dut.clk, 8)
    dut.uio_in.value = CS
    await ClockCycles(dut.clk, 8)
    return read & 0xFFFF


async def write(dut, addr, data):
    await spi(dut, (1 << 23) | (addr << 16) | data)


async def high_cycles(dut, cycles):
    count = [0] * 4
    for _ in range(cycles):
        await FallingEdge(dut.clk)
        value = int(dut.uo_out.value)
        assert value >> 4 == 0
        for i in range(4):
            count[i] += (value >> i) & 1
    return count


@cocotb.test()
async def test_pwm4(dut):
    cocotb.start_soon(Clock(dut.clk, 20, unit="ns").start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = CS
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    assert int(dut.uo_out.value) == 0
    assert int(dut.uio_oe.value) == MISO
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 10)

    assert await spi(dut, 0x060000) == 0x4B43
    for addr, data in ((1, 9), (2, 3), (3, 0), (4, 10), (5, 5)):
        await write(dut, addr, data)
        assert await spi(dut, addr << 16) == data
    assert await high_cycles(dut, 50) == [0, 0, 0, 0]

    await write(dut, 0, 0x1F)
    await ClockCycles(dut.clk, 40)
    assert await high_cycles(dut, 200) == [60, 0, 200, 100]

    await write(dut, 2, 7)
    await ClockCycles(dut.clk, 40)
    assert await high_cycles(dut, 200) == [140, 0, 200, 100]

    await write(dut, 0, 0x0F)
    await ClockCycles(dut.clk, 4)
    assert await high_cycles(dut, 50) == [0, 0, 0, 0]
