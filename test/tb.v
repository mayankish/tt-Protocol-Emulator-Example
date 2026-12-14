`timescale 1ns/1ps
module tb;
  reg clk = 0, rst_n = 0;
  reg [7:0] ui = 0, uio = 8'hA5;
  wire [7:0] uo, uio_out, uio_oe;
  always #10 clk = ~clk;  // 50 MHz

  tt_um_mayankish_protoemu dut (.ui_in(ui), .uo_out(uo), .uio_in(uio),
    .uio_out(uio_out), .uio_oe(uio_oe), .ena(1'b1), .clk(clk), .rst_n(rst_n));

  reg [15:0] prog [0:15];
  integer i;
  reg [7:0] got;

  task send(input b);
    begin
      ui[2] = b; repeat (4) @(posedge clk);
      ui[1] = 1; repeat (4) @(posedge clk);
      ui[1] = 0; repeat (4) @(posedge clk);
    end
  endtask

  initial begin
    // UART TX, 8N1, 115200 baud
    for (i = 0; i < 16; i = i + 1) prog[i] = 16'hE001; // JMP 0
    prog[0] = 16'hC000; // PULL
    prog[1] = 16'hA007; // LDX 7
    prog[2] = 16'h0D0E; // SET TX=0 (start)
    prog[3] = 16'h2C00; // OUT TX
    prog[4] = 16'h8003; // JNZ 3
    prog[5] = 16'h0D0F; // SET TX=1 (stop)

    ui[0] = 1;
    repeat (5) @(posedge clk); rst_n = 1;
    for (i = 7; i >= 0; i = i - 1) send((8'd30 >> i) & 1'b1); // divider
    for (i = 255; i >= 0; i = i - 1) send(prog[i/16][i%16]);
    ui[2] = 0; ui[0] = 0;
    repeat (20) @(posedge clk);
    ui[2] = 1; // tx_valid

    @(negedge uo[0]);
    ui[2] = 0;
    #(8680*1.5);
    for (i = 0; i < 8; i = i + 1) begin got[i] = uo[0]; #8680; end
    if (got === 8'hA5 && uo[0] === 1'b1) $display("PASS: received %h", got);
    else $display("FAIL: received %h", got);
    $finish;
  end
  initial begin #2000000; $display("FAIL: timeout"); $finish; end
endmodule
