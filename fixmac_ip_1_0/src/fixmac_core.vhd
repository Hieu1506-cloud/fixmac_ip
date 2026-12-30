library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity fixmac_core is
    port (
        clk     : in  std_logic;
        resetn  : in  std_logic;
        start   : in  std_logic;
        clear   : in  std_logic;
        a_in    : in  std_logic_vector(31 downto 0);
        b_in    : in  std_logic_vector(31 downto 0);
        acc_out : out std_logic_vector(31 downto 0);
        busy    : out std_logic;
        done    : out std_logic;
        sat     : out std_logic
    );
end fixmac_core;

architecture Behavioral of fixmac_core is

    -- Gioi han bao hoa Q16.16
    constant MAX_VAL : signed(31 downto 0) := x"7FFFFFFF";
    constant MIN_VAL : signed(31 downto 0) := x"80000000";

    -- Thanh ghi du lieu
    signal acc_reg     : signed(31 downto 0);
    signal product_reg : signed(63 downto 0);

    -- Tin hieu dieu khien
    signal busy_reg : std_logic;
    signal done_reg : std_logic;
    signal sat_reg  : std_logic;

begin

    process(clk)
        variable scaled_product : signed(63 downto 0);
        variable sum_result     : signed(63 downto 0);

    begin
        if rising_edge(clk) then

            -- Reset hoac xoa gia tri tich luy
            if resetn = '0' or clear = '1' then

                acc_reg     <= (others => '0');
                product_reg <= (others => '0');
                busy_reg    <= '0';
                done_reg    <= '0';
                sat_reg     <= '0';

            else

                done_reg <= '0';

                if busy_reg = '0' then

                    -- Nhan hai so Q16.16
                    if start = '1' then
                        product_reg <= signed(a_in) * signed(b_in);
                        busy_reg <= '1';
                    end if;

                else

                    -- Dua ket qua ve Q16.16
                    scaled_product := shift_right(product_reg, 16);

                    -- Cong tich luy
                    sum_result := resize(acc_reg, 64)
                                  + scaled_product;

                    -- Bao hoa duong
                    if sum_result > resize(MAX_VAL, 64) then
                        acc_reg <= MAX_VAL;
                        sat_reg <= '1';

                    -- Bao hoa am
                    elsif sum_result < resize(MIN_VAL, 64) then
                        acc_reg <= MIN_VAL;
                        sat_reg <= '1';

                    -- Ket qua binh thuong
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

    -- Gan tin hieu dau ra
    acc_out <= std_logic_vector(acc_reg);
    busy    <= busy_reg;
    done    <= done_reg;
    sat     <= sat_reg;

end Behavioral;