-------------------------------------------------------------------------------
-- scan_chain.vhd : dummy scan chain (stand-in for part of the MIPS32 core)
--   shift_en   : shift register behaviour (cell(0) <= scan_in)
--   capture_en : capture of a placeholder combinational response. Replace the
--                capture function with the real MIPS32 next-state logic.
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;

entity scan_chain is
  generic (LEN : positive := 160);   -- must be >= 3
  port (
    clk        : in  std_logic;
    rst        : in  std_logic;
    init       : in  std_logic;     -- clear cells at start of session
    shift_en   : in  std_logic;
    capture_en : in  std_logic;
    scan_in    : in  std_logic;
    scan_out   : out std_logic;
    first_cell : out std_logic
  );
end entity;

architecture rtl of scan_chain is
  signal cell : std_logic_vector(LEN-1 downto 0) := (others => '0');
begin
  process (clk)
    variable nxt : std_logic_vector(LEN-1 downto 0);
  begin
    if rising_edge(clk) then
      if rst = '1' or init = '1' then
        cell <= (others => '0');
      elsif shift_en = '1' then
        cell <= cell(LEN-2 downto 0) & scan_in;
      elsif capture_en = '1' then
        -- Placeholder CUT response (stands in for ALU / RF / pipeline logic)
        nxt(0) := cell(0) xor cell(1);
        for j in 1 to LEN-2 loop
          nxt(j) := cell(j) xor (cell(j-1) and cell(j+1));
        end loop;
        nxt(LEN-1) := cell(LEN-1) xor cell(LEN-2);
        cell <= nxt;
      end if;
    end if;
  end process;

  scan_out   <= cell(LEN-1);
  first_cell <= cell(0);
end architecture;
