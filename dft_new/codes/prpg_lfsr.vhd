-------------------------------------------------------------------------------
-- prpg_lfsr.vhd : 32-bit PRPG (LFSR) + XOR phase shifter -> NUM_CHAINS streams
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use work.lbist_pkg.all;

entity prpg_lfsr is
  port (
    clk      : in  std_logic;
    rst      : in  std_logic;   -- synchronous reset (loads seed)
    init     : in  std_logic;   -- synchronous re-seed (start of a session)
    shift_en : in  std_logic;   -- advance one step per scan shift clock
    d        : out chain_vec    -- raw pseudorandom stream, one bit per chain
  );
end entity;

architecture rtl of prpg_lfsr is
  signal state : std_logic_vector(31 downto 0) := PRPG_SEED;
begin
  process (clk)
  begin
    if rising_edge(clk) then
      if rst = '1' or init = '1' then
        state <= PRPG_SEED;
      elsif shift_en = '1' then
        state <= lfsr32_step(state);
      end if;
    end if;
  end process;

  -- Phase shifter removes the shifted-copy correlation between adjacent chains
  gen_ps : for i in 0 to NUM_CHAINS-1 generate
    d(i) <= ps_bit(state, i);
  end generate;
end architecture;
