// KATU-CHIP 0 · PWM4 · SPI escravo, modo 0, quadro de 24 bits
// As entradas SPI são sincronizadas e amostradas no domínio de clk (exige sclk <= clk/8).
`default_nettype none

module spi_slave (
    input  wire        clk,
    input  wire        rst,       // síncrono, ativo alto
    input  wire        sclk_i,
    input  wire        cs_n_i,
    input  wire        mosi_i,
    output wire        miso,
    output reg         wr_stb,    // pulso de 1 ciclo: escrever wdata em addr
    output reg  [6:0]  addr,
    output reg  [15:0] wdata,
    output wire [6:0]  raddr,     // endereço de leitura (válido quando bitcnt == 8)
    input  wire [15:0] rdata
);
    reg [2:0] sclk_s;
    reg [1:0] cs_s;
    reg [1:0] mosi_s;
    always @(posedge clk) begin
        if (rst) begin
            sclk_s <= 3'b000;
            cs_s   <= 2'b11;
            mosi_s <= 2'b00;
        end else begin
            sclk_s <= {sclk_s[1:0], sclk_i};
            cs_s   <= {cs_s[0], cs_n_i};
            mosi_s <= {mosi_s[0], mosi_i};
        end
    end

    wire sclk_rise = sclk_s[1] && !sclk_s[2];
    wire sclk_fall = !sclk_s[1] && sclk_s[2];
    wire cs_act    = !cs_s[1];

    reg [4:0]  bitcnt;
    reg [22:0] sh_in;
    reg [15:0] sh_out;
    reg        load_pend;

    wire [23:0] word = {sh_in, mosi_s[1]};

    assign raddr = sh_in[6:0];
    assign miso  = cs_act && sh_out[15];

    always @(posedge clk) begin
        wr_stb <= 1'b0;
        if (rst || !cs_act) begin
            bitcnt    <= 5'd0;
            sh_in     <= 23'd0;
            sh_out    <= 16'd0;
            load_pend <= 1'b0;
            if (rst) begin
                addr  <= 7'd0;
                wdata <= 16'd0;
            end
        end else begin
            if (sclk_rise && bitcnt < 5'd24) begin
                sh_in  <= word[22:0];
                bitcnt <= bitcnt + 5'd1;
                if (bitcnt == 5'd7)
                    load_pend <= 1'b1;       // endereço completo: carregar o dado de leitura
                if (bitcnt == 5'd23 && word[23]) begin
                    wr_stb <= 1'b1;
                    addr   <= word[22:16];
                    wdata  <= word[15:0];
                end
            end
            if (load_pend) begin
                sh_out    <= rdata;          // raddr = sh_in[6:0] já está estável
                load_pend <= 1'b0;
            end else if (sclk_fall && bitcnt > 5'd8) begin
                sh_out <= {sh_out[14:0], 1'b0};
            end
        end
    end

`ifdef FORMAL
    reg f_past = 1'b0;
    always @(posedge clk) f_past <= 1'b1;
    initial assume (rst);

    always @(*) if (f_past) begin
        assert (bitcnt <= 5'd24);
        if (!cs_act) assert (!miso);
        if (load_pend) assert (bitcnt == 5'd8);
    end
    always @(posedge clk) if (f_past && !$past(rst)) begin
        // escrita só no 24º bit de um quadro de escrita, com o chip selecionado
        if (wr_stb) assert ($past(cs_act) && $past(bitcnt) == 5'd23 && $past(sclk_rise));
        // chip não selecionado zera o quadro
        if (!$past(cs_act)) assert (bitcnt == 5'd0 && !wr_stb);
    end
    // ---------------------------------------------------------------
    // Caminho de dados: um modelo de referência guarda o quadro recebido e o dado de leitura
    // ---------------------------------------------------------------
    reg [4:0]  f_n   = 5'd0;    // bits recebidos no quadro (até 24)
    reg [23:0] f_rx  = 24'd0;   // bits recebidos, o primeiro no MSB
    reg [15:0] f_rd  = 16'd0;   // dado de leitura: rdata no primeiro ciclo com 8 bits recebidos
    reg        f_rd8 = 1'b0;    // já houve esse ciclo neste quadro
    always @(posedge clk) begin
        if (rst || !cs_act) begin
            f_n <= 5'd0; f_rx <= 24'd0; f_rd8 <= 1'b0;
        end else begin
            if (sclk_rise && f_n < 5'd24) begin
                f_n  <= f_n + 5'd1;
                f_rx <= {f_rx[22:0], mosi_s[1]};
            end
            if (f_n == 5'd8 && !f_rd8) begin
                f_rd  <= rdata;
                f_rd8 <= 1'b1;
            end
        end
    end
    // bit do dado que o mestre amostra na subida de sclk que traz o bit f_n do quadro (8..23): MSB primeiro
    wire [3:0] f_idx = 4'd15 - (f_n[3:0] - 4'd8);
    always @(posedge clk) if (f_past && !$past(rst)) begin
        // escrita: acontece exatamente quando o 24º bit de um quadro com W = 1 chega, e grava o que chegou
        assert (wr_stb == ($past(cs_act) && $past(sclk_rise) && $past(f_n) == 5'd23 && f_n == 5'd24 && f_rx[23]));
        if (wr_stb) assert (addr == f_rx[22:16] && wdata == f_rx[15:0]);
    end
    always @(*) if (f_past && !rst && cs_act && sclk_rise && f_n >= 5'd8 && f_n <= 5'd23) begin
        // leitura: em cada subida de sclk dos bits 8..23, miso traz o bit certo do dado lido
        assert (f_rd8);
        assert (miso == f_rd[f_idx]);
    end

    always @(posedge clk) if (f_past) cover (wr_stb && addr == 7'd2 && wdata == 16'h00A5);
    always @(posedge clk) if (f_past) cover (cs_act && sclk_rise && f_n == 5'd23 && f_rd == 16'hA55A && !f_rx[22]);
`endif
endmodule

`default_nettype wire
