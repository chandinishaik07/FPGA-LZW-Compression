`timescale 1ns / 1ps

module basys3_lzw_top #(
    parameter [27:0] STEP_MAX   = 28'd150_000_000, // 1.5 s per item @100 MHz
    parameter [27:0] BLANK_TIME = 28'd130_000_000  // last 0.2 s of each item is blank (blink gap)
)(
    input clk,             // 100MHz (W5)
    input [15:0] sw,       // sw[15]=Mode (0:Enc, 1:Dec), sw[14]=Reset, sw[8:0]=Decoder code
    output reg [15:0] led, // LD15=Enc done, LD14=Dec ready, LD13:LD10=code count, LD9:LD0=dict size
    output reg [6:0] seg,
    output reg [3:0] an
);

    // ------------------------------------------------------------------
    // 1. Input synchronizers (switches are asynchronous to clk)
    // ------------------------------------------------------------------
    reg [1:0] rst_sync  = 2'b00;
    reg [1:0] mode_sync = 2'b00;
    reg [8:0] code_s1 = 9'd0, code_s2 = 9'd0;

    always @(posedge clk) begin
        rst_sync  <= {rst_sync[0],  sw[14]};
        mode_sync <= {mode_sync[0], sw[15]};
        code_s1   <= sw[8:0];
        code_s2   <= code_s1;
    end

    wire       rst_sw   = rst_sync[1];
    wire       mode_dec = mode_sync[1];   // 0 = encoder mode, 1 = decoder mode
    wire [8:0] sw_code  = code_s2;

    // Automatic one-cycle start pulse after power-up / after reset switch is released
    reg auto_started = 1'b0;
    wire start_pulse = (!rst_sw && !auto_started);
    always @(posedge clk) begin
        if (rst_sw) auto_started <= 1'b0;
        else        auto_started <= 1'b1;
    end

    // ------------------------------------------------------------------
    // 2. TEST STRING ROM (up to 32 characters, index 0..31)
    //    Change the characters and STRING_LENGTH to test another string.
    // ------------------------------------------------------------------
    localparam [5:0] STRING_LENGTH = 6'd13;   // 1..32
    wire [5:0] enc_char_addr;
    reg  [7:0] rom_char;

    always @(*) begin
        case (enc_char_addr)
            6'd0:  rom_char = "T";
            6'd1:  rom_char = "O";
            6'd2:  rom_char = "B";
            6'd3:  rom_char = "E";
            6'd4:  rom_char = "O";
            6'd5:  rom_char = "R";
            6'd6:  rom_char = "N";
            6'd7:  rom_char = "O";
            6'd8:  rom_char = "T";
            6'd9:  rom_char = "T";
            6'd10: rom_char = "O";
            6'd11: rom_char = "B";
            6'd12: rom_char = "E";
            default: rom_char = 8'h00;   // 13..31 unused
        endcase
    end

    // ------------------------------------------------------------------
    // 3. Encoder + compressed code buffer
    // ------------------------------------------------------------------
    wire [8:0] enc_code_out;
    wire       enc_code_valid;
    wire [9:0] final_dict_size;
    wire       enc_done;

    (* ram_style = "distributed" *) reg [8:0] encoded_buffer [0:31];
    reg [5:0] encoded_count = 6'd0;

    encoder u_encoder (
        .clk(clk), .rst(rst_sw), .start(start_pulse),
        .str_len(STRING_LENGTH), .char_in(rom_char), .char_addr(enc_char_addr),
        .code_out(enc_code_out), .code_valid(enc_code_valid),
        .final_dict_size(final_dict_size), .done(enc_done)
    );

    always @(posedge clk) begin
        if (enc_code_valid)
            encoded_buffer[encoded_count[4:0]] <= enc_code_out;
    end

    always @(posedge clk) begin
        if (rst_sw || start_pulse)
            encoded_count <= 6'd0;
        else if (enc_code_valid)
            encoded_count <= encoded_count + 6'd1;
    end

    // ------------------------------------------------------------------
    // 4. Continuous 1.5 s item timer with 0.2 s blank gap (no manual stepping)
    // ------------------------------------------------------------------
    reg [27:0] step_timer   = 28'd0;
    reg [4:0]  enc_auto_idx = 5'd0;
    reg [8:0]  prev_sw_code = 9'd0;
    wire       sw_code_changed = (sw_code != prev_sw_code);
    wire       step_tick   = (step_timer == STEP_MAX - 28'd1) && enc_done && !sw_code_changed;
    wire       blink_blank = (step_timer >= BLANK_TIME);

    always @(posedge clk) begin
        if (rst_sw || start_pulse) begin
            step_timer   <= 28'd0;
            enc_auto_idx <= 5'd0;
            prev_sw_code <= sw_code;
        end else begin
            prev_sw_code <= sw_code;
            if (sw_code_changed && mode_dec) begin
                step_timer <= 28'd0;               // restart blink when user changes switches
            end else if (enc_done) begin
                if (step_timer >= STEP_MAX - 28'd1) begin
                    step_timer <= 28'd0;
                    if ({1'b0, enc_auto_idx} + 6'd1 >= encoded_count)
                        enc_auto_idx <= 5'd0;
                    else
                        enc_auto_idx <= enc_auto_idx + 5'd1;
                end else begin
                    step_timer <= step_timer + 28'd1;
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // 5. Decoder
    // ------------------------------------------------------------------
    reg enc_done_d1 = 1'b0;
    always @(posedge clk) enc_done_d1 <= enc_done;
    wire start_decoder_pulse = (enc_done && !enc_done_d1);

    wire [5:0] dec_code_addr;
    wire [8:0] dec_code_in = encoded_buffer[dec_code_addr[4:0]];
    wire [7:0] dec_char_out;
    wire       dec_char_valid;
    wire       dec_done;

    decoder u_decoder (
        .clk(clk), .rst(rst_sw), .start(start_decoder_pulse),
        .num_codes(encoded_count), .code_in(dec_code_in),
        .lookup_code(sw_code), .step_tick(step_tick),
        .code_addr(dec_code_addr), .char_out(dec_char_out),
        .char_valid(dec_char_valid), .done(dec_done)
    );

    // ------------------------------------------------------------------
    // 6. LEDs: LD9:LD0 = dictionary size, LD13:LD10 = number of output codes
    // ------------------------------------------------------------------
    always @(*) begin
        led[9:0]   = final_dict_size[9:0];
        led[13:10] = encoded_count[3:0];
        led[14]    = mode_dec && dec_done;
        led[15]    = !mode_dec && enc_done;
    end

    // ------------------------------------------------------------------
    // 7. Binary -> decimal for the code currently shown by the encoder
    // ------------------------------------------------------------------
    wire [8:0] selected_enc_code = encoded_buffer[enc_auto_idx];

    reg [3:0] dec_hundreds = 4'd0, dec_tens = 4'd0, dec_ones = 4'd0;
    always @(posedge clk) begin
        dec_hundreds <= (selected_enc_code / 9'd100) % 9'd10;
        dec_tens     <= (selected_enc_code / 9'd10)  % 9'd10;
        dec_ones     <=  selected_enc_code % 9'd10;
    end

    // ------------------------------------------------------------------
    // 8. 7-segment multiplexer
    // ------------------------------------------------------------------
    reg [19:0] refresh_cnt = 20'd0;
    always @(posedge clk) refresh_cnt <= refresh_cnt + 20'd1;
    wire [1:0] digit_sel = refresh_cnt[19:18];

    // Letters a 7-segment cannot draw are shown as 2-digit numbers:
    // M(47) W(57) K(67) V(77) X(87) Z(97)
    reg       is_special_num;
    reg [3:0] special_tens;
    reg [3:0] bcd_digit;
    reg [6:0] num_seg;
    reg [6:0] ascii_seg;
    reg       enc_digit_blank;

    always @(*) begin
        is_special_num = 1'b1;
        special_tens   = 4'd0;
        case (dec_char_out)
            "M", "m": special_tens = 4'd4;
            "W", "w": special_tens = 4'd5;
            "K", "k": special_tens = 4'd6;
            "V", "v": special_tens = 4'd7;
            "X", "x": special_tens = 4'd8;
            "Z", "z": special_tens = 4'd9;
            default:  is_special_num = 1'b0;
        endcase
    end

    always @(*) begin
        if (!mode_dec) begin
            case (digit_sel)
                2'b00: bcd_digit = dec_ones;
                2'b01: bcd_digit = dec_tens;
                2'b10: bcd_digit = dec_hundreds;
                default: bcd_digit = 4'd0;
            endcase
        end else begin
            case (digit_sel)
                2'b00: bcd_digit = 4'd7;
                2'b01: bcd_digit = special_tens;
                default: bcd_digit = 4'd0;
            endcase
        end
    end

    // Encoder mode: suppress leading zeros (84 shows as "  84", not "0084")
    always @(*) begin
        case (digit_sel)
            2'b00:   enc_digit_blank = 1'b0;
            2'b01:   enc_digit_blank = (dec_hundreds == 4'd0) && (dec_tens == 4'd0);
            2'b10:   enc_digit_blank = (dec_hundreds == 4'd0);
            default: enc_digit_blank = 1'b1;
        endcase
    end

    always @(*) begin
        case (bcd_digit)
            4'd0: num_seg = 7'b1000000;
            4'd1: num_seg = 7'b1111001;
            4'd2: num_seg = 7'b0100100;
            4'd3: num_seg = 7'b0110000;
            4'd4: num_seg = 7'b0011001;
            4'd5: num_seg = 7'b0010010;
            4'd6: num_seg = 7'b0000010;
            4'd7: num_seg = 7'b1111000;
            4'd8: num_seg = 7'b0000000;
            4'd9: num_seg = 7'b0010000;
            default: num_seg = 7'b1111111;
        endcase
    end

    always @(*) begin
        case (dec_char_out)
            "A", "a": ascii_seg = 7'b0001000;
            "B", "b": ascii_seg = 7'b0000011;
            "C", "c": ascii_seg = 7'b1000110;
            "D", "d": ascii_seg = 7'b0100001;
            "E", "e": ascii_seg = 7'b0000110;
            "F", "f": ascii_seg = 7'b0001110;
            "G", "g": ascii_seg = 7'b0010000;
            "H", "h": ascii_seg = 7'b0001001;
            "I", "i": ascii_seg = 7'b1111001;
            "J", "j": ascii_seg = 7'b1100001;
            "L", "l": ascii_seg = 7'b1000111;
            "N", "n": ascii_seg = 7'b0101011;
            "O", "o": ascii_seg = 7'b1000000;
            "P", "p": ascii_seg = 7'b0001100;
            "Q", "q": ascii_seg = 7'b0011000;
            "R", "r": ascii_seg = 7'b0101111;
            "S", "s": ascii_seg = 7'b0010010;
            "T", "t": ascii_seg = 7'b0000111;
            "U", "u": ascii_seg = 7'b1000001;
            "Y", "y": ascii_seg = 7'b0010001;
            "0": ascii_seg = 7'b1000000;
            "1": ascii_seg = 7'b1111001;
            "2": ascii_seg = 7'b0100100;
            "3": ascii_seg = 7'b0110000;
            "4": ascii_seg = 7'b0011001;
            "5": ascii_seg = 7'b0010010;
            "6": ascii_seg = 7'b0000010;
            "7": ascii_seg = 7'b1111000;
            "8": ascii_seg = 7'b0000000;
            "9": ascii_seg = 7'b0010000;
            " ":      ascii_seg = 7'b1111111;
            default:  ascii_seg = 7'b0111111;   // '-'
        endcase
    end

    always @(*) begin
        an  = 4'b1111;
        seg = 7'b1111111;
        if (blink_blank) begin
            an  = 4'b1111;                      // blink gap between items
            seg = 7'b1111111;
        end else if (!mode_dec) begin
            // ENCODER: continuously cycling decimal codes
            seg = num_seg;
            if (!enc_digit_blank) begin
                case (digit_sel)
                    2'b00: an = 4'b1110;
                    2'b01: an = 4'b1101;
                    2'b10: an = 4'b1011;
                    default: an = 4'b1111;
                endcase
            end
        end else begin
            // DECODER: character(s) for the code on SW8:SW0
            if (!dec_char_valid) begin
                an  = 4'b1110;
                seg = 7'b0111111;               // '-' = code not in dictionary
            end else if (is_special_num) begin
                seg = num_seg;
                case (digit_sel)
                    2'b00:   an = 4'b1110;
                    2'b01:   an = 4'b1101;
                    default: an = 4'b1111;
                endcase
            end else begin
                an  = 4'b1110;
                seg = ascii_seg;
            end
        end
    end

endmodule