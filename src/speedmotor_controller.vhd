library IEEE;
use IEEE.STD_LOGIC_1164.all;
use IEEE.NUMERIC_STD.all;

entity SpeedController is

  port (
    clk          : in std_logic;
    reset        : in std_logic;
    speed        : in UNSIGNED(6 downto 0);
    wanted_speed : in UNSIGNED(6 downto 0);
    PWN          : out std_logic;
    IN1          : out std_logic;
    IN2          : out std_logic

  );

end SpeedController;

architecture Behavioral of SpeedController is

begin

end Behavioral;