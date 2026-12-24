-------------------------------------------------------------------------------
-- toggle_ctrl.vhd : Pattern modification logic = "Toggle-Rate Controlled
--                   Hold-or-Load" filter (one per scan chain).
--
--   sel_i  = ( R_i < thr )            R_i : 8-bit uniform number from a
--                                           64-bit selection LFSR, thr: 0..256
--   next_i = sel_i ? d_i : cell0_i    cell0_i : first flop of chain i
--
--   P(sel)=thr/256 ;  P(toggle)=P(sel)*P(d != cell0)=thr/512  -> 0 .. 50 %
--   thr = 256 -> filter transparent (plain pseudorandom, 50 % toggle rate)
--   thr = 0   -> constant fill (0 % toggles, degenerate)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lbist_pkg.all;

entity toggle_ctrl is
  port (
    clk       : in  std_logic;
    rst       : in  std_logic;
    init      : in  std_logic;
    shift_en  : in  std_logic;
    thr       : in  std_logic_vector(THR_W-1 downto 0);  -- 0..256
    d         : in  chain_vec;   -- raw PRPG / phase-shifter bits
    first_cell: in  chain_vec;   -- current value of first scan flop per chain
    scan_in   : out chain_vec    -- modified bit shifted into each chain
  );
end entity;

architecture rtl of toggle_ctrl is
  signal sel_state : std_logic_vector(63 downto 0) := SEL_SEED;
  signal sel       : chain_vec;
begin
  -- Selection LFSR (independent of the data LFSR so sel and d are uncorrelated)
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or init = '1' then
        sel_state <= SEL_SEED;
      elsif shift_en = '1' then
        sel_state <= lfsr64_step_n(sel_state, SEL_STEPS);
      end if;
    end if;
  end process;

  gen_ch : for i in 0 to NUM_CHAINS-1 generate
    -- 9-bit compare: (0 & R_i) < thr
    sel(i) <= '1' when unsigned('0' & sel_state(8*i+7 downto 8*i)) < unsigned(thr)
              else '0';
    -- Hold-or-load: a hold costs 0 toggles, a load toggles w.p. 1/2
    scan_in(i) <= d(i) when sel(i) = '1' else first_cell(i);
  end generate;
end architecture;
