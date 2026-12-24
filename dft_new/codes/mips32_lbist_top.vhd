-------------------------------------------------------------------------------
-- mips32_lbist_top.vhd : Low-power scan LBIST top level
--
-- Dummy scan architecture sized like a 5-stage MIPS32 core:
--   register file 32x32 = 1024 cells, PC = 32, IF/ID = 64, ID/EX = ~96,
--   EX/MEM = ~48, MEM/WB = ~16 (~1280 cells total) -> 8 chains x 160 cells.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.lbist_pkg.all;

entity mips32_lbist_top is
  generic (CHAIN_LEN : positive := 160);
  port (
    clk, rst, start : in  std_logic;
    num_patterns    : in  std_logic_vector(15 downto 0);
    toggle_thr      : in  std_logic_vector(THR_W-1 downto 0); -- rate = thr/512
    busy, done      : out std_logic;
    signature       : out std_logic_vector(31 downto 0);
    in_toggle_cnt   : out std_logic_vector(31 downto 0);
    shift_cycle_cnt : out std_logic_vector(31 downto 0);
    dbg_shift_en    : out std_logic;
    dbg_scan_in     : out chain_vec;
    dbg_toggle      : out chain_vec
  );
end entity;

architecture rtl of mips32_lbist_top is
  signal shift_en, capture_en : std_logic;
  signal d, scan_in, first_cell, scan_out : chain_vec;
begin
  u_ctrl : entity work.lbist_ctrl
    generic map (CHAIN_LEN => CHAIN_LEN)
    port map (clk, rst, start, num_patterns, shift_en, capture_en, busy, done);

  u_prpg : entity work.prpg_lfsr
    port map (clk => clk, rst => rst, init => start,
              shift_en => shift_en, d => d);

  u_tog : entity work.toggle_ctrl
    port map (clk => clk, rst => rst, init => start, shift_en => shift_en,
              thr => toggle_thr, d => d, first_cell => first_cell,
              scan_in => scan_in);

  gen_chains : for i in 0 to NUM_CHAINS-1 generate
    u_chain : entity work.scan_chain
      generic map (LEN => CHAIN_LEN)
      port map (clk => clk, rst => rst, init => start,
                shift_en => shift_en, capture_en => capture_en,
                scan_in => scan_in(i), scan_out => scan_out(i),
                first_cell => first_cell(i));
  end generate;

  u_misr : entity work.misr
    port map (clk => clk, rst => rst, init => start, en => shift_en,
              din => scan_out, sig => signature);

  u_mon : entity work.toggle_monitor
    port map (clk => clk, rst => rst, init => start, shift_en => shift_en,
              nxt => scan_in, cell0 => first_cell, tog_vec => dbg_toggle,
              toggle_cnt => in_toggle_cnt, cycle_cnt => shift_cycle_cnt);

  dbg_shift_en <= shift_en;
  dbg_scan_in  <= scan_in;
end architecture;
