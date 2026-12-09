module adc_history (
    input          clk,
    input          rst_n,
    input  [383:0] adc_in,
    output [449:0] data_window
);

reg [383:0] current_data;
reg [65:0]  history_data;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        current_data <= 384'd0;
        history_data <= 66'd0;
    end
    else begin
        current_data <= adc_in;
        history_data <= current_data[383:318];
    end
end

assign data_window = {current_data, history_data};

endmodule
