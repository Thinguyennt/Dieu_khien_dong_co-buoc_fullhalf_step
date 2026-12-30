library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

-- =========================================================================
-- Entity phu: giau toan bo 21 tin hieu AXI4-Lite va clock 100 MHz vao trong
-- de cua so song mac dinh cua tb_stepper_ip chi hien 9 tin hieu quan trong
-- =========================================================================
entity stepper_tb_harness is
    port (
        resetn           : out std_logic;
        test_case        : out integer range 0 to 6;
        cmd_en           : out std_logic;
        cmd_dir          : out std_logic;
        cmd_mode         : out std_logic;
        cmd_cont         : out std_logic;
        cmd_speed_div    : out std_logic_vector(31 downto 0);
        cmd_target_steps : out std_logic_vector(31 downto 0);
        step_out         : out std_logic_vector(3 downto 0)
    );
end entity stepper_tb_harness;

architecture sim of stepper_tb_harness is

    constant CLK_PERIOD : time    := 10 ns; -- 100 MHz
    constant ADDR_WIDTH : integer := 4;
    constant DATA_WIDTH : integer := 32;

    constant REG_CTRL   : std_logic_vector(3 downto 0) := x"0";
    constant REG_SPEED  : std_logic_vector(3 downto 0) := x"4";
    constant REG_STEPS  : std_logic_vector(3 downto 0) := x"8";
    constant REG_STATUS : std_logic_vector(3 downto 0) := x"C";

    component stepper_ip_v1_0 is
        generic (
            C_S00_AXI_DATA_WIDTH : integer := 32;
            C_S00_AXI_ADDR_WIDTH : integer := 4
        );
        port (
            step_out        : out std_logic_vector(3 downto 0);
            s00_axi_aclk    : in  std_logic;
            s00_axi_aresetn : in  std_logic;
            s00_axi_awaddr  : in  std_logic_vector(C_S00_AXI_ADDR_WIDTH-1 downto 0);
            s00_axi_awprot  : in  std_logic_vector(2 downto 0);
            s00_axi_awvalid : in  std_logic;
            s00_axi_awready : out std_logic;
            s00_axi_wdata   : in  std_logic_vector(C_S00_AXI_DATA_WIDTH-1 downto 0);
            s00_axi_wstrb   : in  std_logic_vector((C_S00_AXI_DATA_WIDTH/8)-1 downto 0);
            s00_axi_wvalid  : in  std_logic;
            s00_axi_wready  : out std_logic;
            s00_axi_bresp   : out std_logic_vector(1 downto 0);
            s00_axi_bvalid  : out std_logic;
            s00_axi_bready  : in  std_logic;
            s00_axi_araddr  : in  std_logic_vector(C_S00_AXI_ADDR_WIDTH-1 downto 0);
            s00_axi_arprot  : in  std_logic_vector(2 downto 0);
            s00_axi_arvalid : in  std_logic;
            s00_axi_arready : out std_logic;
            s00_axi_rdata   : out std_logic_vector(C_S00_AXI_DATA_WIDTH-1 downto 0);
            s00_axi_rresp   : out std_logic_vector(1 downto 0);
            s00_axi_rvalid  : out std_logic;
            s00_axi_rready  : in  std_logic
        );
    end component;

    signal s00_axi_aclk    : std_logic := '0';
    signal s00_axi_aresetn : std_logic := '0';
    signal s00_axi_awaddr  : std_logic_vector(ADDR_WIDTH-1 downto 0) := (others => '0');
    signal s00_axi_awprot  : std_logic_vector(2 downto 0) := (others => '0');
    signal s00_axi_awvalid : std_logic := '0';
    signal s00_axi_awready : std_logic;
    signal s00_axi_wdata   : std_logic_vector(DATA_WIDTH-1 downto 0) := (others => '0');
    signal s00_axi_wstrb   : std_logic_vector((DATA_WIDTH/8)-1 downto 0) := (others => '0');
    signal s00_axi_wvalid  : std_logic := '0';
    signal s00_axi_wready  : std_logic;
    signal s00_axi_bresp   : std_logic_vector(1 downto 0);
    signal s00_axi_bvalid  : std_logic;
    signal s00_axi_bready  : std_logic := '0';
    signal s00_axi_araddr  : std_logic_vector(ADDR_WIDTH-1 downto 0) := (others => '0');
    signal s00_axi_arprot  : std_logic_vector(2 downto 0) := (others => '0');
    signal s00_axi_arvalid : std_logic := '0';
    signal s00_axi_arready : std_logic;
    signal s00_axi_rdata   : std_logic_vector(DATA_WIDTH-1 downto 0);
    signal s00_axi_rresp   : std_logic_vector(1 downto 0);
    signal s00_axi_rvalid  : std_logic;
    signal s00_axi_rready  : std_logic := '0';

    -- Tin hieu noi bo de doc lai gia tri step_out (tranh loi doc port mode 'out')
    signal step_out_i      : std_logic_vector(3 downto 0);
    signal sim_done        : boolean := false;

    function to_hex(slv : std_logic_vector) return string is
        constant hex_chars : string(1 to 16) := "0123456789ABCDEF";
        variable v         : std_logic_vector(slv'length - 1 downto 0) := slv;
        variable res       : string(1 to (slv'length + 3) / 4);
        variable nibble    : unsigned(3 downto 0);
        variable has_x     : boolean;
        variable idx       : integer;
    begin
        for i in 0 to res'length - 1 loop
            nibble := (others => '0');
            has_x  := false;
            for b in 0 to 3 loop
                idx := i * 4 + b;
                if idx < v'length then
                    if v(idx) = '1' then
                        nibble(b) := '1';
                    elsif v(idx) /= '0' then
                        has_x := true;
                    end if;
                end if;
            end loop;
            if has_x then
                res(res'length - i) := 'X';
            else
                res(res'length - i) := hex_chars(to_integer(nibble) + 1);
            end if;
        end loop;
        return res;
    end function;

begin

    resetn   <= s00_axi_aresetn;
    step_out <= step_out_i;

    uut : stepper_ip_v1_0
        generic map (
            C_S00_AXI_DATA_WIDTH => DATA_WIDTH,
            C_S00_AXI_ADDR_WIDTH => ADDR_WIDTH
        )
        port map (
            step_out        => step_out_i,
            s00_axi_aclk    => s00_axi_aclk,
            s00_axi_aresetn => s00_axi_aresetn,
            s00_axi_awaddr  => s00_axi_awaddr,
            s00_axi_awprot  => s00_axi_awprot,
            s00_axi_awvalid => s00_axi_awvalid,
            s00_axi_awready => s00_axi_awready,
            s00_axi_wdata   => s00_axi_wdata,
            s00_axi_wstrb   => s00_axi_wstrb,
            s00_axi_wvalid  => s00_axi_wvalid,
            s00_axi_wready  => s00_axi_wready,
            s00_axi_bresp   => s00_axi_bresp,
            s00_axi_bvalid  => s00_axi_bvalid,
            s00_axi_bready  => s00_axi_bready,
            s00_axi_araddr  => s00_axi_araddr,
            s00_axi_arprot  => s00_axi_arprot,
            s00_axi_arvalid => s00_axi_arvalid,
            s00_axi_arready => s00_axi_arready,
            s00_axi_rdata   => s00_axi_rdata,
            s00_axi_rresp   => s00_axi_rresp,
            s00_axi_rvalid  => s00_axi_rvalid,
            s00_axi_rready  => s00_axi_rready
        );

    clk_proc : process
    begin
        while not sim_done loop
            s00_axi_aclk <= '0';
            wait for CLK_PERIOD / 2;
            s00_axi_aclk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process;

    stim_proc : process
        variable rd_data : std_logic_vector(31 downto 0);
        variable t_mark  : time;
        variable dt      : time;

        procedure wait_cycles(constant n : in integer) is
        begin
            for i in 1 to n loop
                wait until rising_edge(s00_axi_aclk);
            end loop;
        end procedure;

        procedure axi_write(
            constant addr : in std_logic_vector(3 downto 0);
            constant data : in std_logic_vector(31 downto 0)
        ) is
            variable aw_done : boolean := false;
            variable w_done  : boolean := false;
        begin
            wait until rising_edge(s00_axi_aclk);
            s00_axi_awaddr  <= addr;
            s00_axi_awvalid <= '1';
            s00_axi_wdata   <= data;
            s00_axi_wstrb   <= "1111";
            s00_axi_wvalid  <= '1';
            s00_axi_bready  <= '1';

            while not (aw_done and w_done) loop
                wait until rising_edge(s00_axi_aclk);
                if (not aw_done) and (s00_axi_awready = '1') then
                    s00_axi_awvalid <= '0';
                    aw_done := true;
                end if;
                if (not w_done) and (s00_axi_wready = '1') then
                    s00_axi_wvalid <= '0';
                    w_done := true;
                end if;
            end loop;

            if s00_axi_bvalid /= '1' then
                wait until rising_edge(s00_axi_aclk) and (s00_axi_bvalid = '1');
            end if;
            assert s00_axi_bresp = "00"
                report "AXI WRITE ERROR: bresp /= OKAY tai offset 0x" & to_hex(addr)
                severity warning;
            s00_axi_bready <= '0';

            -- Cap nhat tin hieu theo doi lenh ghi len thanh ghi
            if addr = REG_CTRL then
                cmd_en   <= data(0);
                cmd_dir  <= data(1);
                cmd_mode <= data(2);
                cmd_cont <= data(3);
            elsif addr = REG_SPEED then
                cmd_speed_div <= data;
            elsif addr = REG_STEPS then
                cmd_target_steps <= data;
            end if;

            report "WR offset=0x" & to_hex(addr) & " data=0x" & to_hex(data)
                severity note;
        end procedure;

        procedure axi_read(
            constant addr : in  std_logic_vector(3 downto 0);
            variable data : out std_logic_vector(31 downto 0)
        ) is
        begin
            wait until rising_edge(s00_axi_aclk);
            s00_axi_araddr  <= addr;
            s00_axi_arvalid <= '1';
            s00_axi_rready  <= '1';

            wait until rising_edge(s00_axi_aclk) and (s00_axi_arready = '1');
            s00_axi_arvalid <= '0';

            if s00_axi_rvalid /= '1' then
                wait until rising_edge(s00_axi_aclk) and (s00_axi_rvalid = '1');
            end if;
            data := s00_axi_rdata;
            assert s00_axi_rresp = "00"
                report "AXI READ ERROR: rresp /= OKAY tai offset 0x" & to_hex(addr)
                severity warning;
            s00_axi_rready <= '0';

            report "RD offset=0x" & to_hex(addr) & " data=0x" & to_hex(s00_axi_rdata)
                severity note;
        end procedure;

        procedure print_status(constant tag : in string) is
            variable st : std_logic_vector(31 downto 0);
        begin
            axi_read(REG_STATUS, st);
            if not is_x(st(31 downto 16)) then
                report tag & " | STATUS=0x" & to_hex(st) &
                       " | step_cnt=" & integer'image(to_integer(unsigned(st(31 downto 16)))) &
                       " | step_out=0x" & to_hex(step_out_i)
                    severity note;
            else
                report tag & " | STATUS=0x" & to_hex(st) &
                       " | step_out=0x" & to_hex(step_out_i)
                    severity note;
            end if;
        end procedure;

        procedure wait_for_step(
            constant prev_step : in std_logic_vector(3 downto 0);
            constant exp_step  : in std_logic_vector(3 downto 0);
            constant label_str : in string;
            constant max_wait  : in time
        ) is
        begin
            wait until (step_out_i /= prev_step) for max_wait;
            assert step_out_i = exp_step
                report "FAIL [" & label_str & "]: step_out=0x" & to_hex(step_out_i) &
                       " (ky vong 0x" & to_hex(exp_step) & ")"
                severity error;
            report "PASS [" & label_str & "]: step_out=0x" & to_hex(step_out_i)
                severity note;
        end procedure;

    begin
        -- Khoi tao tin hieu giam sat va reset 100 ns
        test_case        <= 0;
        cmd_en           <= '0';
        cmd_dir          <= '0';
        cmd_mode         <= '0';
        cmd_cont         <= '0';
        cmd_speed_div    <= (others => '0');
        cmd_target_steps <= (others => '0');
        s00_axi_aresetn  <= '0';

        wait_cycles(10);
        s00_axi_aresetn <= '1';
        wait_cycles(5);
        assert step_out_i = "0000"
            report "FAIL RESET: step_out phai bang 0000" severity error;

        -- TEST 1 (TC1): Doc/ghi thanh ghi AXI4-Lite khi en=0
        test_case <= 1;
        report "=== TEST 1 (TC1): Doc/ghi thanh ghi AXI4-Lite ===" severity note;
        axi_write(REG_CTRL,  x"0000000E");
        axi_write(REG_SPEED, x"0001E240");
        axi_write(REG_STEPS, x"00000400");

        axi_read(REG_CTRL, rd_data);
        assert rd_data = x"0000000E"
            report "FAIL TC1: REG_CTRL doc lai khong khop!" severity error;
        axi_read(REG_SPEED, rd_data);
        assert rd_data = x"0001E240"
            report "FAIL TC1: REG_SPEED doc lai khong khop!" severity error;
        axi_read(REG_STEPS, rd_data);
        assert rd_data = x"00000400"
            report "FAIL TC1: REG_STEPS doc lai khong khop!" severity error;

        -- TEST 2 (TC2/TC3): Full-step CW (4 buoc) + kiem tra safe_div=50000
        test_case <= 2;
        report "=== TEST 2: Full-step CW (4 buoc) & kiem tra safe_div=50000 ===" severity note;
        axi_write(REG_CTRL,  x"00000000");
        wait_cycles(5);
        axi_write(REG_SPEED, x"0000000A"); -- 10 -> bi kep ve 50000 (500 us/buoc)
        axi_write(REG_STEPS, x"00000004");
        axi_write(REG_CTRL,  x"00000001"); -- en=1, dir=0, mode=0, cont=0

        assert step_out_i = "0011"
            report "FAIL [TC2-init]: step_out=0x" & to_hex(step_out_i) & " (ky vong 0x3)"
            severity error;
        wait_for_step("0011", "0110", "TC2-step1", 600 us);

        t_mark := now;
        wait_for_step("0110", "1100", "TC2-step2", 600 us);
        dt := now - t_mark;
        assert (dt >= 499 us) and (dt <= 501 us)
            report "FAIL safe_div: dt=" & time'image(dt) & " (ky vong ~500 us)"
            severity error;
        report "PASS safe_div (speed_div=10 -> 50000 clk): dt=" & time'image(dt)
            severity note;

        wait_for_step("1100", "1001", "TC2-step3", 600 us);
        wait_for_step("1001", "0000", "TC2-done-off", 600 us);
        wait_cycles(5);
        print_status("SAU FULL-STEP 4 BUOC");

        -- TEST 3 (TC4/TC5): Half-step CCW (8 buoc)
        test_case <= 3;
        report "=== TEST 3: Half-step CCW (mode=1, dir=1, 8 buoc) ===" severity note;
        axi_write(REG_CTRL,  x"00000000");
        wait_cycles(5);
        axi_write(REG_SPEED, x"0000C350"); -- 50000
        axi_write(REG_STEPS, x"00000008");
        axi_write(REG_CTRL,  x"00000007"); -- en=1, dir=1, mode=1, cont=0

        assert step_out_i = "0011"
            report "FAIL [TC3-init]: step_out=0x" & to_hex(step_out_i) & " (ky vong 0x3)"
            severity error;
        wait_for_step("0011", "0001", "TC3-hs1", 600 us);
        wait_for_step("0001", "1001", "TC3-hs2", 600 us);
        wait_for_step("1001", "1000", "TC3-hs3", 600 us);
        wait_for_step("1000", "1100", "TC3-hs4", 600 us);
        wait_for_step("1100", "0100", "TC3-hs5", 600 us);
        wait_for_step("0100", "0110", "TC3-hs6", 600 us);
        wait_for_step("0110", "0010", "TC3-hs7", 600 us);
        wait_for_step("0010", "0000", "TC3-done-off", 600 us);
        wait_cycles(5);
        print_status("SAU HALF-STEP 8 BUOC");

        -- TEST 4 (TC7): Chay lien tuc (cont=1, target_steps=4)
        test_case <= 4;
        report "=== TEST 4 (TC7): Chay lien tuc (cont=1, target_steps=4) ===" severity note;
        axi_write(REG_CTRL,  x"00000000");
        wait_cycles(5);
        axi_write(REG_STEPS, x"00000004");
        axi_write(REG_CTRL,  x"00000009"); -- en=1, cont=1, mode=0, dir=0

        wait_cycles(300050);
        assert step_out_i /= "0000"
            report "FAIL TC7: Dong co da dung trong che do cont=1!" severity error;
        print_status("SAU CONT=1 (ky vong step_cnt=6 > 4)");

        -- TEST 5 (TC8): Dung giua chung (Abort)
        test_case <= 5;
        report "=== TEST 5 (TC8): Dung giua chung (Abort) ===" severity note;
        axi_write(REG_CTRL,  x"00000000");
        wait_cycles(5);
        axi_write(REG_STEPS, x"00000032"); -- 50 buoc
        axi_write(REG_CTRL,  x"00000001"); -- en=1
        wait_cycles(125000);               -- 1.25 ms (~2 buoc)
        print_status("TRUOC ABORT (ky vong step_cnt=2)");

        axi_write(REG_CTRL,  x"00000000"); -- Abort: tat en=0
        wait_cycles(5);
        assert step_out_i = "0000"
            report "FAIL TC8: step_out khong ngat ve 0000 khi Abort!" severity error;
        print_status("SAU ABORT (ky vong step_cnt=0, step_out=0)");

        wait_cycles(60000);                -- Doi them 600 us
        assert step_out_i = "0000"
            report "FAIL TC8: step_out tu thay doi sau khi Abort!" severity error;

        -- TEST 6 (TC9): Truong hop bien target_steps = 0
        test_case <= 6;
        report "=== TEST 6 (TC9): Truong hop bien target_steps=0 ===" severity note;
        axi_write(REG_STEPS, x"00000000");
        axi_write(REG_CTRL,  x"00000001"); -- en=1, cont=0, steps=0
        wait_cycles(10);
        assert step_out_i = "0000"
            report "FAIL TC9: step_out phai bang 0000 khi target_steps=0!" severity error;
        print_status("BIEN STEPS=0 (ky vong done=1, busy=0, step_out=0)");

        axi_write(REG_CTRL, x"00000000");
        wait_cycles(5);
        report "=== HOAN THANH MO PHONG TB_STEPPER_IP ===" severity note;
        sim_done <= true;
        wait;
    end process;

end architecture sim;


-- =========================================================================
-- Top-level Testbench: chi chua dung 9 tin hieu quan trong
-- =========================================================================
library ieee;
use ieee.std_logic_1164.all;

entity tb_stepper_ip is
end entity tb_stepper_ip;

architecture sim of tb_stepper_ip is

    component stepper_tb_harness is
        port (
            resetn           : out std_logic;
            test_case        : out integer range 0 to 6;
            cmd_en           : out std_logic;
            cmd_dir          : out std_logic;
            cmd_mode         : out std_logic;
            cmd_cont         : out std_logic;
            cmd_speed_div    : out std_logic_vector(31 downto 0);
            cmd_target_steps : out std_logic_vector(31 downto 0);
            step_out         : out std_logic_vector(3 downto 0)
        );
    end component;

    signal resetn           : std_logic;
    signal test_case        : integer range 0 to 6;
    signal cmd_en           : std_logic;
    signal cmd_dir          : std_logic;
    signal cmd_mode         : std_logic;
    signal cmd_cont         : std_logic;
    signal cmd_speed_div    : std_logic_vector(31 downto 0);
    signal cmd_target_steps : std_logic_vector(31 downto 0);
    signal step_out         : std_logic_vector(3 downto 0);

begin

    u_harness : stepper_tb_harness
        port map (
            resetn           => resetn,
            test_case        => test_case,
            cmd_en           => cmd_en,
            cmd_dir          => cmd_dir,
            cmd_mode         => cmd_mode,
            cmd_cont         => cmd_cont,
            cmd_speed_div    => cmd_speed_div,
            cmd_target_steps => cmd_target_steps,
            step_out         => step_out
        );

end architecture sim;
