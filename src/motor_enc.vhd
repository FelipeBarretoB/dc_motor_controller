library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity MotorEncController is
  generic (
    --COUNTS_FOR_REV : integer := 524;
    CONSTANT_SPEED : integer := 1173; -- 1173/1024 = 1.146484375 rev/s. Okay, so bit a of a problem. 
    --So, bit of a problem with the variable CONSTANT_SPEED and COUNTS_FOR_REV. Shortly, division bad. For the original COUNTS_FOR_REV we would have to do 600/524, (because we are sampling  every 100ms and we want RPMS)
    --However, that division (aparently) is very costly in VHDL. So, we are doing that division before hand which around 1.146484375 rev/s. 
    --Then we multiply by 1024 to avoid floating point numbers. So, we have 1173/1024 rev/s.
    --So when we are doing the sample, we only need to divide by 1024, which is a poSo, we are multiplying by 1173 and dividing by 1024 to get the same result.wer of 2, so it makes it easier for the FPGA to do the division.
    --If the sampling speed is no longer 100ms, then this have to be changed.

    SAMPLE_TIME : integer := 99 -- counts to 100ms 
  );
  port (
    clk        : in std_logic; -- 100 MHz system clock
    reset      : in std_logic; -- Active-low asynchronous reset ('0')
    A          : in std_logic; -- PmodENC channel A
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
  signal sample_timer       : integer range 0 to SAMPLE_TIME := 0;
  signal speed_reg          : UNSIGNED(6 downto 0)           := (others => '0');
  -- We use 7 bits, because in theory we should only be able to get a maximum of 73 pulses in 100ms.
  -- Because, if the max speed of the motor is 83rpm, we can calculate the maximum number of pulses in 100ms as follows:
  -- 83(revs)/60s * 0.1s * 524(pulses/rev) = 72.4 pulses. So, we should be able to get a maximum of 73 pulses in 100ms.
  -- So we only need 7 bits
  signal cnt : UNSIGNED(6 downto 0) := (others => '0');
begin

  A_edge <= '1' when (A_sync(1) = '1' and A_prev = '0') else
    '0';

  process (clk, reset)
  begin
    if reset = '0' then
      A_sync <= (others => '0');
      A_prev <= '0';
      cnt    <= (others => '0');
      sample_timer <= 0;
      speed_reg <= (others => '0');
    elsif rising_edge(clk) then
      A_sync <= A_sync(0) & A;
      A_prev <= A_sync(1);
      if clock_1KHz = '1' then
        if sample_timer < SAMPLE_TIME then
          sample_timer <= sample_timer + 1;
          if A_edge = '1' then
            cnt <= cnt + 1;
          end if;
        else
          sample_timer <= 0;
          if A_edge = '1' then
            speed_reg <= to_unsigned(((to_integer(cnt) + 1) * CONSTANT_SPEED) / 1024, 7);
          else
            speed_reg <= to_unsigned((to_integer(cnt) * CONSTANT_SPEED) / 1024, 7);
          end if;
          cnt <= (others => '0');
        end if;
      else
        if A_edge = '1' then
          cnt <= cnt + 1;
        end if;
      end if;

    end if;
  end process;

  speed <= speed_reg;

  process (speed_reg)
  begin
    if speed_reg > 9 then
      cnt1 <= resize(speed_reg / 10, 4);
      cnt2 <= resize(speed_reg mod 10, 4);
    else
      cnt1 <= (others => '0');
      cnt2 <= resize(speed_reg, 4);
    end if;
  end process;

end Behavioral;