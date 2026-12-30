library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity pwm_core is
    generic (
        N : integer := 32
    );
    port (
        clk     : in  std_logic;
        rst     : in  std_logic;
        period  : in  std_logic_vector(N-1 downto 0);
        duty    : in  std_logic_vector(N-1 downto 0);
        pwm_out : out std_logic
    );
end pwm_core;

architecture Behavioral of pwm_core is

    signal period_r   : std_logic_vector(N-1 downto 0);
    signal duty_r     : std_logic_vector(N-1 downto 0);
    signal period_cnt : std_logic_vector(N-1 downto 0);
    signal pwm_r      : std_logic;

begin

    -- Register input parameters
    reg : process(clk, rst)
    begin
        if rst = '0' then
            period_r <= (others => '0');
            duty_r   <= (others => '0');
        elsif falling_edge(clk) then
            period_r <= period;
            duty_r   <= duty;
        end if;
    end process;

    -- Phase accumulator
    cnt : process(clk, rst)
    begin
        if rst = '0' then
            period_cnt <= (others => '0');
        elsif falling_edge(clk) then
            period_cnt <= std_logic_vector(
                unsigned(period_cnt) + unsigned(period_r)
            );
        end if;
    end process;

    -- PWM generator
    pwm : process(clk, rst)
    begin
        if rst = '0' then
            pwm_r <= '0';
        elsif falling_edge(clk) then
            if unsigned(period_cnt) <= unsigned(duty_r) then
                pwm_r <= '1';
            else
                pwm_r <= '0';
            end if;
        end if;
    end process;

    pwm_out <= pwm_r;

end Behavioral;