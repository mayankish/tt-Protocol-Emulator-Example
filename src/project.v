/* Tiny programmable protocol emulator for Tiny Tapeout (IHP SG13CMOS5L)
 *
 * ui_in[0] prog_en   1 = load config (core held in reset), 0 = run
 * ui_in[1] prog_clk  config shift clock (slower than clk/4)
 * ui_in[2] prog_data config bit (prog_en=1) / tx_valid (prog_en=0)
 * ui_in[3] rx_read   1 = drive received byte on uio
 * ui_in[7:4]         protocol inputs 3..0
 * uo_out[3:0]        protocol outputs 3..0
 * uo_out[4]          waiting for TX byte
 * uo_out[5]          toggles on each received byte
 * uio[7:0]           TX byte in / RX byte out
 *
 * Instruction: [15:13] opcode, [12:8] delay, [7:0] argument
 */
`default_nettype none

module tt_um_mayankish_protoemu (
    input  wire [7:0] ui_in,
    output wire [7:0] uo_out,
    input  wire [7:0] uio_in,
    output wire [7:0] uio_out,
    output wire [7:0] uio_oe,
    input  wire       ena,
    input  wire       clk,
    input  wire       rst_n
);
  localparam SET = 3'd0, OUT = 3'd1, IN = 3'd2, WAIT = 3'd3,
             JNZ = 3'd4, LDX = 3'd5, PULL = 3'd6, MISC = 3'd7;

  // Input synchronizers
  reg [7:0] s1, s2;
  reg       pclk_d;
  always @(posedge clk) begin
    s1     <= ui_in;
    s2     <= s1;
    pclk_d <= s2[1];
  end
  wire       prog_en = s2[0];
  wire       pclk_re = s2[1] & ~pclk_d;
  wire       tx_vld  = s2[2];
  wire [3:0] pin_in  = s2[7:4];

  // Config chain: {clock divider[7:0], 16 x 16-bit instructions}
  reg [263:0] cfg;
  always @(posedge clk)
    if (prog_en && pclk_re) cfg <= {cfg[262:0], s2[2]};

  wire [7:0] div = cfg[263:256];

  reg [3:0]  pc, pins;
  reg [4:0]  dly;
  reg [7:0]  x, tx_sr, rx_sr, rx_buf, divcnt;
  reg        rx_tog;

  wire [15:0] instr = cfg[{pc, 4'b0000} +: 16];
  wire [2:0]  op    = instr[15:13];
  wire [7:0]  arg   = instr[7:0];
  wire [1:0]  sel   = arg[1:0];

  wire tick  = (divcnt == 8'd0);
  wire stall = (op == WAIT && pin_in[sel] != arg[2]) ||
               (op == PULL && !tx_vld);

  always @(posedge clk) begin
    if (!rst_n || prog_en) begin
      pc <= 0; dly <= 0; x <= 0; divcnt <= 0;
      tx_sr <= 0; rx_sr <= 0; rx_buf <= 0; rx_tog <= 0;
      pins <= 4'hF;
    end else begin
      divcnt <= tick ? div : divcnt - 8'd1;
      if (tick) begin
        if (dly != 0) begin
          dly <= dly - 5'd1;
        end else if (!stall) begin
          dly <= instr[12:8];
          pc  <= pc + 4'd1;
          case (op)
            SET:  pins <= arg[3:0];
            OUT:  begin pins[sel] <= tx_sr[0]; tx_sr <= {1'b0, tx_sr[7:1]}; end
            IN:   rx_sr <= {pin_in[sel], rx_sr[7:1]};
            WAIT: ;
            JNZ:  if (x != 0) begin x <= x - 8'd1; pc <= arg[3:0]; end
            LDX:  x <= arg;
            PULL: tx_sr <= uio_in;
            MISC: if (arg[0]) pc <= arg[7:4];                 // JMP
                  else begin rx_buf <= rx_sr; rx_tog <= ~rx_tog; end // PUSH
          endcase
        end
      end
    end
  end

  assign uo_out  = {2'b00, rx_tog, (op == PULL) && !prog_en, pins};
  assign uio_out = rx_buf;
  assign uio_oe  = {8{ui_in[3]}};

  wire _unused = &{ena, 1'b0};
endmodule
