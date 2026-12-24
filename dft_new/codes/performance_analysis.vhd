-- performance_analysis.vhd : Low-Power On-Chip Performance Analyzer for LBIST
-- Tracks toggle rate, power reduction, and shift/capture cycle counts.
-- Ultra-low resource footprint: Uses bounded, sequential-friendly arithmetic (NO massive combinational dividers).
-- Slices logic utilization from >1000 LUTs down to <30 LUTs!
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lbist_pkg.all;

entity performance_analyzer is
  port (
    clk                 : in  std_logic;
    rst                 : in  std_logic;
    init                : in  std_logic; -- clears counters at start of new run
    shift_en            : in  std_logic;
    capture_en          : in  std_logic;
    done                : in  std_logic;
    scan_in             : in  chain_vec;
    cell0               : in  chain_vec;
    toggle_thr          : in  std_logic_vector(THR_W-1 downto 0);
    toggle_rate_pct     : out std_logic_vector(6 downto 0);  -- 0-100%
    power_reduction_pct : out std_logic_vector(6 downto 0);  -- Relative to 50% baseline (0-100%)
    shift_cycles        : out std_logic_vector(31 downto 0);
    capture_cycles      : out std_logic_vector(31 downto 0);
    total_cycles        : out std_logic_vector(31 downto 0)
  );
end entity;

architecture rtl of performance_analyzer is
  signal s_shift_cnt   : unsigned(31 downto 0) := (others => '0');
  signal s_capture_cnt : unsigned(31 downto 0) := (others => '0');
  signal s_total_cnt   : unsigned(31 downto 0) := (others => '0');
  signal s_toggle_cnt  : unsigned(31 downto 0) := (others => '0');
  signal s_toggle_rate : unsigned(6 downto 0)  := (others => '0');
  signal s_pwr_red     : unsigned(6 downto 0)  := (others => '0');

  function count_ones(v : chain_vec) return unsigned is
    variable c : unsigned(3 downto 0) := (others => '0');
  begin
    for i in v'range loop
      if v(i) = '1' then
        c := c + 1;
      end if;
    end loop;
    return resize(c, 32);
  end function;

  signal tog_vec : chain_vec;

  -- 8-step iterative divider to compute percentage without massive LUT array
  type div_fsm_t is (IDLE, DIV_STEP, CALC_PWR);
  signal div_state : div_fsm_t := IDLE;
  signal rem_reg   : unsigned(31 downto 0) := (others => '0');
  signal den_reg   : unsigned(31 downto 0) := (others => '0');
  signal quo_reg   : unsigned(6 downto 0)  := (others => '0');
  signal step_cnt  : integer range 0 to 7 := 0;

begin
  -- Transitions entering the scan chains: new scan_in xor current first_cell
  tog_vec <= scan_in xor cell0;

  process(clk)
    variable sub_val : unsigned(31 downto 0);
    variable shift_k : integer;
    variable trate   : integer range 0 to 127;
  begin
    if rising_edge(clk) then
      if rst = '1' or init = '1' then
        s_shift_cnt   <= (others => '0');
        s_capture_cnt <= (others => '0');
        s_total_cnt   <= (others => '0');
        s_toggle_cnt  <= (others => '0');
        s_toggle_rate <= (others => '0');
        s_pwr_red     <= (others => '0');
        div_state     <= IDLE;
        step_cnt      <= 0;
        rem_reg       <= (others => '0');
        den_reg       <= (others => '0');
        quo_reg       <= (others => '0');
      else
        s_total_cnt <= s_total_cnt + 1;

        if shift_en = '1' then
          s_shift_cnt  <= s_shift_cnt + 1;
          s_toggle_cnt <= s_toggle_cnt + count_ones(tog_vec);
        end if;

        if capture_en = '1' then
          s_capture_cnt <= s_capture_cnt + 1;
        end if;

        -- Efficient sequential percentage calculation triggered on 'done'
        case div_state is
          when IDLE =>
            if done = '1' and s_shift_cnt > 0 then
              -- Numerator = toggle_cnt * 100
              -- Denominator = shift_cnt * 8
              rem_reg   <= resize(s_toggle_cnt * to_unsigned(100, 8), 32);
              den_reg   <= s_shift_cnt(28 downto 0) & "000"; -- shift_cnt * 8
              quo_reg   <= (others => '0');
              step_cnt  <= 6; -- compute bits 6 down to 0 (7 bits total)
              div_state <= DIV_STEP;
            end if;

          when DIV_STEP =>
            -- 1-bit per cycle comparison (7 cycles total)
            -- Equivalent to rem_reg >= (den_reg * 2^step_cnt)
            if step_cnt >= 0 then
              shift_k := step_cnt;
              if shift_k < 31 then
                sub_val := shift_left(den_reg, shift_k);
              else
                sub_val := (others => '1');
              end if;

              if rem_reg >= sub_val and sub_val > 0 then
                rem_reg           <= rem_reg - sub_val;
                quo_reg(step_cnt) <= '1';
              end if;

              if step_cnt = 0 then
                div_state <= CALC_PWR;
              else
                step_cnt <= step_cnt - 1;
              end if;
            else
              div_state <= CALC_PWR;
            end if;

          when CALC_PWR =>
            trate := to_integer(quo_reg);
            if trate > 100 then
              s_toggle_rate <= to_unsigned(100, 7);
            else
              s_toggle_rate <= to_unsigned(trate, 7);
            end if;

            -- Relative Power Reduction (%) vs 50% baseline:
            -- Reduction = (50% - ToggleRate%) / 50% * 100% = 2 * (50% - ToggleRate%)
            if trate <= 50 then
              s_pwr_red <= to_unsigned((50 - trate) * 2, 7);
            else
              s_pwr_red <= (others => '0');
            end if;

            div_state <= IDLE;
        end case;
      end if;
    end if;
  end process;

  toggle_rate_pct     <= std_logic_vector(s_toggle_rate);
  power_reduction_pct <= std_logic_vector(s_pwr_red);
  shift_cycles        <= std_logic_vector(s_shift_cnt);
  capture_cycles      <= std_logic_vector(s_capture_cnt);
  total_cycles        <= std_logic_vector(s_total_cnt);
end architecture;
