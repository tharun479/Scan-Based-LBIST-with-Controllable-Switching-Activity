-- mips32_lbist_top_v2.vhd : Full LBIST Top-Level with Real MIPS32 CUT
-- Exposes all monitoring and debug signals directly for testbench simulation and waveform analysis:
--   - in_toggle_cnt, shift_cycle_cnt
--   - dbg_shift_en, dbg_capture_en
--   - dbg_scan_in, dbg_first_cell, dbg_toggle
--   - signature, golden_sig_in, fault_detected, fault_coverage, faults_injected, faults_detected
--   - toggle_rate_pct, power_reduction_pct
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lbist_pkg.all;

entity mips32_lbist_top_v2 is
  generic (CHAIN_LEN : positive := 160);
  port (
    clk                 : in  std_logic;
    rst                 : in  std_logic;
    start               : in  std_logic;
    num_patterns        : in  std_logic_vector(15 downto 0);
    toggle_thr          : in  std_logic_vector(THR_W-1 downto 0);
    -- Fault injection controls
    fault_en            : in  std_logic;
    fault_chain_sel     : in  std_logic_vector(2 downto 0);
    fault_sa            : in  std_logic;
    golden_sig_in       : in  std_logic_vector(31 downto 0);
    fc_clear            : in  std_logic;
    -- Status and result outputs
    busy                : out std_logic;
    done                : out std_logic;
    signature           : out std_logic_vector(31 downto 0);
    fault_detected      : out std_logic;
    fault_coverage      : out std_logic_vector(6 downto 0);
    faults_injected     : out std_logic_vector(15 downto 0);
    faults_detected     : out std_logic_vector(15 downto 0);
    in_toggle_cnt       : out std_logic_vector(31 downto 0);
    shift_cycle_cnt     : out std_logic_vector(31 downto 0);
    toggle_rate_pct     : out std_logic_vector(6 downto 0);
    power_reduction_pct : out std_logic_vector(6 downto 0);
    -- Debug and monitoring ports for waveform visualization
    dbg_shift_en        : out std_logic;
    dbg_capture_en      : out std_logic;
    dbg_scan_in         : out chain_vec;
    dbg_first_cell      : out chain_vec;
    dbg_toggle          : out chain_vec
  );
end entity;

architecture rtl of mips32_lbist_top_v2 is

  signal shift_en, capture_en : std_logic;
  signal busy_sig, done_sig   : std_logic;
  signal d, scan_in_mod       : chain_vec;
  signal first_cell_actual    : chain_vec;
  signal scan_out_cut         : chain_vec;
  signal scan_out_faulty      : chain_vec;
  signal current_signature    : std_logic_vector(31 downto 0);

  -- Memory interface
  signal imem_addr : std_logic_vector(31 downto 0);
  signal imem_data : std_logic_vector(31 downto 0);
  signal dmem_addr : std_logic_vector(31 downto 0);
  signal dmem_wdat : std_logic_vector(31 downto 0);
  signal dmem_rdat : std_logic_vector(31 downto 0);
  signal dmem_we   : std_logic;
  signal dmem_re   : std_logic;

  -- End-of-run strobe for fault coverage checker
  signal done_d1        : std_logic := '0';
  signal run_done_pulse : std_logic;

  signal dbg_toggle_sig : chain_vec;

