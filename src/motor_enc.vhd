library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity MotorEncController is
  generic (
    COUNTS_FOR_REV : integer := 524;
    SAMPLE_TIME    : integer := 99 -- counts to 100ms 
  );
  port (
    clk        : in std_logic; -- 100 MHz system clock
    reset      : in std_logic; -- Active-low asynchronous reset ('0')
    A          : in std_logic; -- PmodENC channel A
    cnt1       : out UNSIGNED(3 downto 0) := (others => '0');
    cnt2       : out UNSIGNED(3 downto 0) := (others => '0');
    speed      : out UNSIGNED(3 downto 0) := (others => '0');
    clock_1kHz : in std_logic
  );
end MotorEncController;

architecture Behavioral of MotorEncController is

  signal A_sync                  : std_logic_vector(1 downto 0)   := (others => '0');
  signal A_prev                  : std_logic                      := '0';
  signal A_edge                  : std_logic                      := '0';
  signal sample_timer            : integer range 0 to SAMPLE_TIME := 0;
  signal speed_reg               : UNSIGNED(3 downto 0)           := (others => '0');
  signal cnt1_reg, cnt2_reg, cnt : UNSIGNED(3 downto 0)           := (others => '0');

begin

  A_edge <= '1' when (A_sync(1) = '1' and A_prev = '0') else
    '0';

  process (clock_1kHz, clk, reset)
  begin
    if reset = '0' then
      A_sync <= (others => '0');
      A_prev <= '0';
      cnt    <= (others => '0');
    elsif rising_edge(clk) then
      A_sync <= A_sync(0) & A;
      A_prev <= A_sync(1);
      if clock_1KHz = '1' then
        if sample_timer < SAMPLE_TIME then
          sample_timer <= sample_timer + 1;
        else
          sample_timer <= 0;
          speed_reg    <= (cnt * 600) / COUNTS_FOR_REV; -- Calculate speed in RPM
          cnt          <= (others => '0');
        end if;
      end if;

      if A_edge = '1' then
        cnt <= cnt + 1;
      end if;

    end if;
  end process;

  speed <= speed_reg;

  process (speed_reg)
  begin
    if speed_reg > 9 then
      cnt1_reg <= speed_reg / 10;
      cnt2_reg <= speed_reg mod 10;
    else
      cnt1_reg <= (others => '0');
      cnt2_reg <= speed_reg;
    end if;
    cnt1 <= cnt1_reg;
    cnt2 <= cnt2_reg;
  end process;

end Behavioral;