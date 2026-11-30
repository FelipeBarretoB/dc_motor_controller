library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity MotorController is
    Port (
        clk   : in  STD_LOGIC; -- 100 MHz system clock
        reset : in  STD_LOGIC; -- Active-low asynchronous reset ('0'), J15
        A     : in  STD_LOGIC; -- rotary encoder channel A, JC
        B     : in  STD_LOGIC; -- rotary encoder channel B, JC
        Am     : in  STD_LOGIC; -- motor encoder channel A
        Bm     : in  STD_LOGIC; -- motor encoder channel B
        AN    : out STD_LOGIC_VECTOR (7 downto 0); -- 7-segment anodes (active-low). 7 segment power
        LED   : out STD_LOGIC_VECTOR (8 downto 0); -- small LED to sum and debug LD 0 to 8
        seg   : out STD_LOGIC_VECTOR (7 downto 0)  -- 7-segment cathodes + DP (active-low) 7 segments
    );
end MotorController;

architecture Behavioral of MotorController is
    -- Sampling timer for PmodENC debouncing
    signal positiveValue  : STD_LOGIC :='1';

    -- 1Khz clock pulse
    signal clk_1kHz : STD_LOGIC := '0';

    -- Internal BCD counter registers (0 to 9)
    -- This are for the rotary encoder
    signal cnt1_reg_rot   : UNSIGNED(3 downto 0) := (others => '0');
    signal cnt2_reg_rot   : UNSIGNED(3 downto 0) := (others => '0');
    signal cnt_dir        : SIGNED(8 downto 0) := (others => '0');

    -- This are for the motor encoder
    signal cnt1_reg_motor : UNSIGNED(3 downto 0) := (others => '0');
    signal cnt2_reg_motor : UNSIGNED(3 downto 0) := (others => '0');
begin

    LED <= STD_LOGIC_VECTOR(cnt_dir); -- to show the if the sum is working 

    U_ENCODER : entity work.RotaryEncController
        generic map(
            DEBOUNCE_LIMIT => 25_000
        )
        port map(
            clk => clk,
            reset => reset,
            A => A,
            B => B, 
            cnt1 => cnt1_reg_rot,
            cnt2 => cnt2_reg_rot,
            cnt => cnt_dir,
            positiveValue => positiveValue
        );

    U_DISPLAY : entity work.DisplayController
        port map (
            clk => clk,
            reset => reset,
            cnt1 => cnt1_reg_rot,
            cnt2 => cnt2_reg_rot,
            cnt1_motor => cnt1_reg_motor,
            cnt2_motor => cnt2_reg_motor,
            AN => AN,
            seg => seg,
            positiveValue => positiveValue,
            clock_1kHz => clk_1kHz
        );

    U_MOTOR_ENCODER : entity work.MotorEncController
        generic map(
            CONUTS_FOR_REV => 524,
            SAMPLE_TIME => 9_999_999
        )
        port map(
            clk => clk,
            reset => reset,
            A => Am,
            B => Bm,
            cnt1 => cnt1_reg_motor,
            cnt2 => cnt2_reg_motor,
            speed => unsigned(cnt_dir(3 downto 0))
        );

    U_CLOCK_DIVIDER : entity work.ClockDivider
        generic map(
            DIV_LIMIT => 49_999
        )
        port map(
            clk => clk,
            reset => reset,
            clk_out => clk_1kHz
        );

end Behavioral;