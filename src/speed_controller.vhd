library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity SpeedController is
  generic (
    SAMPLE_TIME : integer := 49; -- counter to 50ms using the 1kHz clock. We use this to know when a new sample of speed is available.
    PWM_PERIOD  : integer := 5000; -- Another counter to 20kHz using the 100MHz clock. We use this to generate the PWM signal. It is also used to get the maximum value of the duty cycle.

    -- To choose the values for KP and KI we used the following reasoning.
    -- we have 5000 units of PWN, and the maximum speed is 83rpm. To get KP we divided 5000/83, which was around 60.
    -- to make it so it didn't accelerate too fast, we used half of that value, 30.
    -- for KI we used 10% of that value, which was 5.
    KP : integer := 20; -- Proportional gain (increased to because testspeed was taking a while)
    KI : integer := 5 -- Integral gain
  );

  port (
    clk          : in std_logic;
    reset        : in std_logic;
    speed        : in UNSIGNED(6 downto 0);
    wanted_speed : in UNSIGNED(6 downto 0); -- The value we get from the rotary encoder
    clk1kHz      : in std_logic; -- 1kHz clock pulse to sample the speed
    direction    : in std_logic; -- '1' for forward, '0' for backward
    currentdir   : out std_logic; -- '1' for forward, '0' for backward
    PWM_sig      : out std_logic;
    IN1_sig      : out std_logic; -- Motor driver input 1,
    IN2_sig      : out std_logic; -- Motor driver input 2
    -- 00 = stop, 01 = forward, 10 = backward
    duty_leds    : out std_logic_vector(9 downto 0) -- duty cycle visualizer
  );

end SpeedController;

architecture Behavioral of SpeedController is

  constant RAMP_STEP : integer := 10; -- Per 1 ms tick: 5000 -> 0 in ~500 ms

  signal sample_timer      : integer range 0 to SAMPLE_TIME    := 0; -- counter for 50ms
  signal pwm_cnt           : integer range 0 to PWM_PERIOD - 1 := 0; -- counter for 20kHz
  signal duty_cycle        : integer range 0 to PWM_PERIOD     := 0;
  signal i_term            : integer range 0 to PWM_PERIOD     := 0; -- integral term
  signal current_direction : std_logic                         := '1'; -- '1' for forward, '0' for backward. This is used to determine if we can change the direction of the motor.
  -- We don't want to instantly change the direction of the motor as it might damage the motor. So, we need to stop the motor first before changing the direction.

  signal pi_stage   : integer range 0 to 3                  := 0;
  signal err_reg    : integer range -127 to 127             := 0;
  signal p_term_reg : integer range -(127 * KP) to 127 * KP := 0;
  signal ki_err_reg : integer range -(127 * KI) to 127 * KI := 0;

  signal speed_reg        : UNSIGNED(6 downto 0);
  signal wanted_speed_reg : UNSIGNED(6 downto 0);

