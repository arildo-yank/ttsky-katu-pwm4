## How it works

PWM4 has four 16-bit PWM channels that share one counter. It is configured over SPI (mode 0, MSB first). The counter runs
from 0 to PERIOD, so one period lasts PERIOD + 1 clock cycles. Channel *i* is high for min(DUTY*i*, PERIOD + 1) cycles of
each period. New PERIOD, DUTY and channel-enable values take effect only at the end of the current period, so no pulse ever
has a mixed width.

Each SPI frame has 24 bits, with `spi_cs_n` low from the first bit to the last:

| Bits | Content |
|---|---|
| 23 | 1 = write, 0 = read |
| 22:16 | register address |
| 15:0 | data (on reads, returned on `spi_miso`) |

| Address | Name | Function |
|---|---|---|
| 0x00 | CTRL | [3:0] channel enable, [4] global enable |
| 0x01 | PERIOD | counter limit |
| 0x02 to 0x05 | DUTY0 to DUTY3 | high cycles per period |
| 0x06 | ID | read only, 0x4B43 ("KC") |

All registers reset to 0, except ID. Other addresses read as 0 and ignore writes.

## How to test

1. Provide a clock (up to 50 MHz) and pulse `rst_n` low.
2. Keep `spi_sclk` at or below clock / 8. The SPI pins are sampled by the system clock.
3. Read the ID: send 0x060000 and expect 0x4B43 in the last 16 bits.
4. Write PERIOD = 9 (0x810009), DUTY0 = 3 (0x820003) and CTRL = 0x11 (0x800011).
5. `uo[0]` is now high for 3 of every 10 clock cycles.

`spi_miso` is always driven, so do not share it with another SPI device.

## External hardware

None. Any SPI master works, including the microcontroller on the demo board. The SPI pins follow the SPI Pmod order. LEDs or
an oscilloscope on `uo[3:0]` show the PWM outputs.
