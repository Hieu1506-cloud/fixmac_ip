library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity tb_fixmac_core is
end entity;

architecture sim of tb_fixmac_core is
    constant CLK_PERIOD : time := 10 ns;
    subtype word_t is std_logic_vector(31 downto 0);

    signal clk      : std_logic := '0';
    signal resetn   : std_logic := '0';
    signal start    : std_logic := '0';
    signal clear    : std_logic := '0';
    signal a_in     : word_t := (others => '0');
    signal b_in     : word_t := (others => '0');
    signal acc_out  : word_t;
    signal busy, done, sat : std_logic;

    -- Signals for viewing in the Vivado waveform.
    signal test_id      : natural := 0;
    signal expected_acc : word_t := (others => '0');
    signal expected_sat : std_logic := '0';
    signal test_pass    : std_logic := '0';
    signal pass_count   : natural := 0;
    signal all_pass     : std_logic := '0';
begin
    clk <= not clk after CLK_PERIOD / 2;

    dut : entity work.fixmac_core
        port map (
            clk     => clk,
            resetn  => resetn,
            start   => start,
            clear   => clear,
            a_in    => a_in,
            b_in    => b_in,
            acc_out => acc_out,
            busy    => busy,
            done    => done,
            sat     => sat
        );

    watchdog : process
    begin
        wait for 100 us;
        assert false report "CORE simulation timeout" severity failure;
        wait;
    end process;

    stimulus : process
        procedure clear_acc is
        begin
            wait until falling_edge(clk);
            clear <= '1';
            wait until rising_edge(clk);
            wait for 1 ns;
            assert acc_out = x"00000000" and busy = '0'
                   and done = '0' and sat = '0'
                report "CLEAR failed" severity failure;
            wait until falling_edge(clk);
            clear <= '0';
        end procedure;

        procedure run_case(
            constant n           : natural;
            constant clear_first : boolean;
            constant a, b, exp   : word_t;
            constant sat_exp     : std_logic
        ) is
        begin
            test_id      <= n;
            expected_acc <= exp;
            expected_sat <= sat_exp;
            test_pass    <= '0';

            if clear_first then
                clear_acc;
            end if;

            wait until falling_edge(clk);
            a_in  <= a;
            b_in  <= b;
            start <= '1';

            -- First rising edge: capture A*B and assert BUSY.
            wait until rising_edge(clk);
            wait for 1 ns;
            assert busy = '1' and done = '0'
                report "BUSY failed, test " & integer'image(n) severity failure;

            wait until falling_edge(clk);
            start <= '0';

            -- Second rising edge: add to ACC, apply saturation, pulse DONE.
            wait until rising_edge(clk);
            wait for 1 ns;
            assert busy = '0' and done = '1'
                report "DONE failed, test " & integer'image(n) severity failure;
            assert acc_out = exp and sat = sat_exp
                report "ACC/SAT mismatch, test " & integer'image(n)
                severity failure;

            test_pass  <= '1';
            pass_count <= pass_count + 1;
            report "CORE test " & integer'image(n) & " PASS" severity note;

            -- DONE must return to zero while ACC and SAT retain their values.
            wait until rising_edge(clk);
            wait for 1 ns;
            assert busy = '0' and done = '0'
                   and acc_out = exp and sat = sat_exp
                report "Idle retention failed, test " & integer'image(n)
                severity failure;
            wait for 4 * CLK_PERIOD;
        end procedure;
    begin
        -- Synchronous, active-low reset.
        wait for 40 ns;
        assert acc_out = x"00000000" and busy = '0'
               and done = '0' and sat = '0'
            report "RESET failed" severity failure;
        wait until falling_edge(clk);
        resetn <= '1';

        -- Same nine test cases as the Vitis FIXMAC auto-test.
        run_case(1, true,  x"00028000", x"00030000", x"00078000", '0');
        -- CLEAR: 2.5 * 3 = 7.5
        run_case(2, false, x"00018000", x"00020000", x"000A8000", '0');
        -- KEEP: 7.5 + 1.5 * 2 = 10.5
        run_case(3, false, x"FFFC0000", x"00030000", x"FFFE8000", '0');
        -- KEEP: 10.5 + (-4) * 3 = -1.5
        run_case(4, false, x"FFFE0000", x"FFFE0000", x"00028000", '0');
        -- KEEP: -1.5 + (-2) * (-2) = 2.5
        run_case(5, false, x"00000000", x"000C0000", x"00028000", '0');
        -- KEEP: 2.5 + 0 * 12 = 2.5
        run_case(6, true,  x"00008000", x"00004000", x"00002000", '0');
        -- CLEAR: 0.5 * 0.25 = 0.125
        run_case(7, true,  x"75300000", x"00020000", x"7FFFFFFF", '1');
        -- CLEAR: 30000 * 2 -> positive saturation
        run_case(8, true,  x"8AD00000", x"00020000", x"80000000", '1');
        -- CLEAR: (-30000) * 2 -> negative saturation
        run_case(9, true,  x"00010000", x"00010000", x"00010000", '0');
        -- CLEAR: 1 * 1 = 1, SAT must recover

        all_pass <= '1';
        report "ALL 9 FIXMAC CORE TESTS PASSED" severity note;
        wait for 5 * CLK_PERIOD;
        std.env.finish;
        wait;
    end process;
end architecture;
