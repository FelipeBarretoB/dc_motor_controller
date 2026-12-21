library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity MotorEncController is
  generic (
    -- Digital glitch filter threshold in 100 MHz clock cycles:
    -- 500 cycles * 10 ns = 5 us (rejects PWM spikes without losing real encoder pulses;
    -- lower to e.g. 5 for fast testbench simulations)
    GLITCH_LIMIT : integer := 500;

    -- Encoder resolution: 2096 rising edges/rev on channel A alone.
    -- Using both rising and falling edges of A and B (4x quadrature decoding)
    -- gives 2096 * 4 = 8384 counts/rev.
    --
    -- To avoid an expensive hardware division by 8384, we precompute the scale factor
    -- and multiply by 1024 so the final division by 1024 is just a power-of-2 bit shift:
    --   RPM = counts * (60 s / (window_s * 8384))
    --   For a 50 ms window  (SAMPLE_TIME = 49): (1200 / 8384) * 1024 = 146.56 -> 147
    --   For a 100 ms window (SAMPLE_TIME = 99): ( 600 / 8384) * 1024 =  73.28 ->  73
    -- Note: 147 / 1024 = 0.14355 RPM per count. If SAMPLE_TIME changes, update this too.
    CONSTANT_SPEED : integer := 147;

    -- Number of 1 kHz ticks per measurement window: 0 to 49 = 50 ticks = 50 ms
    SAMPLE_TIME : integer := 49
  );
  port (
    clk        : in std_logic; -- 100 MHz system clock
    reset      : in std_logic; -- Active-low asynchronous reset ('0')
    A          : in std_logic; -- Motor encoder channel A
    B          : in std_logic; -- Motor encoder channel B
    cnt1       : out UNSIGNED(3 downto 0) := (others => '0'); -- Units digit of RPM
    cnt2       : out UNSIGNED(3 downto 0) := (others => '0'); -- Tens digit of RPM
    speed      : out UNSIGNED(6 downto 0) := (others => '0'); -- Measured RPM (0 to 127)
    clock_1kHz : in std_logic  -- 1-cycle 1 kHz enable pulse (every 1 ms)
  );
end MotorEncController;

architecture Behavioral of MotorEncController is

  -- 2-FF synchronizers to avoid metastability on asynchronous encoder inputs
  signal A_sync : std_logic_vector(1 downto 0) := (others => '0');
  signal B_sync : std_logic_vector(1 downto 0) := (others => '0');

  -- Debounced/filtered encoder signals and their stability counters
  signal A_clean    : std_logic := '0';
  signal B_clean    : std_logic := '0';
  signal A_filt_cnt : integer range 0 to GLITCH_LIMIT - 1 := 0;
  signal B_filt_cnt : integer range 0 to GLITCH_LIMIT - 1 := 0;

  -- Previous filtered quadrature state (A_clean & B_clean)
  signal prev_state : std_logic_vector(1 downto 0) := (others => '0');

  signal sample_timer : integer range 0 to SAMPLE_TIME := 0;

  -- Pipeline registers to break the critical path between cnt and speed_reg
  signal cnt_latched : integer range 0 to 1023 := 0;
  signal calc_speed  : std_logic := '0';

  -- 7 bits hold 0 to 127 RPM, which covers the FIT0185 motor's ~83 RPM no-load max
  signal speed_reg : UNSIGNED(6 downto 0) := (others => '0');

begin

  process (clk, reset)
    -- Signed counter so quadrature bounces (+1 then -1) cancel out instead of inflating RPM.
    -- -1023 to 1023 safely prevents overflow in both 50 ms and 100 ms sampling windows.
    variable cnt        : integer range -1023 to 1023 := 0;
    variable curr_state : std_logic_vector(1 downto 0);
    variable transition : std_logic_vector(3 downto 0);
    variable rpm_calc   : integer;
  begin
    if reset = '0' then
      A_sync       <= (others => '0');
      B_sync       <= (others => '0');
      A_clean      <= '0';
      B_clean      <= '0';
      A_filt_cnt   <= 0;
      B_filt_cnt   <= 0;
      prev_state   <= (others => '0');
      cnt          := 0;
      sample_timer <= 0;
      cnt_latched  <= 0;
      calc_speed   <= '0';
      speed_reg    <= (others => '0');
    elsif rising_edge(clk) then
      -- 1. Synchronize external encoder channels to the 100 MHz clock
      A_sync <= A_sync(0) & A;
      B_sync <= B_sync(0) & B;

      -- 2. Digital glitch filter on channel A
      -- A_sync(1) must stay different from A_clean for GLITCH_LIMIT cycles (5 us) to be accepted
      if A_sync(1) /= A_clean then
        if A_filt_cnt = GLITCH_LIMIT - 1 then
          A_clean    <= A_sync(1);
          A_filt_cnt <= 0;
        else
          A_filt_cnt <= A_filt_cnt + 1;
        end if;
      else
        A_filt_cnt <= 0;
      end if;

      -- 3. Digital glitch filter on channel B
      if B_sync(1) /= B_clean then
        if B_filt_cnt = GLITCH_LIMIT - 1 then
          B_clean    <= B_sync(1);
          B_filt_cnt <= 0;
        else
          B_filt_cnt <= B_filt_cnt + 1;
        end if;
      else
        B_filt_cnt <= 0;
      end if;

      -- 4. 4x quadrature state decoder
      -- Counts valid Gray-code transitions, cancels single-channel bounces (+1/-1),
      -- and ignores invalid simultaneous jumps (e.g., 00 -> 11) caused by noise.
      curr_state := A_clean & B_clean;
      transition := prev_state & curr_state;
      case transition is
        when "0010" | "1011" | "1101" | "0100" =>
          if cnt < 1023 then
            cnt := cnt + 1;
          end if;
        when "0001" | "0111" | "1110" | "1000" =>
          if cnt > -1023 then
            cnt := cnt - 1;
          end if;
        when others =>
          null;
      end case;
      prev_state <= curr_state;

      -- 5. Sampling window controlled by the 1 kHz enable pulse (50 ms default)
      -- Stage 1: latch the pulse count magnitude and trigger RPM calculation next cycle
      if clock_1kHz = '1' then
        if sample_timer < SAMPLE_TIME then
          sample_timer <= sample_timer + 1;
        else
          sample_timer <= 0;
          -- Take magnitude so reverse rotation still outputs positive RPM
          cnt_latched <= abs(cnt);
          calc_speed  <= '1';
          cnt         := 0;
        end if;
      end if;

      -- Stage 2: compute RPM from the registered count (runs 1 clock cycle later)
      if calc_speed = '1' then
        calc_speed <= '0';
        rpm_calc   := (cnt_latched * CONSTANT_SPEED) / 1024;
        -- Clamp to 127 to prevent overflow into the 7-bit unsigned register
        if rpm_calc > 127 then
          speed_reg <= to_unsigned(127, 7);
        else
          speed_reg <= to_unsigned(rpm_calc, 7);
        end if;
      end if;
    end if;
  end process;

  speed <= speed_reg;

  -- Split measured RPM into BCD tens (cnt2) and units (cnt1)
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