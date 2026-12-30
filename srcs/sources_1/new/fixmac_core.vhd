library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity fixmac_core is
    port (
        clk, resetn, start, clear : in std_logic;
        a_in, b_in : in std_logic_vector(31 downto 0);
        acc_out : out std_logic_vector(31 downto 0);
        busy, done, sat : out std_logic
    );
end entity;

architecture rtl of fixmac_core is
    constant MAX_VAL : signed(31 downto 0) := x"7FFFFFFF";
    constant MIN_VAL : signed(31 downto 0) := x"80000000";
    signal acc_reg : signed(31 downto 0) := (others => '0');
    signal product_reg : signed(63 downto 0) := (others => '0');
    signal busy_reg, done_reg, sat_reg : std_logic := '0';
begin
    process(clk)
        variable sum_result : signed(63 downto 0);
    begin
        if rising_edge(clk) then
            if resetn = '0' or clear = '1' then
                acc_reg <= (others => '0');
                product_reg <= (others => '0');
                busy_reg <= '0';
                done_reg <= '0';
                sat_reg <= '0';
            else
                done_reg <= '0';
                if busy_reg = '0' then
                    if start = '1' then
                        product_reg <= signed(a_in) * signed(b_in);
                        busy_reg <= '1';
                    end if;
                else
                    -- Keep full precision until AFTER adding the previous ACC.
                    -- Arithmetic right shift rounds toward negative infinity.
                    sum_result := resize(acc_reg, 64) + shift_right(product_reg, 16);
                    if sum_result > resize(MAX_VAL, 64) then
                        acc_reg <= MAX_VAL;
                        sat_reg <= '1';
                    elsif sum_result < resize(MIN_VAL, 64) then
                        acc_reg <= MIN_VAL;
                        sat_reg <= '1';
                    else
                        acc_reg <= resize(sum_result, 32);
                        sat_reg <= '0';
                    end if;
                    busy_reg <= '0';
                    done_reg <= '1';
                end if;
            end if;
        end if;
    end process;
    acc_out <= std_logic_vector(acc_reg);
    busy <= busy_reg;
    done <= done_reg;
    sat <= sat_reg;
end architecture;
