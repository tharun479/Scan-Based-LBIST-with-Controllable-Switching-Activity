-------------------------------------------------------------------------------
-- toggle_monitor.vhd : on-chip scan-in transition counter (BIST-friendly
--   power proxy). toggle rate = in_toggle_cnt / (NUM_CHAINS * shift_cycles)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lbist_pkg.all;

entity toggle_monitor is
  port (
    clk, rst, init, shift_en : in std_logic;
    nxt        : in  chain_vec;   -- bit about to enter each chain
    cell0      : in  chain_vec;   -- bit currently in first flop
    tog_vec    : out chain_vec;   -- per-chain transition this cycle
    toggle_cnt : out std_logic_vector(31 downto 0);
    cycle_cnt  : out std_logic_vector(31 downto 0)
  );
end entity;

architecture rtl of toggle_monitor is
  signal tcnt, ccnt : unsigned(31 downto 0) := (others => '0');
  signal tv : chain_vec;
begin
  tv <= nxt xor cell0;
  tog_vec <= tv;
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or init = '1' then
        tcnt <= (others => '0'); ccnt <= (others => '0');
      elsif shift_en = '1' then
        tcnt <= tcnt + to_unsigned(popcount(tv), 32);
        ccnt <= ccnt + 1;
      end if;
    end if;
  end process;
  toggle_cnt <= std_logic_vector(tcnt);
  cycle_cnt  <= std_logic_vector(ccnt);
end architecture;
