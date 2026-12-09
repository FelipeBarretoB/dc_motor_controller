library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity ClockDivider1khz is
  generic (
    DIV_LIMIT : integer := 99_999 -- 10000 cycles at 100 MHz = 1 kHz clock output
  );
  port (
    clk     : in std_logic; -- 100 MHz system clock
    reset   : in std_logic; -- Active-low asynchronous reset ('0')
    clk_out : out std_logic -- Divided clock output
  );
end ClockDivider1khz;

architecture Behavioral of ClockDivider1khz is
  signal clk_count   : integer range 0 to DIV_LIMIT := 0;
  signal clk_out_reg : std_logic                    := '0';
begin
  process (clk, reset)
  begin
    if reset = '0' then
      clk_count   <= 0;
      clk_out_reg <= '0';
    elsif rising_edge(clk) then
      if clk_count = DIV_LIMIT then 
        clk_count   <= 0;
        clk_out_reg <= '1'; -- Toggle pulse for one clock cycle
      else
        clk_out_reg <= '0'; -- Ensure clk_out is low for the rest of the cycle
        clk_count   <= clk_count + 1;
      end if;
    end if;
  end process;

  clk_out <= clk_out_reg;

end Behavioral;