begin

  -- -------------------------------------------------------------------------
  -- 1. LBIST Controller
  -- -------------------------------------------------------------------------
  u_ctrl : entity work.lbist_ctrl
    generic map (CHAIN_LEN => CHAIN_LEN)
    port map (
      clk          => clk,
      rst          => rst,
      start        => start,
      num_patterns => num_patterns,
      shift_en     => shift_en,
      capture_en   => capture_en,
      busy         => busy_sig,
      done         => done_sig
    );

  -- -------------------------------------------------------------------------
  -- 2. 32-bit PRPG + Phase Shifter
  -- -------------------------------------------------------------------------
  u_prpg : entity work.prpg_lfsr
    port map (
      clk      => clk,
      rst      => rst,
      init     => start,
      shift_en => shift_en,
      d        => d
    );

  -- -------------------------------------------------------------------------
  -- 3. Toggle Control (Hold-or-Load Filter)
  -- Uses genuine first_cell feedback from scan chains
  -- -------------------------------------------------------------------------
  u_tog : entity work.toggle_ctrl
    port map (
      clk        => clk,
      rst        => rst,
      init       => start,
      shift_en   => shift_en,
      thr        => toggle_thr,
      d          => d,
      first_cell => first_cell_actual,
      scan_in    => scan_in_mod
    );

  -- -------------------------------------------------------------------------
  -- 4. Circuit Under Test: MIPS32 5-Stage Datapath (Scan-Gated)
  -- -------------------------------------------------------------------------
  u_mips : entity work.mips32_datapath
    port map (
      clk        => clk,
      rst        => rst,
      imem_addr  => imem_addr,
      imem_data  => imem_data,
      dmem_addr  => dmem_addr,
      dmem_wdata => dmem_wdat,
      dmem_rdata => dmem_rdat,
      dmem_we    => dmem_we,
      dmem_re    => dmem_re,
      lbist_mode => busy_sig,
      shift_en   => shift_en,
      capture_en => capture_en,
      scan_in    => scan_in_mod,
      scan_out   => scan_out_cut,
      first_cell => first_cell_actual
    );

  -- -------------------------------------------------------------------------
  -- 5. Memories
  -- -------------------------------------------------------------------------
  u_imem : entity work.mips32_imem
    port map (
      addr => imem_addr,
      data => imem_data
    );

  u_dmem : entity work.mips32_dmem
    port map (
      clk   => clk,
      addr  => dmem_addr,
      wdata => dmem_wdat,
      rdata => dmem_rdat,
      we    => dmem_we,
      re    => dmem_re
    );

  -- -------------------------------------------------------------------------
  -- 6. Fault Injector Bank
  -- -------------------------------------------------------------------------
  u_fi_bank : entity work.fault_injector_bank
    port map (
      scan_in         => scan_out_cut,
      scan_out        => scan_out_faulty,
      fault_en        => fault_en,
      fault_chain_sel => fault_chain_sel,
      fault_sa        => fault_sa
    );

  -- -------------------------------------------------------------------------
  -- 7. Response Compactor: MISR
  -- -------------------------------------------------------------------------
  u_misr : entity work.misr
    port map (
      clk  => clk,
      rst  => rst,
      init => start,
      en   => shift_en,
      din  => scan_out_faulty,
      sig  => current_signature
    );

  -- -------------------------------------------------------------------------
  -- 8. Toggle Monitor
  -- -------------------------------------------------------------------------
  u_mon : entity work.toggle_monitor
    port map (
      clk        => clk,
      rst        => rst,
      init       => start,
      shift_en   => shift_en,
      nxt        => scan_in_mod,
      cell0      => first_cell_actual,
      tog_vec    => dbg_toggle_sig,
      toggle_cnt => in_toggle_cnt,
      cycle_cnt  => shift_cycle_cnt
    );

  -- -------------------------------------------------------------------------
  -- 9. Fault Coverage Checker
  -- -------------------------------------------------------------------------
  process(clk)
  begin
    if rising_edge(clk) then
      if rst = '1' then
        done_d1 <= '0';
      else
        done_d1 <= done_sig;
      end if;
    end if;
  end process;

  run_done_pulse <= '1' when (done_sig = '1' and done_d1 = '0') else '0';

  u_fc : entity work.fault_coverage_checker
    port map (
      clk             => clk,
      rst             => rst,
      clear           => fc_clear,
      golden_sig      => golden_sig_in,
      faulty_sig      => current_signature,
      sample_en       => run_done_pulse,
      fault_detected  => fault_detected,
      faults_injected => faults_injected,
      faults_detected => faults_detected,
      coverage_pct    => fault_coverage
    );

  -- -------------------------------------------------------------------------
  -- 10. Low-Power Performance Analyzer (<30 LUTs)
  -- -------------------------------------------------------------------------
  u_pa : entity work.performance_analyzer
    port map (
      clk                 => clk,
      rst                 => rst,
      init                => start,
      shift_en            => shift_en,
      capture_en          => capture_en,
      done                => done_sig,
      scan_in             => scan_in_mod,
      cell0               => first_cell_actual,
      toggle_thr          => toggle_thr,
      toggle_rate_pct     => toggle_rate_pct,
      power_reduction_pct => power_reduction_pct,
      shift_cycles        => open,
      capture_cycles      => open,
      total_cycles        => open
    );

  -- Primary outputs & debug ports for waveform
  busy           <= busy_sig;
  done           <= done_sig;
  signature      <= current_signature;
  dbg_shift_en   <= shift_en;
  dbg_capture_en <= capture_en;
  dbg_scan_in    <= scan_in_mod;
  dbg_first_cell <= first_cell_actual;
  dbg_toggle     <= dbg_toggle_sig;

end architecture;