begin

  currentdir <= current_direction;

  process (clk, reset)
    -- Unlike signals, variables change immediately, so we can use them to do calculations in the same clock cycle.
    -- For this reason, we need variables for the PI controller.
    variable i_next    : integer range -(127 * KI) to PWM_PERIOD + (127 * KI);
    variable total_out : integer range -(127 * KP) to PWM_PERIOD + (127 * KP);
  begin
    if reset = '0' then
      pwm_cnt           <= 0;
      PWM_sig           <= '0';
      sample_timer      <= 0;
      duty_cycle        <= 0;
      i_term            <= 0;
      IN1_sig           <= '0';
      IN2_sig           <= '0';
      current_direction <= '1';
      pi_stage          <= 0;
      err_reg           <= 0;
      p_term_reg        <= 0;
      ki_err_reg        <= 0;
      wanted_speed_reg  <= (others => '0');
      speed_reg         <= (others => '0');
    elsif rising_edge(clk) then

      if clk1kHz = '1' then
        speed_reg        <= speed;
        wanted_speed_reg <= wanted_speed;

        -- Brake case or direction change case: ramp duty_cycle down to 0 every 1 ms
        if wanted_speed_reg = 0 or (direction /= current_direction and (speed_reg /= 0 or duty_cycle > 0)) then
          i_term       <= 0;
          sample_timer <= 0;
          pi_stage     <= 0;

          if duty_cycle > RAMP_STEP then
            duty_cycle <= duty_cycle - RAMP_STEP;
            -- Keep IN1_sig/IN2_sig in current_direction while ramping down
          else
            duty_cycle <= 0;
            IN1_sig    <= '0';
            IN2_sig    <= '0';
            if speed_reg = 0 then
              current_direction <= direction; -- only switch direction when duty_cycle = 0 and motor is stopped
            end if;
          end if;

        -- Normal case: PI controller runs every SAMPLE_TIME + 1 ticks (50 ms)
        elsif sample_timer = SAMPLE_TIME then
          sample_timer      <= 0;
          current_direction <= direction;

          if direction = '1' then
            IN1_sig <= '1';
            IN2_sig <= '0';
          else
            IN1_sig <= '0';
            IN2_sig <= '1';
          end if;
          pi_stage <= 1;
          -- Error = Desired - Measured
          err_reg <= to_integer(wanted_speed_reg) - to_integer(speed_reg);
        else
          sample_timer <= sample_timer + 1;
        end if;
      end if;

      -- had to separate the pi calculation into stages to avoid timing constraints
      -- without the stages there was a setup violation
      case pi_stage is
        when 1 =>
          -- stage 1, calculate the current p and ki for this pi calculation
          p_term_reg <= KP * err_reg;
          ki_err_reg <= KI * err_reg;
          pi_stage   <= 2;
        when 2 =>
          -- stage 2, calculate the new i term and antiwind up protection
          i_next := i_term + ki_err_reg;
          if i_next > PWM_PERIOD then
            i_term <= PWM_PERIOD;
          elsif i_next < 0 then
            i_term <= 0;
          else
            i_term <= i_next;
          end if;
          pi_stage <= 3;
        when 3 =>
          -- stage 3, calculates the sum of i + p, limits the duty cycle
          total_out := p_term_reg + i_term;
          if total_out > PWM_PERIOD then
            duty_cycle <= PWM_PERIOD;
          elsif total_out < 0 then
            duty_cycle <= 0;
          else
            duty_cycle <= total_out;
          end if;
          pi_stage <= 0;
        when others =>
          null;
      end case;

      -- wave generator for the PWM signal.
      if pwm_cnt = PWM_PERIOD - 1 then
        pwm_cnt <= 0;
      else
        pwm_cnt <= pwm_cnt + 1;
      end if;

      -- We check if we want the PWM output to be high or low depending on the duty cycle, which is calculated with a PI
      if pwm_cnt < duty_cycle then
        PWM_sig <= '1';
      else
        PWM_sig <= '0';
      end if;
    end if;
  end process;

  process (duty_cycle)
  begin
    duty_leds <= (others => '0');
    if duty_cycle > 0 then
      duty_leds(0) <= '1';
    end if; -- > 0%  (PI activo)
    if duty_cycle >= (PWM_PERIOD * 1) / 10 then
      duty_leds(1) <= '1';
    end if; -- >= 10% (500)
    if duty_cycle >= (PWM_PERIOD * 2) / 10 then
      duty_leds(2) <= '1';
    end if; -- >= 20% (1000)
    if duty_cycle >= (PWM_PERIOD * 3) / 10 then
      duty_leds(3) <= '1';
    end if; -- >= 30% (1500)
    if duty_cycle >= (PWM_PERIOD * 4) / 10 then
      duty_leds(4) <= '1';
    end if; -- >= 40% (2000)
    if duty_cycle >= (PWM_PERIOD * 5) / 10 then
      duty_leds(5) <= '1';
    end if; -- >= 50% (2500)
    if duty_cycle >= (PWM_PERIOD * 6) / 10 then
      duty_leds(6) <= '1';
    end if; -- >= 60% (3000)
    if duty_cycle >= (PWM_PERIOD * 7) / 10 then
      duty_leds(7) <= '1';
    end if; -- >= 70% (3500)
    if duty_cycle >= (PWM_PERIOD * 8) / 10 then
      duty_leds(8) <= '1';
    end if; -- >= 80% (4000)
    if duty_cycle >= (PWM_PERIOD * 9) / 10 then
      duty_leds(9) <= '1';
    end if; -- >= 90% (4500)
  end process;

end Behavioral;