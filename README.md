![](../../workflows/gds/badge.svg) ![](../../workflows/docs/badge.svg) ![](../../workflows/test/badge.svg)

# PWM4: 4-channel SPI PWM (KATU-CHIP 0)

Four 16-bit PWM channels with glitch-free updates, configured over SPI. Made for [Tiny Tapeout](https://tinytapeout.com)
(SkyWater SKY130, 1x2 tiles, 50 MHz).

- [How it works, registers and how to test](docs/info.md)
- Pins: SPI on `uio[3:0]` (cs_n, mosi, miso, sclk), PWM on `uo[3:0]`

Based on the Tiny Tapeout Verilog template. License: Apache 2.0.
