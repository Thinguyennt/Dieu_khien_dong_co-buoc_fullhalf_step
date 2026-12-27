library IEEE;
use IEEE.STD_LOGIC_1164.ALL;
use IEEE.NUMERIC_STD.ALL;

entity stepper_core is
    Port (
        clk          : in  std_logic;                     -- Clock he thong 100 MHz
        resetn       : in  std_logic;                     -- Reset tich cuc muc thap
        en           : in  std_logic;                     -- 1: Chay, 0: Dung & reset
        dir          : in  std_logic;                     -- 0: Thuan (CW), 1: Nguoc (CCW)
        mode         : in  std_logic;                     -- 0: Full-step, 1: Half-step
        cont         : in  std_logic;                     -- 0: Theo so buoc, 1: Lien tuc
        speed_div    : in  std_logic_vector(31 downto 0); -- He so chia xung toc do
        target_steps : in  std_logic_vector(31 downto 0); -- So buoc muc tieu
        busy         : out std_logic;                     -- 1: Dang chay
        done         : out std_logic;                     -- 1: Da quay du so buoc
        step_cnt_out : out std_logic_vector(15 downto 0); -- So buoc da di (16-bit thap)
        step_out     : out std_logic_vector(3 downto 0)   -- IN4 & IN3 & IN2 & IN1
    );
end stepper_core;

architecture Behavioral of stepper_core is
    signal clk_cnt   : unsigned(31 downto 0) := (others => '0');
    signal step_cnt  : unsigned(31 downto 0) := (others => '0');
    signal phase_idx : unsigned(2 downto 0)  := "001";
    signal safe_div  : unsigned(31 downto 0);
    signal target_u  : unsigned(31 downto 0);
begin

    -- Gioi han speed_div toi thieu 50000 (toi da 2000 Hz) de tranh xung qua nhanh gay truot buoc
    safe_div <= to_unsigned(50000, 32) when unsigned(speed_div) < 50000 else unsigned(speed_div);
    target_u <= unsigned(target_steps);

    -- May trang thai (FSM) va bo chia tan so buoc
    process(clk)
    begin
        if rising_edge(clk) then
            if resetn = '0' or en = '0' then
                clk_cnt   <= (others => '0');
                step_cnt  <= (others => '0');
                phase_idx <= "001";
                busy      <= '0';
                done      <= '0';
            else
                if cont = '0' and (step_cnt >= target_u) then
                    busy <= '0';
                    done <= '1';
                else
                    busy <= '1';
                    done <= '0';

                    if clk_cnt >= safe_div - 1 then
                        clk_cnt  <= (others => '0');
                        step_cnt <= step_cnt + 1;

                        if mode = '0' then
                            -- FULL-STEP (2 pha): nhay 2 trang thai (1 -> 3 -> 5 -> 7)
                            if dir = '0' then
                                phase_idx <= (phase_idx(2 downto 1) & '1') + 2;
                            else
                                phase_idx <= (phase_idx(2 downto 1) & '1') - 2;
                            end if;
                        else
                            -- HALF-STEP: nhay tung trang thai (0 -> 1 -> 2 -> ... -> 7)
                            if dir = '0' then
                                phase_idx <= phase_idx + 1;
                            else
                                phase_idx <= phase_idx - 1;
                            end if;
                        end if;
                    else
                        clk_cnt <= clk_cnt + 1;
                    end if;
                end if;
            end if;
        end if;
    end process;

    -- Bang giai ma don cuc 4 pha cho driver ULN2003
    process(resetn, en, cont, step_cnt, target_u, phase_idx)
    begin
        step_cnt_out <= std_logic_vector(step_cnt(15 downto 0));

        if resetn = '0' or en = '0' or (cont = '0' and step_cnt >= target_u) then
            step_out <= "0000"; -- Ngat dien 4 cuon day khi dung de chong nong dong co
        else
            case phase_idx is
                when "000"  => step_out <= "0001"; -- Half
                when "001"  => step_out <= "0011"; -- Full / Half
                when "010"  => step_out <= "0010"; -- Half
                when "011"  => step_out <= "0110"; -- Full / Half
                when "100"  => step_out <= "0100"; -- Half
                when "101"  => step_out <= "1100"; -- Full / Half
                when "110"  => step_out <= "1000"; -- Half
                when "111"  => step_out <= "1001"; -- Full / Half
                when others => step_out <= "0000";
            end case;
        end if;
    end process;

end Behavioral;
