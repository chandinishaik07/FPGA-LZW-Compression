`timescale 1ns / 1ps
// Encoder dictionary: codes 256..511 (256 entries). Codes 0..255 are implicit single characters.
module dictionary(
    input clk,
    input rst,
    input clear_dict,
    input search_en,
    input add_en,
    input [8:0] prefix_in,
    input [7:0] char_in,
    output reg found,
    output reg search_done,
    output reg [8:0] code_out,
    output reg [9:0] next_code_out      // 256 + number of learned patterns
);

    (* ram_style = "distributed" *) reg [8:0] dict_prefix [0:255];
    (* ram_style = "distributed" *) reg [7:0] dict_char   [0:255];

    reg [7:0] scan_idx;
    reg       searching;

    initial begin
        next_code_out = 10'd256; found = 1'b0; search_done = 1'b0;
        code_out = 9'd0; scan_idx = 8'd0; searching = 1'b0;
    end

    wire [9:0] num_entries = next_code_out - 10'd256;
    wire       add_ok      = add_en && (next_code_out < 10'd512);

    // Pure memory write port (clean LUTRAM inference, no reset)
    always @(posedge clk) begin
        if (add_ok) begin
            dict_prefix[next_code_out[7:0]] <= prefix_in;
            dict_char  [next_code_out[7:0]] <= char_in;
        end
    end

    always @(posedge clk) begin
        if (rst || clear_dict) begin
            next_code_out <= 10'd256;
            found         <= 1'b0;
            search_done   <= 1'b0;
            code_out      <= 9'd0;
            scan_idx      <= 8'd0;
            searching     <= 1'b0;
        end else begin
            search_done <= 1'b0;

            if (search_en) begin
                if (num_entries == 10'd0) begin
                    found       <= 1'b0;
                    search_done <= 1'b1;
                    searching   <= 1'b0;
                end else begin
                    scan_idx  <= 8'd0;
                    searching <= 1'b1;
                end
            end else if (searching) begin
                if ((dict_prefix[scan_idx] == prefix_in) && (dict_char[scan_idx] == char_in)) begin
                    found       <= 1'b1;
                    code_out    <= 9'd256 + {1'b0, scan_idx};
                    search_done <= 1'b1;
                    searching   <= 1'b0;
                end else if ({2'b00, scan_idx} + 10'd1 >= num_entries) begin
                    found       <= 1'b0;
                    search_done <= 1'b1;
                    searching   <= 1'b0;
                end else begin
                    scan_idx <= scan_idx + 8'd1;
                end
            end

            if (add_ok)
                next_code_out <= next_code_out + 10'd1;
        end
    end

endmodule