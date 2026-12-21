library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity MotorController_tb is
end MotorController_tb;

architecture Behavioral of MotorController_tb is

  constant CLK_PERIOD : time := 10 ns; -- 100 MHz system clock on the Nexys A7

  -- Inputs to MotorController
  signal clk     : std_logic := '0';
  signal reset   : std_logic := '0';
  signal A       : std_logic := '0';
  signal B       : std_logic := '0';
  signal Am      : std_logic := '0';
  signal Bm      : std_logic := '0';
  signal vaux3_p : std_logic := '0'; -- Driven via design.txt in Vivado (or stub in GHDL)
  signal vaux3_n : std_logic := '0'; -- Ground reference for unipolar mode

  -- Outputs from MotorController (PWM is now modulated directly on IN1/IN2)
  signal AN       : std_logic_vector(7 downto 0);
  signal LED      : std_logic_vector(9 downto 0);
  signal seg      : std_logic_vector(7 downto 0);
  signal oc_fault : std_logic_vector(1 downto 0);
  signal IN1      : std_logic;
  signal IN2      : std_logic;

  -- Simulated physical state & effective bridge duty (visible in the waveform viewer)
  signal motor_rpm : real := 0.0;
  signal duty_pct  : real := 0.0; -- -100.0% (reverse) to +100.0% (forward)

begin

  -- Direct instantiation of the Top module
  DUT : entity work.MotorController
    port map(
      clk      => clk,
      reset    => reset,
      A        => A,
      B        => B,
      Am       => Am,
      Bm       => Bm,
      vaux3_p  => vaux3_p,
      vaux3_n  => vaux3_n,
      AN       => AN,
      LED      => LED,
      seg      => seg,
      oc_fault => oc_fault,
      IN1      => IN1,
      IN2      => IN2
    );

  -- 1. 100 MHz clock generator
  clk <= not clk after CLK_PERIOD / 2;

  -- 2. DC motor + L6205 H-bridge physical model (Slow Decay truth table, EN = '1')
  motor_dynamics_proc : process
    variable fwd_ticks  : integer := 0;
    variable rev_ticks  : integer := 0;
    variable duty       : real    := 0.0;
    variable target_rpm : real    := 0.0;
  begin
    fwd_ticks := 0;
    rev_ticks := 0;

    -- Sample IN1/IN2 over 1 ms (100,000 clock cycles = 20 exact PWM periods at 20 kHz)
    for i in 1 to 100_000 loop
      wait until rising_edge(clk);
      if IN1 = '1' and IN2 = '0' then
        fwd_ticks := fwd_ticks + 1; -- OUT1=Vs, OUT2=GND (+Vs)
      elsif IN1 = '0' and IN2 = '1' then
        rev_ticks := rev_ticks + 1; -- OUT1=GND, OUT2=Vs (-Vs)
      end if;
      -- ("00" = GND/GND and "11" = Vs/Vs apply 0 V differential -> add 0)
    end loop;

    -- Net average duty cycle (-1.0 to +1.0)
    duty     := real(fwd_ticks - rev_ticks) / 100_000.0;
    duty_pct <= duty * 100.0;

    -- Target speed proportional to average voltage across the motor (max ~83 RPM)
    target_rpm := 83.0 * duty;

    -- Simulate mechanical inertia of the rotor and gearbox
    motor_rpm <= motor_rpm + 0.025 * (target_rpm - motor_rpm);
  end process;

  -- 3. Virtual motor encoder generator (524 pulses/rev 1x; 2096 edges/rev 4x quadrature)
  motor_encoder_proc : process
    variable half_period : time;
  begin
    if abs(motor_rpm) < 0.5 then
      Am <= '0';
      Bm <= '0';
      wait for 1 ms;
    else
      half_period := (30.0 / (abs(motor_rpm) * 524.0)) * 1 sec;
      if motor_rpm > 0.0 then
        Am <= '1'; wait for half_period / 2.0;
        Bm <= '1'; wait for half_period / 2.0;
        Am <= '0'; wait for half_period / 2.0;
        Bm <= '0'; wait for half_period / 2.0;
      else
        Bm <= '1'; wait for half_period / 2.0;
        Am <= '1'; wait for half_period / 2.0;
        Bm <= '0'; wait for half_period / 2.0;
        Am <= '0'; wait for half_period / 2.0;
      end if;
    end if;
  end process;

  -- 4. User stimuli (Reset + PmodENC turns)
  stim_proc : process
    -- Procedure to simulate clean rotary encoder steps (greater than 250 us debounce)
    procedure turn_rotary(clicks : in integer; clockwise : in boolean) is
    begin
      for k in 1 to clicks loop
        A <= '0';
        if clockwise then
          B <= '1';
        else
          B <= '0';
        end if;
        wait for 300 us;
        A <= '1';
        wait for 300 us;
      end loop;
      A <= '0';
      B <= '0';
    end procedure;

  begin
    -- Initial reset
    reset <= '0';
    wait for 100 us;
    reset <= '1';
    wait for 1 ms;

    -- Test 1: Turn knob 15 steps clockwise (+15 RPM)
    turn_rotary(clicks => 15, clockwise => true);
    wait for 3200 ms; -- 64 PI cycles (at 50 ms/cycle) to accelerate and settle

    -- Test 2: Abrupt reversal to -15 RPM (30 steps counter-clockwise)
    turn_rotary(clicks => 30, clockwise => false);
    wait for 3200 ms; -- Observe deceleration down to 0 RPM and reverse startup

    wait;
  end process;

end Behavioral;