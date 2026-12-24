-------------------------------------------------------------------------------
-- misr.vhd : 32-bit multiple-input signature register (response compactor)
-------------------------------------------------------------------------------
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.lbist_pkg.all;

entity misr is
  port (
    clk  : in  std_logic;
    rst  : in  std_logic;
    init : in  std_logic;
    en   : in  std_logic;
    din  : in  chain_vec;
    sig  : out std_logic_vector(31 downto 0)
  );
end entity;

architecture rtl of misr is
  signal s : std_logic_vector(31 downto 0) := (others => '0');
begin
  process (clk)
    variable fb : std_logic;
  begin
    if rising_edge(clk) then
      if rst = '1' or init = '1' then
        s <= (others => '0');
      elsif en = '1' then
        fb := s(31) xor s(21) xor s(1) xor s(0);
        s  <= (s(30 downto 0) & fb) xor
              std_logic_vector(resize(unsigned(din), 32));
      end if;
    end if;
  end process;
  sig <= s;
end architecture;
