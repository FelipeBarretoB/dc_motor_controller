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
    vaux3_p  : in std_logic; -- XADC Vaux3 positive (JXADC1 / A13)
    vaux3_n  : in std_logic; -- XADC Vaux3 negative (JXADC7 / A14)
    --current_adc : in std_logic_vector (11 downto 0);
    AN    : out std_logic_vector (7 downto 0); -- 7-segment anodes (active-low). 7 segment power
    LED   : out std_logic_vector (9 downto 0); -- small LED to sum and debug LD 0 to 8
    seg   : out std_logic_vector (7 downto 0); -- 7-segment cathodes + DP (active-low) 7 segments
    oc_fault : out std_logic_vector(1 downto 0); --lights up two red LEDS of we have an overcurrent
    IN1   : out std_logic; -- Motor driver input 1, 
    IN2   : out std_logic -- Motor driver input 2
    -- 00 = stop, 01 = forward, 10 = backward
  );
end MotorController;

architecture Behavioral of MotorController is
  -- Sampling timer for PmodENC debouncing
  signal positiveValue : std_logic := '1';

  -- 1Khz clock pulse
  signal clk_1kHz : std_logic := '0';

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
  
  -- Direction signal
  signal IN1_sig : std_logic :='0';
  signal IN2_sig : std_logic :='0';
  signal PWM_sig : std_logic :='0';

  -- Overcurrent signal
  signal oc_fault_sig : std_logic := '0';
  
  
  --for debugging purposes
  signal duty_leds_sig : std_logic_vector(9 downto 0);
  
  signal current_adc_reg : unsigned(11 downto 0) := (others => '0');
  
  component xadc
    port (
        Vaux3_0_v_n   : in  std_logic;
        Vaux3_0_v_p   : in  std_logic;
        dclk_in_0     : in  std_logic;
        eoc_out_0     : out std_logic;
        reset_in_0    : in  std_logic;
        s_drp_0_daddr : in  std_logic_vector(6 downto 0);
        s_drp_0_den   : in  std_logic;
        s_drp_0_di    : in  std_logic_vector(15 downto 0);
        s_drp_0_do    : out std_logic_vector(15 downto 0);
        s_drp_0_drdy  : out std_logic;
        s_drp_0_dwe   : in  std_logic
    );
end component;

-- Señales internas para el XADC
signal xadc_eoc  : std_logic := '0';
signal xadc_rst  : std_logic := '0';
signal drp_do    : std_logic_vector(15 downto 0) := (others => '0');
signal drp_drdy  : std_logic := '0';
  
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
      CONSTANT_SPEED => 147,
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
      KP          => 15,
      KI          => 3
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
      PWM_sig          => PWM_sig,
      IN1_sig          => IN1_sig,
      IN2_sig          => IN2_sig,
      duty_leds    => duty_leds_sig
    );

  U_OVERCURRENT : entity work.OverCurrent
    generic map (
      OC_LIMIT   => to_unsigned(1685, 12),
      OC_TIME_MS => 49
    )
    port map (
      clk         => clk,
      reset       => reset,
      clk_1kHz    => clk_1kHz,
      current     => current_adc_reg, 
      overcurrent => oc_fault_sig
    );
    
    xadc_rst <= not reset;

U_XADC : xadc
    port map (
        Vaux3_0_v_n   => vaux3_n,
        Vaux3_0_v_p   => vaux3_p,
        dclk_in_0     => clk,
        eoc_out_0     => xadc_eoc,
        reset_in_0    => xadc_rst,
        s_drp_0_daddr => "0010011",       -- Dirección 0x13 (canal Vaux3)
        s_drp_0_den   => xadc_eoc,        -- Lee automáticamente al terminar cada conversión
        s_drp_0_di    => (others => '0'),
        s_drp_0_do    => drp_do,
        s_drp_0_drdy  => drp_drdy,
        s_drp_0_dwe   => '0'
    );
    
    process(clk, reset)
begin
  if reset = '0' then
    current_adc_reg <= (others => '0');
  elsif rising_edge(clk) then
    if drp_drdy = '1' then
      current_adc_reg <= unsigned(drp_do(15 downto 4));
    end if;
  end if;
end process;
    
    IN1 <= PWM_sig WHEN ( IN1_sig = '1' and IN2_sig = '0') else '0';
    --oc_fault_sig = '0' and
    IN2 <= PWM_sig WHEN ( IN1_sig = '0' and IN2_sig = '1') else '0'; 
    
    oc_fault <= oc_fault_sig & oc_fault_sig;
    
end Behavioral;