library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity MotorEncController is
  generic (
    --At first, we tried with 524 A rising edges = 1rev, however, this proved to unprecise. We couldn't represent some values, like 15rpm, the rpms jumped from 14 to 16
    --Because of this, we need to use both the A and B signals, so we have more signals to count and make the rpm calculation more precise
    --We will try now by using both the rising and falling edges of A and B, giving us a count of 2096
    CONSTANT_SPEED : integer := 586; -- 293/1024 = 0.286 rev/s. 
    --So, bit of a problem with the variable CONSTANT_SPEED and COUNTS_FOR_REV. Shortly, division bad. For the original COUNTS_FOR_REV we would have to do 1200/2096, (because we are sampling  every 50ms and we want RPMS)
    --However, that division (aparently) is very costly in VHDL. So, we are doing that division before hand which around 0.57 rev/s. 
    --Then we multiply by 1024 to avoid floating point numbers. So, we have 586/1024 rev/s.
    --So when we are doing the sample, we only need to divide by 1024, which is a power of 2, so it is easier to do in VHDL.
    --If the sampling speed is no longer 100ms, then this have to be changed.

    SAMPLE_TIME : integer := 49 -- counts to 100ms 
  );
  port (
    clk        : in std_logic; -- 100 MHz system clock
    reset      : in std_logic; -- Active-low asynchronous reset ('0')
    A          : in std_logic; -- motor channel A
    B          : in std_logic; -- motor channel B
    cnt1       : out UNSIGNED(3 downto 0) := (others => '0');
    cnt2       : out UNSIGNED(3 downto 0) := (others => '0');
    speed      : out UNSIGNED(6 downto 0) := (others => '0');
    clock_1kHz : in std_logic
  );
end MotorEncController;

architecture Behavioral of MotorEncController is

  signal A_sync             : std_logic_vector(1 downto 0)   := (others => '0');
  signal A_prev             : std_logic                      := '0';
  signal A_edge             : std_logic                      := '0';
  
  signal B_sync             : std_logic_vector(1 downto 0)   := (others => '0');
  signal B_prev             : std_logic                      := '0';
  signal B_edge             : std_logic                      := '0';
  
  signal sample_timer       : integer range 0 to SAMPLE_TIME := 0;
  signal speed_reg          : UNSIGNED(6 downto 0)           := (others => '0');
  -- We use 7 bits, because in theory we should only be able to get a maximum of 83 pulses in 100ms.
  -- Because, if the max speed of the motor is 83rpm, we can calculate the maximum number of pulses in 100ms as follows:
  -- 83(revs)/60s * 0.05s * 2096(pulses/rev) = 72.4 pulses. So, we should be able to get a maximum of 83 pulses in 50ms.
  -- So we only need 7 bits
  
begin

  A_edge <= '1' when (A_sync(1) /= A_prev) else '0';
    
  B_edge <= '1' when (B_sync(1) /= B_prev) else '0';
  -- As we are now using both falling and rising edges, we can use the code above
  -- In this case, we sample at each clk rising edge to get *_prev and *_sync, then we check if
  -- they are different, if they're different, we now some edge happened and we have to count it
  -- If they're the same, no edge has happened so we do not count

  process (clk, reset)
    variable cnt    :integer range 0 to 511 := 0; -- we use a variable, as variables do instantly change (unlike signals)
    -- We want it instantly change as there're many chances for it to change and we want to make sure speed calculation 
    -- use the most upto date data
  begin
    if reset = '0' then
      A_sync <= (others => '0');
      A_prev <= '0';
      B_sync <= (others => '0');
      B_prev <= '0';
      cnt    := 0;
      sample_timer <= 0;
      speed_reg <= (others => '0');
    elsif rising_edge(clk) then
      A_sync <= A_sync(0) & A;
      A_prev <= A_sync(1);
      B_sync <= B_sync(0) & B;
      B_prev <= B_sync(1);
      if A_edge = '1' then
        cnt := cnt + 1;
      end if;
      if B_edge = '1' then
        cnt := cnt +1;
      end if;
      if clock_1KHz = '1' then
        if sample_timer < SAMPLE_TIME then
          sample_timer <= sample_timer + 1;
        else
          sample_timer <= 0;
          speed_reg <= to_unsigned((cnt * CONSTANT_SPEED) / 1024, 7);
          cnt := 0;
        end if;
      end if;

    end if;
  end process;

  speed <= speed_reg;

  process (speed_reg)
  begin
    if speed_reg > 9 then
      cnt2 <= resize(speed_reg / 10, 4);
      cnt1 <= resize(speed_reg mod 10, 4);
    else
      cnt2 <= (others => '0');
      cnt1 <= resize(speed_reg, 4);
    end if;
  end process;

end Behavioral;