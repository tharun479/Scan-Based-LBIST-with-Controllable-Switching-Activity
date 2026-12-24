-- mips32_dmem.vhd : MIPS32 data memory (RAM), 256 x 32-bit words
-- Synchronous write, asynchronous read. Byte-addressed, word-aligned access.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity mips32_dmem is
  port (
    clk   : in  std_logic;
    addr  : in  std_logic_vector(31 downto 0);
    wdata : in  std_logic_vector(31 downto 0);
    rdata : out std_logic_vector(31 downto 0);
    we    : in  std_logic;
    re    : in  std_logic
  );
end entity;

architecture rtl of mips32_dmem is
  type ram_t is array (0 to 255) of std_logic_vector(31 downto 0);
  signal ram : ram_t := (
    -- Pre-initialised test data
    0   => x"DEADBEEF",
    1   => x"0000_00FF",
    2   => x"CAFE_BABE",
    3   => x"1234_5678",
    4   => x"ABCD_EF01",
    5   => x"A5A5_A5A5",
    6   => x"5A5A_5A5A",
    7   => x"FFFF_0000",
    8   => x"0000_FFFF",
    9   => x"0000_0001",
    10  => x"0000_0002",
    11  => x"0000_0004",
    12  => x"0000_0008",
    13  => x"0000_0010",
    14  => x"0000_0020",
    15  => x"0000_0040",
    others => x"0000_0000"
  );
  signal word_addr : integer range 0 to 255;
begin
  word_addr <= to_integer(unsigned(addr(9 downto 2)));

  process(clk)
  begin
    if rising_edge(clk) then
      if we = '1' then
        ram(word_addr) <= wdata;
      end if;
    end if;
  end process;

  rdata <= ram(word_addr) when re = '1' else (others => '0');
end architecture;

