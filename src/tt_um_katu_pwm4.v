// KATU-CHIP 0 · PWM4 · invólucro para o Tiny Tapeout (SKY130). Guia: tt/pwm4/LEIA.md.
// Só liga os pinos do PWM4 às portas fixas do Tiny Tapeout; nenhuma lógica nova. O bloco (pwm4) não muda.
//   uio[0] cs_n · uio[1] mosi · uio[2] miso (única saída do grupo) · uio[3] sclk   (ordem do Pmod de SPI)
//   uo_out[3:0] pwm · uo_out[7:4] em zero · ui_in sem uso
// O reset e as três entradas do SPI já passam por 2 flip-flops dentro do pwm4.
`default_nettype none

module tt_um_katu_pwm4 (
    input  wire [7:0] ui_in,     // entradas dedicadas
    output wire [7:0] uo_out,    // saídas dedicadas
    input  wire [7:0] uio_in,    // bidirecionais: entrada
    output wire [7:0] uio_out,   // bidirecionais: saída
    output wire [7:0] uio_oe,    // bidirecionais: 1 = saída
    input  wire       ena,       // 1 sempre que o projeto está ligado
    input  wire       clk,
    input  wire       rst_n      // ativo baixo
);
    wire       miso;
    wire [3:0] pwm;

    pwm4 u_pwm4 (
        .clk(clk), .rst_n(rst_n),
        .sclk(uio_in[3]), .cs_n(uio_in[0]), .mosi(uio_in[1]), .miso(miso),
        .pwm(pwm)
    );

    assign uo_out  = {4'b0000, pwm};
    assign uio_out = {5'b00000, miso, 2'b00};
    assign uio_oe  = 8'b0000_0100;

    wire _unused = &{ena, ui_in, uio_in[7:4], uio_in[2], 1'b0};
endmodule

`default_nettype wire
