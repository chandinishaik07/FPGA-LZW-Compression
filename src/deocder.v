`timescale 1ns / 1ps
module decoder(
    input clk,
    input rst,
    input start,
    input [5:0] num_codes,
    input [8:0] code_in,          // compressed code stream (dictionary build)
    input [8:0] lookup_code,      // SW8:SW0 (already synchronized)
    input       step_tick,        // pulse to step through multi-character outputs
    output reg [5:0] code_addr,
    output reg [7:0] char_out,
    output reg       char_valid,
    output reg       done
);

    (* ram_style = "distributed" *) reg [8:0] dec_prefix  [0:255];
    (* ram_style = "distributed" *) reg [7:0] dec_char    [0:255];
    (* ram_style = "distributed" *) reg [7:0] decode_stack[0:31];

    reg [9:0] next_dict_code = 10'd256;
    reg [4:0] stack_top = 5'd0;
    reg [4:0] play_ptr  = 5'd0;

    reg [8:0] old_code  = 9'd0;
    reg [8:0] curr_code = 9'd0;
    reg [8:0] temp_code = 9'd0;
    reg [7:0] first_char = 8'd0;
    reg [8:0] latched_lookup = 9'h1FF;

    localparam IDLE         = 4'd0,
               READ_FIRST   = 4'd1,
               CHECK_END    = 4'd2,
               READ_NEXT    = 4'd3,
               TRACE_STREAM = 4'd4,
               ADD_ENTRY    = 4'd5,
               LOOKUP_INIT  = 4'd6,
               LOOKUP_TRACE = 4'd7,
               LOOKUP_PLAY  = 4'd8;

    reg [3:0] state = IDLE;

    initial begin
        code_addr = 6'd0; char_out = 8'd0; char_valid = 1'b0; done = 1'b0;
    end

    // asynchronous reads (index = code - 256 = low 8 bits)
    wire [8:0] rd_prefix = dec_prefix[temp_code[7:0]];
    wire [7:0] rd_char   = dec_char  [temp_code[7:0]];

    // memory write ports (no reset -> clean LUTRAM)
    wire dict_we  = (state == ADD_ENTRY) && (next_dict_code < 10'd512);
    wire stack_we = (state == LOOKUP_TRACE);
    always @(posedge clk) begin
        if (dict_we) begin
            dec_prefix[next_dict_code[7:0]] <= old_code;
            dec_char  [next_dict_code[7:0]] <= first_char;
        end
        if (stack_we)
            decode_stack[stack_top] <= (temp_code >= 9'd256) ? rd_char : temp_code[7:0];
    end

    always @(posedge clk) begin
        if (rst) begin
            state          <= IDLE;
            code_addr      <= 6'd0;
            char_out       <= 8'd0;
            char_valid     <= 1'b0;
            done           <= 1'b0;
            next_dict_code <= 10'd256;
            stack_top      <= 5'd0;
            play_ptr       <= 5'd0;
            old_code       <= 9'd0;
            curr_code      <= 9'd0;
            temp_code      <= 9'd0;
            first_char     <= 8'd0;
            latched_lookup <= 9'h1FF;
        end else begin
            case (state)
                // ---------- PHASE 1: rebuild dictionary from compressed stream ----------
                IDLE: begin
                    done       <= 1'b0;
                    char_valid <= 1'b0;
                    if (start) begin
                        next_dict_code <= 10'd256;
                        code_addr      <= 6'd0;
                        if (num_codes == 6'd0) state <= LOOKUP_INIT;
                        else                   state <= READ_FIRST;
                    end
                end

                READ_FIRST: begin
                    old_code   <= code_in;
                    first_char <= code_in[7:0];
                    code_addr  <= 6'd1;
                    state      <= CHECK_END;
                end

                CHECK_END: begin
                    if (code_addr >= num_codes) begin
                        done  <= 1'b1;
                        state <= LOOKUP_INIT;
                    end else
                        state <= READ_NEXT;
                end

                READ_NEXT: begin
                    curr_code <= code_in;
                    if ({1'b0, code_in} >= next_dict_code) temp_code <= old_code; // KwKwK case
                    else                                   temp_code <= code_in;
                    state <= TRACE_STREAM;
                end

                TRACE_STREAM: begin
                    if (temp_code >= 9'd256)
                        temp_code <= rd_prefix;
                    else begin
                        first_char <= temp_code[7:0];
                        state      <= ADD_ENTRY;
                    end
                end

                ADD_ENTRY: begin
                    if (next_dict_code < 10'd512)
                        next_dict_code <= next_dict_code + 10'd1;
                    old_code  <= curr_code;
                    code_addr <= code_addr + 6'd1;
                    state     <= CHECK_END;
                end

                // ---------- PHASE 2: interactive lookup from switches ----------
                LOOKUP_INIT: begin
                    done           <= 1'b1;
                    latched_lookup <= lookup_code;
                    stack_top      <= 5'd0;
                    if ((lookup_code == 9'd0) || ({1'b0, lookup_code} >= next_dict_code)) begin
                        char_valid <= 1'b0;
                        char_out   <= 8'd0;
                        state      <= LOOKUP_PLAY;
                    end else begin
                        char_valid <= 1'b1;
                        temp_code  <= lookup_code;
                        state      <= LOOKUP_TRACE;
                    end
                end

                LOOKUP_TRACE: begin
                    // stack holds string in reverse; stack_we writes decode_stack[stack_top]
                    if (temp_code >= 9'd256) begin
                        stack_top <= stack_top + 5'd1;
                        temp_code <= rd_prefix;
                    end else begin
                        play_ptr <= stack_top;          // index of FIRST character
                        char_out <= temp_code[7:0];
                        state    <= LOOKUP_PLAY;
                    end
                end

                LOOKUP_PLAY: begin
                    if (start) begin
                        state <= IDLE;
                    end else if (lookup_code != latched_lookup) begin
                        state <= LOOKUP_INIT;
                    end else if (char_valid && step_tick) begin
                        if (play_ptr == 5'd0) begin
                            play_ptr <= stack_top;
                            char_out <= decode_stack[stack_top];
                        end else begin
                            play_ptr <= play_ptr - 5'd1;
                            char_out <= decode_stack[play_ptr - 5'd1];
                        end
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

endmodule