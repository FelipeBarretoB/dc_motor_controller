library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity OverCurrent is
  generic (
    OC_LIMIT   : unsigned(11 downto 0) := to_unsigned(3370, 12);
    OC_TIME_MS : integer := 49
  );
  port (
    clk        : in std_logic;
    clk_1kHz   : in std_logic;
    reset      : in std_logic;
    current    : in unsigned(11 downto 0) := (others => '0');
    overcurrent: out std_logic
  );
end OverCurrent;

architecture Behavioral of OverCurrent is

  signal oc_raw : std_logic := '0';
  signal oc_cnt : integer range 0 to OC_TIME_MS := 0;
  signal oc_fault     : std_logic := '0';

begin 
  oc_raw <= '1' when current > OC_LIMIT else '0';
  overcurrent <= oc_fault;

  process (clk, reset)
  begin
    if reset = '0' then
      oc_cnt <= 0;
      oc_fault <= '0';
    elsif rising_edge(clk) then
      if clk_1kHz = '1' then
        if oc_raw = '1' then
          if oc_cnt < OC_TIME_MS then
            oc_cnt <= oc_cnt + 1;
          else
            oc_fault <= '1';
          end if;
        else
          oc_cnt <= 0;
          -- oc_fault <= '0';
        end if;
      end if;
    end if;
  end process;

end Behavioral;