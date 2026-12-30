library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity fixmac_s_axi_tb is end entity;
architecture test of fixmac_s_axi_tb is
    signal clk : std_logic := '0';
    signal resetn : std_logic := '0';
    signal awaddr, araddr : std_logic_vector(4 downto 0) := (others => '0');
    signal awvalid, wvalid, bready, arvalid, rready : std_logic := '0';
    signal awready, wready, bvalid, arready, rvalid : std_logic;
    signal wdata, rdata : std_logic_vector(31 downto 0) := (others => '0');
    signal wstrb : std_logic_vector(3 downto 0) := (others => '1');
    signal bresp, rresp : std_logic_vector(1 downto 0);
begin
    clk <= not clk after 5 ns;
    dut : entity work.fixmac_ip_v1_0_S_AXI
        port map (
            s_axi_aclk => clk, s_axi_aresetn => resetn,
            s_axi_awaddr => awaddr, s_axi_awprot => "000",
            s_axi_awvalid => awvalid, s_axi_awready => awready,
            s_axi_wdata => wdata, s_axi_wstrb => wstrb,
            s_axi_wvalid => wvalid, s_axi_wready => wready,
            s_axi_bresp => bresp, s_axi_bvalid => bvalid, s_axi_bready => bready,
            s_axi_araddr => araddr, s_axi_arprot => "000",
            s_axi_arvalid => arvalid, s_axi_arready => arready,
            s_axi_rdata => rdata, s_axi_rresp => rresp,
            s_axi_rvalid => rvalid, s_axi_rready => rready
        );
    watchdog : process
    begin
        wait for 100 us;
        assert false report "Simulation timeout" severity failure;
    end process;
    stimulus : process
        -- order_mode: 0=simultaneous, 1=AW first, 2=W first.
        procedure wr(constant addr : natural; constant data : std_logic_vector(31 downto 0);
                     constant strb : std_logic_vector(3 downto 0) := "1111";
                     constant order_mode : natural := 0;
                     constant exp_resp : std_logic_vector(1 downto 0) := "00") is
            variable a_done, w_done : boolean;
        begin
            wait until falling_edge(clk);
            awaddr <= std_logic_vector(to_unsigned(addr, 5));
            wdata <= data; wstrb <= strb;
            a_done := false; w_done := false;
            if order_mode /= 2 then awvalid <= '1'; end if;
            if order_mode /= 1 then wvalid <= '1'; end if;
            if order_mode /= 0 then
                -- Keep VALID high while the other channel arrives.
                wait until falling_edge(clk); wait until falling_edge(clk);
                awvalid <= '1'; wvalid <= '1';
            end if;
            while not (a_done and w_done) loop
                wait until rising_edge(clk);
                if not a_done and awready = '1' then awvalid <= '0'; a_done := true; end if;
                if not w_done and wready = '1' then wvalid <= '0'; w_done := true; end if;
            end loop;
            -- Deliberately stall response to check BVALID/BRESP stability.
            wait until rising_edge(clk) and bvalid = '1';
            for i in 1 to 3 loop
                wait until rising_edge(clk);
                assert bvalid = '1' and bresp = exp_resp report "B channel error" severity failure;
            end loop;
            bready <= '1';
            wait until rising_edge(clk); bready <= '0';
        end procedure;
        procedure rd(constant addr : natural; variable data : out std_logic_vector(31 downto 0);
                     constant exp_resp : std_logic_vector(1 downto 0) := "00") is
            variable snapshot : std_logic_vector(31 downto 0);
        begin
            wait until falling_edge(clk);
            araddr <= std_logic_vector(to_unsigned(addr, 5)); arvalid <= '1';
            wait until rising_edge(clk) and arready = '1'; arvalid <= '0';
            wait until rising_edge(clk) and rvalid = '1';
            snapshot := rdata;
            for i in 1 to 3 loop
                wait until rising_edge(clk);
                assert rvalid = '1' and rdata = snapshot and rresp = exp_resp
                    report "R channel error" severity failure;
            end loop;
            data := snapshot; rready <= '1';
            wait until rising_edge(clk); rready <= '0';
        end procedure;
        procedure expect_rd(constant addr : natural; constant expected : std_logic_vector(31 downto 0)) is
            variable got : std_logic_vector(31 downto 0);
        begin
            rd(addr, got);
            assert got = expected report "Register read mismatch at offset " & integer'image(addr) severity failure;
        end procedure;
        procedure mac(constant a,b,expected : std_logic_vector(31 downto 0); constant sat_expected : std_logic) is
            variable status : std_logic_vector(31 downto 0);
            variable completed : boolean := false;
        begin
            wr(4,a,"1111",1); wr(8,b,"1111",2); wr(0,x"00000001");
            for i in 0 to 20 loop
                rd(16,status);
                if status(1) = '1' then completed := true; exit; end if;
            end loop;
            assert completed and status(0) = '0' and status(2) = sat_expected
                report "MAC status mismatch" severity failure;
            expect_rd(12,expected);
            expect_rd(0,x"00000000");
            rd(16,status);
            assert status(1) = '1' report "DONE not sticky" severity failure;
        end procedure;
        variable dummy : std_logic_vector(31 downto 0);
    begin
        wait for 40 ns; wait until falling_edge(clk); resetn <= '1';
        expect_rd(12,x"00000000"); expect_rd(16,x"00000000");
        wr(4,x"11223344"); wr(4,x"AABBCCDD","0101"); expect_rd(4,x"11BB33DD");
        wr(0,x"00000001","1110"); expect_rd(16,x"00000000");
        wr(12,x"11111111","1111",0,"10");
        wr(5,x"11111111","1111",0,"10"); rd(5,dummy,"10");
        wr(20,x"11111111","1111",0,"10"); expect_rd(20,x"00000000");
        mac(x"00028000",x"00030000",x"00078000",'0'); -- 7.5
        mac(x"FFFE8000",x"00020000",x"00048000",'0'); -- 4.5
        mac(x"00008000",x"00008000",x"0004C000",'0'); -- 4.75
        wr(0,x"00000002"); expect_rd(12,x"00000000"); expect_rd(16,x"00000000");
        mac(x"00C80000",x"00C80000",x"7FFFFFFF",'1'); -- +40000 -> MAX
        wr(0,x"00000003"); expect_rd(12,x"00000000"); expect_rd(16,x"00000000"); -- CLEAR wins
        mac(x"FF380000",x"00C80000",x"80000000",'1'); -- -40000 -> MIN
        mac(x"00C80000",x"00C80000",x"1C400000",'0'); -- -32768 + 40000 = 7232
        wr(0,x"00000002");
        mac(x"FFFFFFFF",x"00008000",x"FFFFFFFF",'0'); -- negative half LSB floors
        wr(0,x"00000002");
        mac(x"80000000",x"80000000",x"7FFFFFFF",'1'); -- extreme signed multiplication
        wr(0,x"00000002");
        mac(x"7FFFFFFF",x"00010000",x"7FFFFFFF",'0'); -- exact max is not saturation
        mac(x"00000001",x"00010000",x"7FFFFFFF",'1'); -- max + 1 LSB
        wr(0,x"00000002");
        mac(x"80000000",x"00010000",x"80000000",'0'); -- exact min
        mac(x"FFFFFFFF",x"00010000",x"80000000",'1'); -- min - 1 LSB
        wait until falling_edge(clk); resetn <= '0';
        wait until falling_edge(clk); resetn <= '1';
        expect_rd(12,x"00000000"); expect_rd(16,x"00000000");
        report "ALL FIXMAC AXI TESTS PASSED" severity note;
        std.env.finish;
        wait;
    end process;
end architecture;
