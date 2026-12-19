// KATU-CHIP 0 · PWM4 · topo: SPI + registradores + núcleo de 4 canais
`default_nettype none

module pwm4 (
    input  wire       clk,
    input  wire       rst_n,      // assíncrono, ativo baixo
    input  wire       sclk,
    input  wire       cs_n,
    input  wire       mosi,
    output wire       miso,
    output wire [3:0] pwm
);
    localparam [15:0] ID = 16'h4B43;   // "KC"

    // Reset: entra na hora, sai sincronizado com clk (2 flip-flops)
    reg [1:0] rst_sync;
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) rst_sync <= 2'b00;
        else        rst_sync <= {rst_sync[0], 1'b1};
    end
    wire rst = !rst_sync[1];

    wire        wr_stb;
    wire [6:0]  addr;
    wire [15:0] wdata;
    wire [6:0]  raddr;
    reg  [15:0] rdata;

    spi_slave u_spi (
        .clk(clk), .rst(rst),
        .sclk_i(sclk), .cs_n_i(cs_n), .mosi_i(mosi), .miso(miso),
        .wr_stb(wr_stb), .addr(addr), .wdata(wdata),
        .raddr(raddr), .rdata(rdata)
    );

    reg [4:0]  ctrl;
    reg [15:0] period;
    reg [15:0] duty0, duty1, duty2, duty3;

    always @(posedge clk) begin
        if (rst) begin
            ctrl   <= 5'd0;
            period <= 16'd0;
            duty0  <= 16'd0;
            duty1  <= 16'd0;
            duty2  <= 16'd0;
            duty3  <= 16'd0;
        end else if (wr_stb) begin
            case (addr)
                7'h00: ctrl   <= wdata[4:0];
                7'h01: period <= wdata;
                7'h02: duty0  <= wdata;
                7'h03: duty1  <= wdata;
                7'h04: duty2  <= wdata;
                7'h05: duty3  <= wdata;
                default: ;
            endcase
        end
    end

    always @(*) begin
        case (raddr)
            7'h00:   rdata = {11'd0, ctrl};
            7'h01:   rdata = period;
            7'h02:   rdata = duty0;
            7'h03:   rdata = duty1;
            7'h04:   rdata = duty2;
            7'h05:   rdata = duty3;
            7'h06:   rdata = ID;
            default: rdata = 16'd0;
        endcase
    end

    pwm4_core #(.W(16)) u_core (
        .clk(clk), .rst(rst),
        .glob_en(ctrl[4]), .ch_en(ctrl[3:0]),
        .period_in(period),
        .duty_in({duty3, duty2, duty1, duty0}),
        .pwm(pwm)
    );

`ifdef FORMAL
    // ---------------------------------------------------------------
    // Topo: mapa de registradores da especificação (spec/PWM4.md), com os valores escritos por extenso
    // ---------------------------------------------------------------
    initial assume (!rst_n);
    reg f_past = 1'b0;
    always @(posedge clk) f_past <= 1'b1;

    // leitura: cada endereço devolve o registrador certo; 0x06 é o ID 0x4B43; o resto lê zero
    always @(*) if (f_past) begin
        case (raddr)
            7'h00:   assert (rdata == {11'd0, ctrl});
            7'h01:   assert (rdata == period);
            7'h02:   assert (rdata == duty0);
            7'h03:   assert (rdata == duty1);
            7'h04:   assert (rdata == duty2);
            7'h05:   assert (rdata == duty3);
            7'h06:   assert (rdata == 16'h4B43);
            default: assert (rdata == 16'h0000);
        endcase
    end

    always @(posedge clk) if (f_past) begin
        if ($past(rst)) begin
            // reset zera a configuração
            assert (ctrl == 5'd0 && period == 16'd0);
            assert (duty0 == 16'd0 && duty1 == 16'd0 && duty2 == 16'd0 && duty3 == 16'd0);
        end else begin
            // escrita só muda o registrador endereçado, com o dado escrito (CTRL guarda 5 bits; ID não muda)
            assert (ctrl   == (($past(wr_stb) && $past(addr) == 7'h00) ? $past(wdata[4:0]) : $past(ctrl)));
            assert (period == (($past(wr_stb) && $past(addr) == 7'h01) ? $past(wdata) : $past(period)));
            assert (duty0  == (($past(wr_stb) && $past(addr) == 7'h02) ? $past(wdata) : $past(duty0)));
            assert (duty1  == (($past(wr_stb) && $past(addr) == 7'h03) ? $past(wdata) : $past(duty1)));
            assert (duty2  == (($past(wr_stb) && $past(addr) == 7'h04) ? $past(wdata) : $past(duty2)));
            assert (duty3  == (($past(wr_stb) && $past(addr) == 7'h05) ? $past(wdata) : $past(duty3)));
        end
    end

`ifdef FORMAL_E2E
    // ---------------------------------------------------------------
    // Ponta a ponta, nos pinos: um modelo de referência faz o papel do mestre SPI e do mapa de registradores.
    // Suposições do mestre (spec/PWM4.md): modo 0, sclk em repouso baixo, cada nível de sclk dura pelo menos
    // 4 ciclos de clk (sclk <= clk/8), cs_n só muda com sclk baixo, reset só no início.
    // ---------------------------------------------------------------
    reg [2:0] f_idade = 3'd0;              // ciclos desde a última mudança de sclk (satura em 7)
    reg [2:0] f_pos   = 3'd0;              // ciclos desde a saída do reset interno (satura em 7)
    always @(posedge clk) begin
        f_idade <= (sclk != $past(sclk)) ? 3'd1 : (f_idade == 3'd7 ? 3'd7 : f_idade + 3'd1);
        f_pos   <= rst ? 3'd0 : (f_pos == 3'd7 ? 3'd7 : f_pos + 3'd1);
    end
    always @(posedge clk) if (f_past) begin
        if (sclk != $past(sclk)) assume (f_idade >= 3'd4);
        if (cs_n != $past(cs_n)) assume (!sclk && !$past(sclk));
        if ($past(rst_n)) assume (rst_n);
        if (rst || f_pos < 3'd4) assume (!sclk && cs_n);
    end

    // mestre: o bit do quadro é o mosi no primeiro ciclo de clk com sclk alto, com cs_n baixo
    reg  f_sclk_ant = 1'b0;
    always @(posedge clk) f_sclk_ant <= sclk;
    wire f_sobe = sclk && !f_sclk_ant;
    reg [4:0]  f_n = 5'd0;
    reg [23:0] f_q = 24'd0;
    // mapa de registradores de referência
    reg [4:0]  f_ctrl = 5'd0;
    reg [15:0] f_per = 16'd0, f_d0 = 16'd0, f_d1 = 16'd0, f_d2 = 16'd0, f_d3 = 16'd0;
    reg [15:0] f_lido = 16'd0;            // o que a leitura deste quadro tem de devolver
    wire [23:0] f_q1 = {f_q[22:0], mosi};
    reg [15:0] f_mapa;
    always @(*) begin
        case (f_q1[6:0])                   // endereço completo quando chega o 8º bit
            7'h00:   f_mapa = {11'd0, f_ctrl};
            7'h01:   f_mapa = f_per;
            7'h02:   f_mapa = f_d0;
            7'h03:   f_mapa = f_d1;
            7'h04:   f_mapa = f_d2;
            7'h05:   f_mapa = f_d3;
            7'h06:   f_mapa = 16'h4B43;
            default: f_mapa = 16'h0000;
        endcase
    end
    always @(posedge clk) begin
        if (rst) begin
            f_n <= 5'd0; f_q <= 24'd0;
            f_ctrl <= 5'd0; f_per <= 16'd0; f_d0 <= 16'd0; f_d1 <= 16'd0; f_d2 <= 16'd0; f_d3 <= 16'd0;
        end else if (cs_n) begin
            f_n <= 5'd0; f_q <= 24'd0;
        end else if (f_sobe && f_n < 5'd24) begin
            f_n <= f_n + 5'd1;
            f_q <= f_q1;
            if (f_n == 5'd7) f_lido <= f_mapa;
            if (f_n == 5'd23 && f_q1[23]) begin
                case (f_q1[22:16])
                    7'h00: f_ctrl <= f_q1[4:0];
                    7'h01: f_per  <= f_q1[15:0];
                    7'h02: f_d0   <= f_q1[15:0];
                    7'h03: f_d1   <= f_q1[15:0];
                    7'h04: f_d2   <= f_q1[15:0];
                    7'h05: f_d3   <= f_q1[15:0];
                    default: ;
                endcase
            end
        end
    end
    // E1 escrita: os registradores do bloco são os de referência, 3 ciclos de clk depois
    //    (2 de sincronização dos pinos + 1 do pulso de escrita)
    always @(posedge clk) if (f_past && f_pos == 3'd7) begin
        assert (ctrl == $past(f_ctrl, 3) && period == $past(f_per, 3));
        assert (duty0 == $past(f_d0, 3) && duty1 == $past(f_d1, 3));
        assert (duty2 == $past(f_d2, 3) && duty3 == $past(f_d3, 3));
    end
    // E2 leitura: em cada subida de sclk dos bits 8..23 de um quadro, miso traz o bit certo, MSB primeiro
    wire [3:0] f_bit = 4'd15 - (f_n[3:0] - 4'd8);
    always @(*) if (f_past && f_pos == 3'd7 && !cs_n && f_sobe && f_n >= 5'd8 && f_n <= 5'd23)
        assert (miso == f_lido[f_bit]);

    // cobertura: lê o ID pelos pinos (os 2 primeiros bits do dado já conferidos)
    always @(posedge clk) if (f_past) cover (!cs_n && f_sobe && f_n == 5'd10 && f_lido == 16'h4B43);
`endif
`endif
endmodule

`default_nettype wire
