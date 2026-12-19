library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;
entity DisplayController is
  port (
    clk           : in std_logic; -- 100 MHz system clock
    reset         : in std_logic; -- Active-low asynchronous reset ('0')
    cnt1          : in UNSIGNED(3 downto 0) := (others => '0');
    cnt2          : in UNSIGNED(3 downto 0) := (others => '0');
    cnt1_motor    : in UNSIGNED(3 downto 0) := (others => '0');
    cnt2_motor    : in UNSIGNED(3 downto 0) := (others => '0');
    positiveValue : in std_logic;
    currentdir    : in std_logic;
    clock_1kHz    : in std_logic;
    AN            : out std_logic_vector (7 downto 0); -- 7-segment anodes (active-low)
    seg           : out std_logic_vector (7 downto 0) -- 7-segment cathodes + DP (active-low)
  );
end DisplayController;

architecture Behavioral of DisplayController is

  -- Internal 7-segment decoded patterns
  signal seg1, seg2, seg3, seg5, seg6, seg7 : std_logic_vector(7 downto 0) := (others => '1');

  -- Clock divider signals for display multiplexing
  signal clk_sel : UNSIGNED(2 downto 0) := (others => '0');

begin

  -- Combinational 7-segment decoder for units (cnt1_reg) for the rotary encoder
  process (cnt1)
  begin
    case cnt1 is
      when "0000" => seg1 <= "11000000"; -- 0
      when "0001" => seg1 <= "11111001"; -- 1
      when "0010" => seg1 <= "10100100"; -- 2
      when "0011" => seg1 <= "10110000"; -- 3
      when "0100" => seg1 <= "10011001"; -- 4
      when "0101" => seg1 <= "10010010"; -- 5
      when "0110" => seg1 <= "10000010"; -- 6
      when "0111" => seg1 <= "11111000"; -- 7
      when "1000" => seg1 <= "10000000"; -- 8
      when "1001" => seg1 <= "10010000"; -- 9
      when others => seg1 <= "11111111"; -- off
    end case;
  end process;

  -- Combinational 7-segment decoder for tens (cnt2_reg) for the rotary encoder
  process (cnt2)
  begin
    case cnt2 is
      when "0000" => seg2 <= "11000000"; -- 0
      when "0001" => seg2 <= "11111001"; -- 1
      when "0010" => seg2 <= "10100100"; -- 2
      when "0011" => seg2 <= "10110000"; -- 3
      when "0100" => seg2 <= "10011001"; -- 4
      when "0101" => seg2 <= "10010010"; -- 5
      when "0110" => seg2 <= "10000010"; -- 6
      when "0111" => seg2 <= "11111000"; -- 7
      when "1000" => seg2 <= "10000000"; -- 8
      when "1001" => seg2 <= "10010000"; -- 9
      when others => seg2 <= "11111111"; -- off
    end case;
  end process;

  -- Combinational 7-segment decoder for units (cnt1_reg_motor) for the motor encoder
  process (cnt1_motor)
  begin
    case cnt1_motor is
      when "0000" => seg5 <= "11000000"; -- 0
      when "0001" => seg5 <= "11111001"; -- 1
      when "0010" => seg5 <= "10100100"; -- 2
      when "0011" => seg5 <= "10110000"; -- 3
      when "0100" => seg5 <= "10011001"; -- 4
      when "0101" => seg5 <= "10010010"; -- 5
      when "0110" => seg5 <= "10000010"; -- 6
      when "0111" => seg5 <= "11111000"; -- 7
      when "1000" => seg5 <= "10000000"; -- 8
      when "1001" => seg5 <= "10010000"; -- 9
      when others => seg5 <= "11111111"; -- off
    end case;
  end process;

  -- Combinational 7-segment decoder for tens (cnt2_reg_motor) for the motor encoder
  process (cnt2_motor)
  begin
    case cnt2_motor is
      when "0000" => seg6 <= "11000000"; -- 0
      when "0001" => seg6 <= "11111001"; -- 1
      when "0010" => seg6 <= "10100100"; -- 2
      when "0011" => seg6 <= "10110000"; -- 3
      when "0100" => seg6 <= "10011001"; -- 4
      when "0101" => seg6 <= "10010010"; -- 5
      when "0110" => seg6 <= "10000010"; -- 6
      when "0111" => seg6 <= "11111000"; -- 7
      when "1000" => seg6 <= "10000000"; -- 8
      when "1001" => seg6 <= "10010000"; -- 9
      when others => seg6 <= "11111111"; -- off
    end case;
  end process;

  process (positiveValue)
  begin
    if positiveValue /= '1' then
      seg3 <= "10111111";
    else
      seg3 <= "11111111";
    end if;
  end process;

  process (currentdir)
  begin
    if currentdir /= '1' then
      seg7 <= "10111111";
    else
      seg7 <= "11111111";
    end if;
  end process;

  -- Clock divider for 7-segment display multiplexing (~1 kHz)
  process (clk, reset)
  begin
    if reset = '0' then
      clk_sel <= (others => '0');
    elsif rising_edge(clk) then
      if clock_1kHz = '1' then
        clk_sel <= clk_sel + 1; -- We use overflow to wrap around the counter
      end if;
    end if;
  end process;

  -- Display multiplexer (switches active digit and segment data)
  process (clk_sel, seg1, seg2, seg3, seg5, seg6, seg7)
  begin
    case clk_sel is
      when "000" =>
        seg <= seg1; -- Output units digit to segments
        AN  <= "11111110"; -- Enable rightmost display (AN0)
      when "001" =>
        seg <= seg2; -- Output tens digit to segments
        AN  <= "11111101"; -- Enable second display (AN1)
      when "010" =>
        seg <= seg3;
        AN  <= "11111011";
      when "011" =>
        seg <= "10000110";
        AN  <= "11110111";
      when "100" =>
        seg <= seg5; -- Output units digit to segments
        AN  <= "11101111"; -- Enable rightmost display (AN0)
      when "101" =>
        seg <= seg6; -- Output tens digit to segments
        AN  <= "11011111"; -- Enable second display (AN1)
      when "110" =>
        seg <= seg7;
        AN  <= "10111111";
      when "111" =>
        seg <= "10101111";
        AN  <= "01111111";
      when others    =>
        seg <= (others => '1');
        AN  <= (others => '1');
    end case;
  end process;
end Behavioral;