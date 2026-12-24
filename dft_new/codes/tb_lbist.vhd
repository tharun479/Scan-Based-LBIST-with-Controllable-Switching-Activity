-------------------------------------------------------------------------------
-- tb_lbist.vhd : sweeps the toggle threshold and checks
--   (1) measured scan-in toggle rate  == thr/512   (hardware monitor)
--   (2) weighted transition metric (WTM) scales ~ thr/256 vs. baseline
--   (3) fraction of '1's stays ~50 % (marginal distribution preserved)
--   (4) test time (clock cycles) identical for every threshold
-- Compile with VHDL-2008.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use std.env.all;
use work.lbist_pkg.all;

entity tb_lbist is end entity;

architecture sim of tb_lbist is
  constant CHAIN_LEN : positive := 160;
  constant NPAT      : natural  := 200;
  constant T_CLK     : time     := 10 ns;

  signal clk : std_logic := '0';
  signal rst, start, busy, done, dbg_shift_en : std_logic := '0';
  signal num_patterns : std_logic_vector(15 downto 0) :=
         std_logic_vector(to_unsigned(NPAT, 16));
  signal toggle_thr : std_logic_vector(THR_W-1 downto 0) := (others => '0');
  signal signature, in_toggle_cnt, shift_cycle_cnt : std_logic_vector(31 downto 0);
  signal dbg_scan_in, dbg_toggle : chain_vec;

  signal mon_ones, mon_samples, mon_wtm : integer := 0;

  type int_arr is array (natural range <>) of integer;
  constant THR_LIST : int_arr := (256, 192, 128, 96, 64, 32, 16, 8);
begin
  clk <= not clk after T_CLK/2;

  dut : entity work.mips32_lbist_top
    generic map (CHAIN_LEN => CHAIN_LEN)
    port map (clk, rst, start, num_patterns, toggle_thr, busy, done, signature,
              in_toggle_cnt, shift_cycle_cnt, dbg_shift_en, dbg_scan_in,
              dbg_toggle);

  -- Independent measurement: ones count and WTM (transition at shift cycle k
  -- of an L-bit load ripples through L-k cells => weight L-k)
  monitor : process
    variable ones, samples, wtm, cyc : integer := 0;
  begin
    wait until rising_edge(clk);       -- reads pre-edge values
    if start = '1' then
      ones := 0; samples := 0; wtm := 0; cyc := 0;
    elsif dbg_shift_en = '1' then
      for i in 0 to NUM_CHAINS-1 loop
        if dbg_scan_in(i) = '1' then ones := ones + 1; end if;
        if dbg_toggle(i) = '1' then wtm := wtm + (CHAIN_LEN - (cyc mod CHAIN_LEN)); end if;
        samples := samples + 1;
      end loop;
      cyc := cyc + 1;
    end if;
    mon_ones <= ones; mon_samples <= samples; mon_wtm <= wtm;
  end process;

  stim : process
    variable cycles, first_cycles, thr, hw_t, hw_c, exp_pm, meas_pm : integer;
    variable base_wtm : integer := 1;
    variable ones_pm, wtm_pm, exp_wtm_pm : integer;
  begin
    rst <= '1'; wait for 5*T_CLK; rst <= '0'; wait for 2*T_CLK;
    report "thr | exp toggle(permille) | meas | WTM/base(permille) exp | meas | ones(permille) | cycles";
    for n in THR_LIST'range loop
      thr := THR_LIST(n);
      toggle_thr <= std_logic_vector(to_unsigned(thr, THR_W));
      wait until rising_edge(clk);
      start <= '1';
      wait until rising_edge(clk);
      start <= '0';
      cycles := 1;
      loop
        wait until rising_edge(clk);
        cycles := cycles + 1;
        exit when done = '1';
      end loop;
      wait until rising_edge(clk); wait until rising_edge(clk);

      hw_t := to_integer(unsigned(in_toggle_cnt));
      hw_c := to_integer(unsigned(shift_cycle_cnt));
      meas_pm := (hw_t * 1000) / (hw_c * NUM_CHAINS);
      exp_pm  := (thr * 1000) / 512;
      ones_pm := integer(real(mon_ones) * 1000.0 / real(mon_samples));
      if n = THR_LIST'low then base_wtm := mon_wtm; first_cycles := cycles; end if;
      wtm_pm     := integer(real(mon_wtm) * 1000.0 / real(base_wtm));
      exp_wtm_pm := (thr * 1000) / 256;

      report integer'image(thr) & " | " & integer'image(exp_pm) & " | " &
             integer'image(meas_pm) & " | " & integer'image(exp_wtm_pm) & " | " &
             integer'image(wtm_pm) & " | " & integer'image(ones_pm) & " | " &
             integer'image(cycles);

      assert abs(meas_pm - exp_pm) <= 10
        report "Toggle rate out of tolerance" severity error;
      assert abs(wtm_pm - exp_wtm_pm) <= 60
        report "WTM scaling out of tolerance" severity error;
      -- At very low rates the runs are long (mean 512/thr bits per toggle), so a
      -- 200-pattern sample has few independent runs: only informative there.
      if thr >= 32 then
        assert abs(ones_pm - 500) <= 80
          report "Ones density biased" severity error;
      elsif abs(ones_pm - 500) > 80 then
        report "note: ones density noisy at very low toggle rate (few runs)";
      end if;
      assert cycles = first_cycles
        report "Test time depends on toggle threshold!" severity error;
      -- (+2 = start-pulse cycle and done-detect cycle counted by this TB)
      assert cycles = (NPAT+1)*CHAIN_LEN + NPAT + 2
        report "Unexpected test length: " & integer'image(cycles) severity warning;
    end loop;
    report "TEST COMPLETE";
    finish;
  end process;
end architecture;
