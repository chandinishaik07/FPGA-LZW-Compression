`timescale 1ns / 1ps
module encoder(
    input clk,
    input rst,
    input start,
    input [5:0] str_len,
    input [7:0] char_in,
    output reg [5:0] char_addr,
    output reg [8:0] code_out,
    output reg code_valid,
    output [9:0] final_dict_size,
    output reg done
);

    reg clear_dict = 1'b0;
    reg search_en  = 1'b0;
    reg add_en     = 1'b0;
    reg [8:0] prefix_reg = 9'd0;
    reg [7:0] curr_char  = 8'd0;
    wire dict_found;
    wire search_done;
    wire [8:0] dict_code;

    dictionary u_dict (
        .clk(clk), .rst(rst),
        .clear_dict(clear_dict), .search_en(search_en), .add_en(add_en),
        .prefix_in(prefix_reg), .char_in(curr_char),
        .found(dict_found), .search_done(search_done),
        .code_out(dict_code), .next_code_out(final_dict_size)
    );

    localparam IDLE       = 4'd0,
               INIT       = 4'd1,
               READ_FIRST = 4'd2,
               CHECK_END  = 4'd3,
               READ_NEXT  = 4'd4,
               SEARCH     = 4'd5,
               WAIT_DICT  = 4'd6,
               DECIDE     = 4'd7,
               NEXT_CHAR  = 4'd8,
               FLUSH_LAST = 4'd9,
               FINISH     = 4'd10;

    reg [3:0] state = IDLE;

    initial begin
        char_addr = 6'd0; code_out = 9'd0; code_valid = 1'b0; done = 1'b0;
    end

    always @(posedge clk) begin
        if (rst) begin
            state      <= IDLE;
            char_addr  <= 6'd0;
            prefix_reg <= 9'd0;
            curr_char  <= 8'd0;
            code_out   <= 9'd0;
            code_valid <= 1'b0;
            done       <= 1'b0;
            clear_dict <= 1'b0;
            search_en  <= 1'b0;
            add_en     <= 1'b0;
        end else begin
            code_valid <= 1'b0;
            clear_dict <= 1'b0;
            search_en  <= 1'b0;
            add_en     <= 1'b0;

            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        clear_dict <= 1'b1;
                        char_addr  <= 6'd0;
                        state      <= INIT;
                    end
                end

                INIT: begin
                    if (str_len == 6'd0) state <= FINISH;
                    else                 state <= READ_FIRST;
                end

                READ_FIRST: begin
                    prefix_reg <= {1'b0, char_in};
                    char_addr  <= 6'd1;
                    state      <= CHECK_END;
                end

                CHECK_END: begin
                    if (char_addr >= str_len) state <= FLUSH_LAST;
                    else                      state <= READ_NEXT;
                end

                READ_NEXT: begin
                    curr_char <= char_in;
                    state     <= SEARCH;
                end

                SEARCH: begin
                    search_en <= 1'b1;
                    state     <= WAIT_DICT;
                end

                WAIT_DICT: begin
                    if (search_done) state <= DECIDE;
                end

                DECIDE: begin
                    if (dict_found) begin
                        prefix_reg <= dict_code;
                        char_addr  <= char_addr + 6'd1;
                        state      <= CHECK_END;
                    end else begin
                        code_out   <= prefix_reg;
                        code_valid <= 1'b1;
                        add_en     <= 1'b1;   // dictionary samples prefix_reg/curr_char next cycle
                        state      <= NEXT_CHAR;
                    end
                end

                NEXT_CHAR: begin
                    prefix_reg <= {1'b0, curr_char};
                    char_addr  <= char_addr + 6'd1;
                    state      <= CHECK_END;
                end

                FLUSH_LAST: begin
                    code_out   <= prefix_reg;
                    code_valid <= 1'b1;
                    state      <= FINISH;
                end

                FINISH: begin
                    done <= 1'b1;
                    if (start) begin
                        clear_dict <= 1'b1;
                        char_addr  <= 6'd0;
                        done       <= 1'b0;
                        state      <= INIT;
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule