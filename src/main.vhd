library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity MotorController is
  port (
    clk   : in std_logic; -- 100 MHz system clock
    reset : in std_logic; -- Active-low asynchronous reset ('0'), J15
    A     : in std_logic; -- rotary encoder channel A, JC
    B     : in std_logic; -- rotary encoder channel B, JC
    Am    : in std_logic; -- motor encoder channel A
    Bm    : in std_logic; -- motor encoder channel B
    AN    : out std_logic_vector (7 downto 0); -- 7-segment anodes (active-low). 7 segment power
    LED   : out std_logic_vector (9 downto 0); -- small LED to sum and debug LD 0 to 8
    seg   : out std_logic_vector (7 downto 0); -- 7-segment cathodes + DP (active-low) 7 segments
    PWM   : out std_logic; -- PWM output to control motor speed
    IN1   : out std_logic; -- Motor driver input 1, 
    IN2   : out std_logic -- Motor driver input 2
    -- 00 = stop, 01 = forward, 10 = backward, 11 = idk
  );
end MotorController;

architecture Behavioral of MotorController is
  -- Sampling timer for PmodENC debouncing
  signal positiveValue : std_logic := '1';

  -- 1Khz clock pulse
  signal clk_1kHz : std_logic := '0';

  -- 20Khz clock pulse
  signal clk_20kHz : std_logic := '0';

  -- Internal BCD counter registers (0 to 9)
  -- This are for the rotary encoder
  signal cnt1_reg_rot : UNSIGNED(3 downto 0) := (others => '0');
  signal cnt2_reg_rot : UNSIGNED(3 downto 0) := (others => '0');
  signal wanted_speed : UNSIGNED(6 downto 0) := (others => '0');
  --signal cnt_dir      : SIGNED(8 downto 0)   := (others => '0');

  -- This are for the motor encoder
  signal cnt1_reg_motor : UNSIGNED(3 downto 0) := (others => '0');
  signal cnt2_reg_motor : UNSIGNED(3 downto 0) := (others => '0');
  signal speed_motor    : UNSIGNED(6 downto 0) := (others => '0');
  
  signal currentdir     : std_logic :='0';
  
  --for debugging purposes
  signal duty_leds_sig : std_logic_vector(9 downto 0);
begin

  LED <= duty_leds_sig; -- to show the if the sum is working 

  U_ENCODER : entity work.RotaryEncController
    generic map(
      DEBOUNCE_LIMIT => 25_000
    )
    port map
    (
      clk           => clk,
      reset         => reset,
      A             => A,
      B             => B,
      cnt1          => cnt1_reg_rot,
      cnt2          => cnt2_reg_rot,
      cnt_sum       => wanted_speed,
      --cnt_dir       => cnt_dir,
      positiveValue => positiveValue
    );

  U_DISPLAY : entity work.DisplayController
    port map
    (
      clk           => clk,
      reset         => reset,
      cnt1          => cnt1_reg_rot,
      cnt2          => cnt2_reg_rot,
      cnt1_motor    => cnt1_reg_motor,
      cnt2_motor    => cnt2_reg_motor,
      AN            => AN,
      seg           => seg,
      positiveValue => positiveValue,
      currentdir    => currentdir,
      clock_1kHz    => clk_1kHz
    );

  U_MOTOR_ENCODER : entity work.MotorEncController
    generic map(
      CONSTANT_SPEED => 586,
      SAMPLE_TIME    => 49
    )
    port map
    (
      clk        => clk,
      reset      => reset,
      A          => Am,
      B          => Bm,
      cnt1       => cnt1_reg_motor,
      cnt2       => cnt2_reg_motor,
      speed      => speed_motor,
      clock_1kHz => clk_1kHz
    );

  U_CLOCK_DIVIDER : entity work.ClockDivider1khz
    generic map(
      DIV_LIMIT => 99_999
    )
    port map
    (
      clk     => clk,
      reset   => reset,
      clk_out => clk_1kHz
    );

  U_SPEED_CONTROLLER : entity work.SpeedController
    generic map(
      SAMPLE_TIME => 49,
      PWM_PERIOD  => 5000,
      KP          => 30,
      KI          => 5
    )
    port map
    (
      clk          => clk,
      reset        => reset,
      speed        => speed_motor,
      wanted_speed => wanted_speed,
      clk1kHz      => clk_1kHz,
      direction    => positiveValue,
      currentdir   => currentdir,
      PWM          => PWM,
      IN1          => IN1,
      IN2          => IN2,
      duty_leds    => duty_leds_sig
    );
end Behavioral;