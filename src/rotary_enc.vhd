library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity RotaryEncController is
  generic (
    -- For Testbench simulation, override this value to 5
    DEBOUNCE_LIMIT : integer := 25_000
  );
  port (
    clk           : in std_logic; -- 100 MHz system clock
    reset         : in std_logic; -- Active-low asynchronous reset ('0')
    A             : in std_logic; -- PmodENC channel A
    B             : in std_logic; -- PmodENC channel B
    cnt1          : out UNSIGNED(3 downto 0) := (others => '0');
    cnt2          : out UNSIGNED(3 downto 0) := (others => '0');
    cnt_sum       : out UNSIGNED(6 downto 0) := (others => '0'); -- Wanted speed of the motor, which is the sum of cnt1 and cnt2. This is used to control the speed of the motor. Not signed
    --cnt_dir       : out SIGNED(8 downto 0)   := (others => '0'); -- Wanted speed of the motor, signed, to determine the direction.
    positiveValue : out std_logic
  );
end RotaryEncController;

architecture Behavioral of RotaryEncController is
  -- 2-FF synchronizers to prevent metastability on asynchronous Pmod inputs
  signal A_sync, B_sync : std_logic_vector(1 downto 0) := (others => '0'); -- we use A/B_sync(1) as the trusted signal, as (0) could be metastable
  signal A_prev         : std_logic                    := '0'; -- Previous state of A_Sync(1) to detect rising edges

  -- Sampling timer for PmodENC debouncing
  signal deb_count : integer range 0 to DEBOUNCE_LIMIT := 0; -- ttime where we check for a rising edge on A, to avoid mechanical contact bounce
  signal step_en   : std_logic; -- Indicates if a clean rising edge on A has been detected at each debounced sampling tick. Basically it tells us if we can edit the counter or not.
  signal dir       : std_logic := '1'; -- '1' for clockwise, '0' for counter-clockwise. This is used to determine if we are incrementing or decrementing the counter.

  -- Internal BCD counter registers (0 to 9)
  signal cnt1_reg    : UNSIGNED(3 downto 0) := (others => '0'); -- This is the units digit of the counter, which goes from 0 to 9
  signal cnt2_reg    : UNSIGNED(3 downto 0) := (others => '0'); -- This is the tens digit of the counter, which goes from 0 to 8
  signal cnt_sum_reg : SIGNED(8 downto 0)   := (others => '0'); -- Sum of the counters so like: cnt_sum = cnt2_reg * 10 + cnt1_reg. 
  signal cnt_dir_reg : SIGNED(8 downto 0)   := (others => '0'); -- cnt_sum with either a negative or positive value. We need this as this will be the expected speed of the dc motor

begin
  -- Detect a clean rising edge on A at each debounced sampling tick
  step_en <= '1' when (deb_count = DEBOUNCE_LIMIT - 1 and A_sync(1) = '1' and A_prev = '0') else
    '0';
  cnt_sum_reg <= signed ('0' & (cnt2_reg * 10 + cnt1_reg)); -- we sum the values, so we can later use them in the speed controller
  cnt_dir_reg <= - cnt_sum_reg when dir = '0' else
    cnt_sum_reg;

  cnt1          <= cnt1_reg;
  cnt2          <= cnt2_reg;
  cnt_sum       <= resize(cnt2_reg * 10 + cnt1_reg, 7);
  --cnt_dir       <= cnt_dir_reg;
  positiveValue <= dir;

  -- Main sequential process: synchronization, debouncing, and BCD up/down counting
  process (clk, reset)
  begin
    if reset = '0' then
      A_sync    <= (others => '0');
      B_sync    <= (others => '0');
      A_prev    <= '0';
      deb_count <= 0;
      cnt1_reg  <= (others => '0');
      cnt2_reg  <= (others => '0');
      dir       <= '1';

    elsif rising_edge(clk) then
      -- 1. Synchronize external Pmod signals
      -- A_sync(0) goes into A_sync(1) and A goes into A_sync(0) (same for B)
      A_sync <= A_sync(0) & A;
      B_sync <= B_sync(0) & B;

      -- 2. Sample every 1 ms to filter mechanical contact bounce
      if deb_count = DEBOUNCE_LIMIT - 1 then
        deb_count <= 0;
        A_prev    <= A_sync(1);
      else
        deb_count <= deb_count + 1;
      end if;

      -- 3. Up/Down BCD counter (00 to 99)
      if step_en = '1' then
        if B_sync(1) = dir then -- Clockwise: INCREMENT
          if cnt1_reg = "1001" then
            if cnt2_reg /= "1001" then
              cnt2_reg <= cnt2_reg + 1;
              cnt1_reg <= (others => '0');
            end if;
          else
            if cnt2_reg /= "1000" then
              cnt1_reg <= cnt1_reg + 1;
            end if;
          end if;

        else -- B_sync(1) = '1' -> Counter-clockwise: DECREMENT
          if cnt1_reg = "0000" then
            if cnt2_reg /= "0000" then
              cnt2_reg <= cnt2_reg - 1;
              cnt1_reg <= "1001";
            else
              dir      <= not dir;
              cnt1_reg <= cnt1_reg + 1;
            end if;
          else
            cnt1_reg <= cnt1_reg - 1;
          end if;
        end if;
      end if;
    end if;
  end process;
end Behavioral;