// KATU-CHIP 0 · PWM4 · núcleo de 4 canais
// Escrito à mão pela sessão (sem modelo pago). Especificação: spec/PWM4.md
`default_nettype none

module pwm4_core #(
    parameter W = 16
) (
    input  wire           clk,
    input  wire           rst,        // síncrono, ativo alto
    input  wire           glob_en,
    input  wire [3:0]     ch_en,
    input  wire [W-1:0]   period_in,
    input  wire [4*W-1:0] duty_in,
    output reg  [3:0]     pwm
);
    // Valores ativos (sombra): só mudam no fim do período, com o bloco desligado ou no reset.
    reg [W-1:0] cnt;
    reg [W-1:0] period_a;
    reg [W-1:0] duty_a0, duty_a1, duty_a2, duty_a3;
    reg [3:0]   en_a;

    wire wrap = (cnt >= period_a);
    wire load = !glob_en || wrap;

    wire [3:0] on;
    assign on[0] = glob_en && en_a[0] && (cnt < duty_a0);
    assign on[1] = glob_en && en_a[1] && (cnt < duty_a1);
    assign on[2] = glob_en && en_a[2] && (cnt < duty_a2);
    assign on[3] = glob_en && en_a[3] && (cnt < duty_a3);

    always @(posedge clk) begin
        if (rst) begin
            cnt      <= {W{1'b0}};
            period_a <= {W{1'b0}};
            duty_a0  <= {W{1'b0}};
            duty_a1  <= {W{1'b0}};
            duty_a2  <= {W{1'b0}};
            duty_a3  <= {W{1'b0}};
            en_a     <= 4'b0;
            pwm      <= 4'b0;
        end else begin
            pwm <= on;
            if (load) begin
                cnt      <= {W{1'b0}};
                period_a <= period_in;
                duty_a0  <= duty_in[0*W +: W];
                duty_a1  <= duty_in[1*W +: W];
                duty_a2  <= duty_in[2*W +: W];
                duty_a3  <= duty_in[3*W +: W];
                en_a     <= ch_en;
            end else begin
                cnt <= cnt + 1'b1;
            end
        end
    end

`ifdef FORMAL
    // ---------------------------------------------------------------
    // Propriedades formais (provadas por k-indução no SymbiYosys)
    // ---------------------------------------------------------------
    reg f_past = 1'b0;
    always @(posedge clk) f_past <= 1'b1;

    initial assume (rst);

    wire [W-1:0] f_duty [0:3];
    assign f_duty[0] = duty_a0;
    assign f_duty[1] = duty_a1;
    assign f_duty[2] = duty_a2;
    assign f_duty[3] = duty_a3;

    // P1: o contador nunca passa do período ativo
    always @(*) if (f_past) assert (cnt <= period_a);

    always @(posedge clk) if (f_past) begin
        // P2: saída registrada = condição do ciclo anterior
        if (!$past(rst)) assert (pwm == $past(on));
        // P3: depois do reset, tudo baixo e zerado
        if ($past(rst)) assert (pwm == 4'b0 && cnt == 0 && en_a == 4'b0);
        // P4: valores ativos estáveis dentro do período (troca sem glitch)
        if (!$past(rst) && !$past(load)) begin
            assert (period_a == $past(period_a));
            assert (duty_a0 == $past(duty_a0) && duty_a1 == $past(duty_a1));
            assert (duty_a2 == $past(duty_a2) && duty_a3 == $past(duty_a3));
            assert (en_a == $past(en_a));
            assert (cnt == $past(cnt) + 1'b1);
        end
        // P5: bloco desligado -> saídas baixas no ciclo seguinte
        if (!$past(rst) && !$past(glob_en)) assert (pwm == 4'b0);
        // P7: no fim do período (ou com o bloco desligado) a sombra carrega exatamente os registradores
        // de configuração do ciclo anterior, e o contador recomeça do zero
        if (!$past(rst) && $past(load)) begin
            assert (cnt == 0);
            assert (period_a == $past(period_in));
            assert (duty_a0 == $past(duty_in[0*W +: W]) && duty_a1 == $past(duty_in[1*W +: W]));
            assert (duty_a2 == $past(duty_in[2*W +: W]) && duty_a3 == $past(duty_in[3*W +: W]));
            assert (en_a == $past(ch_en));
        end
    end

    // P6: largura do pulso. f_hi[i] conta os ciclos altos desde o início do período.
    genvar gi;
    generate for (gi = 0; gi < 4; gi = gi + 1) begin : f_ch
        reg [W:0] f_hi = 0;
        wire [W:0] f_min_cnt  = (cnt < f_duty[gi]) ? {1'b0, cnt} : {1'b0, f_duty[gi]};
        wire [W:0] f_len      = {1'b0, period_a} + 1'b1;
        wire [W:0] f_min_full = ({1'b0, f_duty[gi]} < f_len) ? {1'b0, f_duty[gi]} : f_len;

        always @(posedge clk) begin
            if (rst || load) f_hi <= 0;
            else             f_hi <= f_hi + on[gi];
        end

        always @(*) if (f_past && !rst) begin
            // invariante: até aqui, alto por min(cnt, DUTY) ciclos (ou 0 se o canal está desligado)
            assert (f_hi == (en_a[gi] ? f_min_cnt : 0));
            // no último ciclo do período, a largura total é exatamente min(DUTY, PERIOD+1)
            if (glob_en && wrap)
                assert (f_hi + on[gi] == (en_a[gi] ? f_min_full : 0));
        end
    end endgenerate

    // Coberturas: mostram que os casos interessantes são alcançáveis
    always @(posedge clk) if (f_past && !rst) begin
        cover (glob_en && wrap && period_a == 3 && duty_a0 == 2 && en_a[0]);
        cover (glob_en && wrap && period_a == 2 && duty_a1 > 3 && en_a[1]);
        cover ($past(pwm[0]) && !pwm[0]);
    end
`endif
endmodule

`default_nettype wire
